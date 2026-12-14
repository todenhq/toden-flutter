import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/liveness/signed_capture.dart';
import 'package:toden_flutter/src/services/device_attestation.dart';
import 'package:toden_flutter/src/services/device_intel_platform.dart';

import 'device_intel_fakes.dart';

// ─── Device attestation + mobile signals (wire contract §2) ──────────────────
//
// The native half is faked: what is pinned here is the payload shape, the
// hashes handed to the platform, and that every failure is an OMISSION.

void main() {
  group('iOS App Attest', () {
    test('asserts with the stored key; clientDataHash is SHA-256(challenge)',
        () async {
      final native = FakeNative();
      final keys = <String?>[];
      final out = await collectAttestation(
          platform: 'ios', native: native, fetchChallenge: fetcher(keys: keys));
      expect(out, {
        'platform': 'ios',
        'kind': 'app_attest',
        'challengeId': 'ch_1',
        'keyId': 'key-1',
        'assertion': 'QVNT',
      });
      expect(keys, ['key-1']);
      expect(native.lastAttest, isFalse);
      expect(native.lastHash, sha256.convert(challengeBytes).bytes);
    });

    test('attests when the server asks, or when there is no key yet', () async {
      final native = FakeNative();
      final asked = await collectAttestation(
          platform: 'ios',
          native: native,
          fetchChallenge: fetcher(attest: true));
      expect(asked!['attestation'], 'QVRU');
      expect(asked.containsKey('assertion'), isFalse);

      native.state = {'supported': true, 'keyId': null};
      final fresh = await collectAttestation(
          platform: 'ios', native: native, fetchChallenge: fetcher());
      expect(fresh!['keyId'], 'new-key');
      expect(native.lastAttest, isTrue);
    });

    test(
        'sends the fresh key the device attested when its stored key could not assert',
        () async {
      // The stored key was unusable, so the native half attested a new one
      // over the same challenge and answered with an attestation.
      final native = FakeNative()
        ..attestOut = {'keyId': 'replacement-key', 'attestation': 'TkVX'};
      final out = await collectAttestation(
          platform: 'ios', native: native, fetchChallenge: fetcher());
      expect(out, {
        'platform': 'ios',
        'kind': 'app_attest',
        'challengeId': 'ch_1',
        'keyId': 'replacement-key',
        'attestation': 'TkVX',
      });
      expect(native.lastAttest, isFalse);
    });

    test('unsupported, refused challenge, missing answer and timeout all omit',
        () async {
      final native = FakeNative()..state = {'supported': false};
      expect(
          await collectAttestation(
              platform: 'ios', native: native, fetchChallenge: fetcher()),
          isNull);

      native.state = {'supported': true, 'keyId': 'k'};
      expect(
          await collectAttestation(
              platform: 'ios',
              native: native,
              fetchChallenge: fetcher(fail: true)),
          isNull);

      native.attestOut = {'keyId': 'k'}; // no assertion came back
      expect(
          await collectAttestation(
              platform: 'ios', native: native, fetchChallenge: fetcher()),
          isNull);

      native
        ..attestOut = null
        ..delay = const Duration(milliseconds: 200);
      expect(
          await collectAttestation(
              platform: 'ios',
              native: native,
              fetchChallenge: fetcher(),
              budget: const Duration(milliseconds: 20)),
          isNull);
    });
  });

  group('Android Play Integrity', () {
    test('requestHash is lowercase hex SHA-256 of the challenge', () async {
      final native = FakeNative();
      final out = await collectAttestation(
          platform: 'android',
          native: native,
          fetchChallenge: fetcher(),
          cloudProjectNumber: '123456789');
      expect(out, {
        'platform': 'android',
        'kind': 'play_integrity',
        'challengeId': 'ch_1',
        'token': 'pi-token',
      });
      expect(native.lastRequestHash, sha256.convert(challengeBytes).toString());
      expect(native.lastRequestHash, matches(RegExp(r'^[0-9a-f]{64}$')));
    });

    // The bytes kyc-core's attestation/bind.test.ts pins, and the React
    // Native copies (signedCapture.test.ts, PlayIntegrityClientTest.kt): the
    // server's challenge is the bytes 0x00 to 0x1f.
    test('the shared vector: the device check', () async {
      final native = FakeNative();
      await collectAttestation(
          platform: 'android',
          native: native,
          fetchChallenge: fetcher(),
          cloudProjectNumber: '123456789012');
      expect(native.lastRequestHash,
          '630dcd2966c4336691125448bbb25b4ff412a49c732db2c8abc1b8581bd710dd');
    });

    test('the shared vector: a signed capture with two document photos',
        () async {
      final native = FakeNative();
      final proof = await signCapture(
        media: {'selfie': 'a' * 64, 'livenessVideo': 'b' * 64},
        files: [
          (mediaId: 'med_b', sha256: 'd' * 64),
          (mediaId: 'med_a', sha256: 'e' * 64),
        ],
        platform: 'android',
        native: native,
        fetchChallenge: fetcher(),
        cloudProjectNumber: '123456789012',
      );
      expect(proof, isNotNull);
      expect(native.lastRequestHash,
          '6e6fb0e18c871b1818925bdab9111c6ed2f90ab7c711a9ccc99327c0b098ade0');
      expect(native.lastRequestHash!.length, 64); // Google allows 500.
    });

    test('no cloud project: no challenge is even requested', () async {
      final keys = <String?>[];
      expect(
          await collectAttestation(
              platform: 'android',
              native: FakeNative(),
              fetchChallenge: fetcher(keys: keys)),
          isNull);
      expect(keys, isEmpty);
    });

    test('no token omits', () async {
      final native = FakeNative()..token = null;
      expect(
          await collectAttestation(
              platform: 'android',
              native: native,
              fetchChallenge: fetcher(),
              cloudProjectNumber: '1'),
          isNull);
    });
  });

  group('warming Play Integrity when the config names the project', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('kyc_sdk_flutter/device_intel');
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
    });

    tearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));

    test('asks the Android half to prepare for the served project, trimmed',
        () async {
      await warmPlayIntegrity(
          platform: 'android', cloudProjectNumber: ' 123456789012 ');
      expect(calls.single.method, 'playIntegrityWarm');
      expect(calls.single.arguments, {'cloudProjectNumber': '123456789012'});
    });

    test('does nothing on iOS or without a project', () async {
      await warmPlayIntegrity(
          platform: 'ios', cloudProjectNumber: '123456789012');
      for (final project in [null, '', '  ']) {
        await warmPlayIntegrity(
            platform: 'android', cloudProjectNumber: project);
      }
      expect(calls, isEmpty);
    });

    test('never throws when the native half fails or is missing', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
              channel, (call) async => throw PlatformException(code: 'x'));
      await warmPlayIntegrity(platform: 'android', cloudProjectNumber: '1');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      await warmPlayIntegrity(platform: 'android', cloudProjectNumber: '1');
    });
  });
}
