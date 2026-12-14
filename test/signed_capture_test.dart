import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/liveness/signed_capture.dart';
import 'package:toden_flutter/src/presence/presence_report_proof.dart' show boundChallenge;

import 'device_intel_fakes.dart';

void main() {
  final selfie = 'a' * 64;
  final video = 'b' * 64;

  // The vector kyc-core's signed-capture.test.ts pins: every copy must agree
  // byte for byte, or the platform's proof never verifies.
  test('the digest matches the server vector', () {
    final text = captureDigestText({'selfie': selfie, 'livenessVideo': video});
    expect(sha256.convert(utf8.encode(text)).toString(),
        '1086b34afa90de77c7232329b065da5637e479c962c569b7c7267a0b45659a77');
  });

  // kyc-core's three-slot vector: the iPhone depth frame adds its own line.
  test('the digest with a depth frame matches the server vector', () {
    final depth = 'c' * 64;
    final text = captureDigestText(
        {'selfie': selfie, 'livenessVideo': video, 'livenessDepth': depth});
    expect(text,
        'toden-capture-v1\nselfie:$selfie\nlivenessVideo:$video\nlivenessDepth:$depth');
    expect(sha256.convert(utf8.encode(text)).toString(),
        'ec1416d3c16ad8708f250fb05d8a50bc5939490eff37a008f9381cc2dc0ab681');
  });

  test('an upload not sent is an empty line, in the same place', () {
    expect(captureDigestText({'selfie': selfie}),
        'toden-capture-v1\nselfie:$selfie\nlivenessVideo:');
  });

  test('no depth frame adds no line at all, so older proofs read the same', () {
    expect(captureDigestText({'selfie': selfie, 'livenessVideo': video, 'livenessDepth': ''}),
        'toden-capture-v1\nselfie:$selfie\nlivenessVideo:$video');
  });

  test('the depth frame is signed with the rest when the verification names it', () async {
    final depth = 'c' * 64;
    expect(
      signableUploads(
        sent: {'selfie': 'm_s', 'livenessVideo': 'm_v', 'livenessDepth': 'm_d'},
        uploaded: {
          'selfie': (mediaId: 'm_s', sha256: selfie),
          'livenessVideo': (mediaId: 'm_v', sha256: video),
          'livenessDepth': (mediaId: 'm_d', sha256: depth),
        },
      ),
      {'selfie': selfie, 'livenessVideo': video, 'livenessDepth': depth},
    );
    final native = FakeNative();
    final proof = await signCapture(
      media: {'selfie': selfie, 'livenessVideo': video, 'livenessDepth': depth},
      platform: 'ios',
      native: native,
      fetchChallenge: fetcher(),
    );
    final text = captureDigestText(
        {'selfie': selfie, 'livenessVideo': video, 'livenessDepth': depth});
    expect(native.lastHash, sha256.convert(boundChallenge(challengeBytes, text)).bytes);
    expect(proof?['media'], {'selfie': selfie, 'livenessVideo': video, 'livenessDepth': depth});
  });

  test('the upload hash is the lowercase hex SHA-256 of the bytes sent', () {
    expect(uploadSha256(utf8.encode('abc')),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
  });

  test('only uploads the verification still names are signed', () {
    final uploaded = {
      'selfie': (mediaId: 'm_selfie_2', sha256: selfie),
      'livenessVideo': (mediaId: 'm_video_1', sha256: video),
    };
    expect(
      signableUploads(sent: {'selfie': 'm_selfie_2', 'livenessVideo': 'm_video_1'}, uploaded: uploaded),
      {'selfie': selfie, 'livenessVideo': video},
    );
    // A retake dropped the video and its id: the old video's hash goes with it.
    expect(
      signableUploads(sent: {'selfie': 'm_selfie_2', 'livenessVideo': null}, uploaded: uploaded),
      {'selfie': selfie},
    );
    // A restored session names an upload this run never hashed.
    expect(signableUploads(sent: {'selfie': 'm_restored', 'livenessVideo': null}, uploaded: uploaded), isEmpty);
  });

  test('App Attest signs the challenge bound to the digest', () async {
    final native = FakeNative();
    final proof = await signCapture(
      media: {'selfie': selfie, 'livenessVideo': video},
      platform: 'ios',
      native: native,
      fetchChallenge: fetcher(),
    );
    final text = captureDigestText({'selfie': selfie, 'livenessVideo': video});
    expect(native.lastHash, sha256.convert(boundChallenge(challengeBytes, text)).bytes);
    expect(proof, {
      'media': {'selfie': selfie, 'livenessVideo': video},
      'attestation': {
        'platform': 'ios',
        'kind': 'app_attest',
        'challengeId': 'ch_1',
        'keyId': 'key-1',
        'assertion': 'QVNT',
      },
    });
  });

  test('Play Integrity signs the selfie alone when no video was sent', () async {
    final native = FakeNative();
    final proof = await signCapture(
      media: {'selfie': selfie},
      platform: 'android',
      native: native,
      cloudProjectNumber: '42',
      fetchChallenge: fetcher(),
    );
    final text = captureDigestText({'selfie': selfie});
    expect(native.lastRequestHash, sha256.convert(boundChallenge(challengeBytes, text)).toString());
    expect(proof?['media'], {'selfie': selfie});
    expect(proof?['attestation'], containsPair('token', 'pi-token'));
  });

  test('no proof without an attestation: no project, no challenge, no platform', () async {
    final media = {'selfie': selfie};
    expect(await signCapture(media: media, platform: 'android', native: FakeNative(), fetchChallenge: fetcher()),
        isNull);
    expect(
        await signCapture(media: media, platform: 'ios', native: FakeNative(), fetchChallenge: fetcher(fail: true)),
        isNull);
    expect(await signCapture(media: media, platform: null, native: FakeNative(), fetchChallenge: fetcher()), isNull);
  });

  test('nothing uploaded asks the platform for nothing', () async {
    final keys = <String?>[];
    expect(
        await signCapture(media: const {}, platform: 'ios', native: FakeNative(), fetchChallenge: fetcher(keys: keys)),
        isNull);
    expect(keys, isEmpty);
  });

  test('a slow platform is cut off by the budget', () async {
    final native = FakeNative()..delay = const Duration(seconds: 2);
    final proof = await signCapture(
      media: {'selfie': selfie},
      platform: 'ios',
      native: native,
      fetchChallenge: fetcher(),
      budget: const Duration(milliseconds: 50),
    );
    expect(proof, isNull);
  });

  group('signed document files (2026-12-13)', () {
    final depth = 'c' * 64;
    final d = 'd' * 64;
    final e = 'e' * 64;
    String hashOf(String text) => sha256.convert(utf8.encode(text)).toString();

    test('one line each after the liveness lines, sorted by media id, matching the server vector', () {
      final text = captureDigestText({'selfie': selfie, 'livenessVideo': video},
          [(mediaId: 'med_b', sha256: d), (mediaId: 'med_a', sha256: e)]);
      expect(text,
          'toden-capture-v1\nselfie:$selfie\nlivenessVideo:$video\nfile:med_a:$e\nfile:med_b:$d');
      expect(hashOf(text), 'e8db1200ce32a0bab451ed26a7522ddeada49f4a9f0f53cae908c1d27fec0519');
    });

    test('documents alone keep the empty liveness lines, matching the server vector', () {
      final text = captureDigestText(const {}, [(mediaId: 'med_a', sha256: e)]);
      expect(text, 'toden-capture-v1\nselfie:\nlivenessVideo:\nfile:med_a:$e');
      expect(hashOf(text), '536e672b83a9cc1d04fb2ddce9453e0fc8bcd66abbe991154cb328d03ec61251');
    });

    test('the files follow the depth line, matching the server vector', () {
      final text = captureDigestText(
          {'selfie': selfie, 'livenessVideo': video, 'livenessDepth': depth},
          [(mediaId: 'med_a', sha256: e)]);
      expect(hashOf(text), '550c4e972e464f1e423bb511f2d1019e23241c8f52ebc138a2077baadd37f8cb');
    });

    test('no files reads exactly as before', () {
      expect(captureDigestText({'selfie': selfie, 'livenessVideo': video}, const []),
          captureDigestText({'selfie': selfie, 'livenessVideo': video}));
    });

    test('an id that could break a line is skipped, a repeat kept once, hashes lowercased', () {
      expect(
        normalisedSignedFiles([
          (mediaId: 'med_b', sha256: d.toUpperCase()),
          (mediaId: 'med:a', sha256: e),
          (mediaId: 'med_a\nfile', sha256: e),
          (mediaId: '', sha256: e),
          (mediaId: 'med_a', sha256: e),
          (mediaId: 'med_a', sha256: d),
        ]),
        [(mediaId: 'med_a', sha256: e), (mediaId: 'med_b', sha256: d)],
      );
    });

    test('only the documents the request carries that this camera took are signed', () {
      expect(
        documentFilesToSign(
          sent: {'med_front', 'med_picked', 'med_back'},
          cameraHashes: {'med_front': e, 'med_back': d, 'med_old_retake': e},
        ),
        [(mediaId: 'med_back', sha256: d), (mediaId: 'med_front', sha256: e)],
      );
    });

    test("a request's document ids: ID sides, checks, address proof and photo, supporting and company documents", () {
      final ids = requestDocumentMediaIds({
        'mediaIds': {
          'documentFront': 'm_front',
          'documentBack': 'm_back',
          'selfie': 'm_selfie',
          'livenessVideo': 'm_video',
          'documentFrontVideo': 'm_front_video',
          'proofOfAddress': 'm_poa',
          'addressPhoto': 'm_entrance',
          'silentCapture1': 'm_silent',
        },
        'idChecks': [
          {'idType': 'passport', 'documentFront': 'm_c1_front', 'documentFrontVideo': 'm_c1_video'},
          {'idType': 'nin', 'documentFront': 'm_c2_front', 'documentBack': 'm_c2_back'},
        ],
        'supportingDocuments': [
          {'type': 'payslip', 'mediaId': 'm_support'},
        ],
        'business': {
          'registrationNumber': 'RC0000000',
          'documents': [
            {'group': 'incorporation', 'mediaId': 'm_company'},
          ],
        },
      });
      expect(ids, {
        'm_front', 'm_back', 'm_poa', 'm_entrance', 'm_c1_front', 'm_c2_front', 'm_c2_back', 'm_support', 'm_company',
      });
    });

    test("a request's liveness ids, by slot", () {
      expect(requestLivenessMediaIds({'mediaIds': {'selfie': 'm_s', 'addressPhoto': 'm_a'}}),
          {'selfie': 'm_s', 'livenessVideo': null, 'livenessDepth': null});
      expect(requestLivenessMediaIds(const {}), {'selfie': null, 'livenessVideo': null, 'livenessDepth': null});
    });

    test('one attestation covers the liveness uploads and the documents together', () async {
      final native = FakeNative();
      final files = [(mediaId: 'med_b', sha256: d), (mediaId: 'med_a', sha256: e)];
      final proof = await signCapture(
        media: {'selfie': selfie, 'livenessVideo': video},
        files: files,
        platform: 'ios',
        native: native,
        fetchChallenge: fetcher(),
      );
      final text = captureDigestText({'selfie': selfie, 'livenessVideo': video}, files);
      expect(native.lastHash, sha256.convert(boundChallenge(challengeBytes, text)).bytes);
      expect(proof?['media'], {'selfie': selfie, 'livenessVideo': video});
      expect(proof?['files'], [
        {'mediaId': 'med_a', 'sha256': e},
        {'mediaId': 'med_b', 'sha256': d},
      ]);
    });

    test('documents alone still get a proof, with empty media', () async {
      final native = FakeNative();
      final proof = await signCapture(
        media: const {},
        files: [(mediaId: 'med_a', sha256: e)],
        platform: 'android',
        native: native,
        cloudProjectNumber: '42',
        fetchChallenge: fetcher(),
      );
      final text = captureDigestText(const {}, [(mediaId: 'med_a', sha256: e)]);
      expect(native.lastRequestHash, sha256.convert(boundChallenge(challengeBytes, text)).toString());
      expect(proof?['media'], isEmpty);
      expect(proof?['files'], [
        {'mediaId': 'med_a', 'sha256': e},
      ]);
    });

    test('a proof without documents carries no files key', () async {
      final proof = await signCapture(
        media: {'selfie': selfie},
        platform: 'ios',
        native: FakeNative(),
        fetchChallenge: fetcher(),
      );
      expect(proof?.containsKey('files'), isFalse);
    });

    test('the proof goes beside the liveness claim in the device block', () {
      final device = <String, dynamic>{
        'flowLanguage': 'en',
        'integrity': {'liveness': 'gestures'},
      };
      addCaptureProof(device, {'media': const {}});
      expect(device['integrity'], {
        'liveness': 'gestures',
        'captureProof': {'media': const {}},
      });
      final untouched = <String, dynamic>{'flowLanguage': 'en'};
      addCaptureProof(untouched, null);
      expect(untouched, {'flowLanguage': 'en'});
    });
  });
}
