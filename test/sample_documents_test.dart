import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/sample_documents.dart';
import 'package:toden_flutter/src/config/upload_capture.dart';
import 'package:toden_flutter/src/services/api_service.dart';

// ─── Sandbox sample documents (mirrors the web SDK's lib/sample-documents) ───
//
// Offered in Sandbox only; a picked sample's bytes stand in for the photo,
// and its upload names the sample's id, so the server stores its own copy and
// nothing on the device is sent.

SampleDocument _sample(String id, String kind, List<String> types, [List<String>? documents = const []]) => SampleDocument(
      id: id,
      kind: kind,
      label: id,
      mediaTypes: types,
      documents: documents,
      imageUrl: 'https://api.example/api/kyc/assets/sample-documents/$id.jpg',
      width: 10,
      height: 10,
    );

final _samples = [
  _sample('sample_id_card_front', 'id_front', ['document_front']),
  _sample('sample_id_card_back', 'id_back', ['document_back']),
  _sample('sample_passport', 'passport', ['document_front']),
  _sample('sample_utility_bill', 'proof_of_address', ['proof_of_address', 'supporting_document'], ['utility_bill', 'electricity_bill', 'water_bill']),
  _sample('sample_bank_statement', 'proof_of_address', ['proof_of_address', 'supporting_document'], ['bank_statement', 'proof_of_funds']),
  _sample('sample_employment_letter', 'supporting_document', ['supporting_document'], ['employment_letter', 'employer_letter']),
  _sample('sample_signature', 'supporting_document', ['supporting_document'], ['signature', 'signature_specimen']),
];

/// Records each request and answers like the server.
class _Server implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final body = options.path.endsWith('/sample-documents')
        ? {
            'samples': [
              {
                'id': 'sample_passport',
                'kind': 'passport',
                'label': 'Sample passport',
                'mediaTypes': ['document_front'],
                'documents': [],
                'imageUrl': 'http://192.168.1.9:3001/api/kyc/assets/sample-documents/passport.jpg',
                'width': 1250,
                'height': 880,
              },
              'not a sample',
            ],
          }
        : {'mediaId': 'med_sample', 'sampleId': 'sample_passport'};
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('samples are offered in Sandbox and Development, never Production', () {
    expect(sampleDocumentsOffered('SANDBOX'), isTrue);
    expect(sampleDocumentsOffered('DEVELOPMENT'), isTrue);
    for (final environment in ['PRODUCTION', null]) {
      expect(sampleDocumentsOffered(environment), isFalse);
    }
  });

  test('each ID side gets one sample, so it is picked at once', () {
    ids(String type, {bool passport = false}) => samplesForInput(_samples, type, passport: passport).map((s) => s.id).toList();
    expect(ids('document_front'), ['sample_id_card_front']);
    expect(ids('document_front', passport: true), ['sample_passport']);
    expect(ids('document_back'), ['sample_id_card_back']);
    expect(ids('selfie'), isEmpty);
  });

  // 2026-12-11: an "Identity slip" offered, and took, the employment letter.
  List<String> forDocument(String type, String? document, [List<SampleDocument>? from]) =>
      samplesForInput(from ?? _samples, type, document: document).map((s) => s.id).toList();

  test('Utility bill gets only the utility bill, and the offer follows the chosen kind', () {
    expect(forDocument('proof_of_address', 'utility_bill'), ['sample_utility_bill']);
    expect(forDocument('proof_of_address', 'bank_statement'), ['sample_bank_statement']);
    expect(forDocument('proof_of_address', 'tenancy_agreement'), isEmpty);
  });

  test('Identity slip gets no sample; an employment letter gets the letter', () {
    expect(forDocument('supporting_document', 'identity_slip'), isEmpty);
    expect(forDocument('supporting_document', 'employment_letter'), ['sample_employment_letter']);
  });

  // 2026-12-12: "Identity slip" showed no "Use a sample document" after the
  // signature card was skipped: no sample was an identity slip. Core now lists
  // one; an older server's list (above) still offers none.
  test("Identity slip gets the server's identity slip sample", () {
    final withSlip = [
      ..._samples,
      _sample('sample_identity_slip', 'supporting_document', ['supporting_document'], ['identity_slip']),
    ];
    expect(forDocument('supporting_document', 'identity_slip', withSlip), ['sample_identity_slip']);
    expect(forDocument('supporting_document', 'employment_letter', withSlip), ['sample_employment_letter']);
  });

  test('signature gets the signature, for a slot that can be signed whatever its key', () {
    expect(forDocument('supporting_document', 'signature_specimen'), ['sample_signature']);
    expect(supportingSampleDocument('wet_signature', drawable: true), 'signature');
    expect(supportingSampleDocument('identity_slip', drawable: false), 'identity_slip');
    expect(forDocument('supporting_document', supportingSampleDocument('wet_signature', drawable: true)), ['sample_signature']);
    expect(forDocument('proof_of_address', 'signature'), isEmpty);
  });

  test('a document input that names no document gets nothing', () {
    expect(forDocument('supporting_document', null), isEmpty);
    expect(forDocument('proof_of_address', null), isEmpty);
  });

  test('an older server with no documents field gets none for a named input, and still the ID sides', () {
    final older = [
      for (final s in _samples) _sample(s.id, s.kind, s.mediaTypes, null),
    ];
    expect(forDocument('proof_of_address', 'utility_bill', older), isEmpty);
    expect(forDocument('supporting_document', 'employment_letter', older), isEmpty);
    expect(samplesForInput(older, 'document_front').map((s) => s.id), ['sample_id_card_front']);
  });

  test('an ID card front brings its back; a passport brings nothing', () {
    expect(backSampleFor(_samples, _samples[0])?.id, 'sample_id_card_back');
    expect(backSampleFor(_samples, _samples[2]), isNull);
    expect(isPassportIdType('international_passport'), isTrue);
    expect(isPassportIdType('nin'), isFalse);
  });

  // 2026-12-11: three sample ID cards, one per invented holder, each front naming its own back.
  group('three sample ID cards', () {
    SampleDocument card(String n, String side, [String? backId]) => SampleDocument(
          id: 'sample_id_card_$side$n',
          kind: side == 'front' ? 'id_front' : 'id_back',
          label: 'Sample ID card $side$n',
          mediaTypes: [side == 'front' ? 'document_front' : 'document_back'],
          documents: const [],
          backId: backId,
          imageUrl: 'https://api.example/$side$n.jpg',
          width: 1012,
          height: 638,
        );
    final three = [
      card('', 'front', 'sample_id_card_back'), card('', 'back'),
      card('_2', 'front', 'sample_id_card_back_2'), card('_2', 'back'),
      card('_3', 'front', 'sample_id_card_back_3'), card('_3', 'back'),
    ];

    test('offers all three fronts to choose from, and all three backs for a back', () {
      expect(samplesForInput(three, 'document_front').map((s) => s.id),
          ['sample_id_card_front', 'sample_id_card_front_2', 'sample_id_card_front_3']);
      expect(samplesForInput(three, 'document_back'), hasLength(3));
    });

    test("brings the picked front's own back", () {
      expect(backSampleFor(three, three[2])?.id, 'sample_id_card_back_2');
      expect(backSampleFor(three, three[4])?.id, 'sample_id_card_back_3');
    });

    test('falls back to the first back when the server names none (an older server)', () {
      final older = [for (final s in three) card(s.id.replaceAll(RegExp(r'^sample_id_card_(front|back)'), ''), s.kind == 'id_front' ? 'front' : 'back')];
      expect(backSampleFor(older, older[4])?.id, 'sample_id_card_back');
    });

    test('reads backId from the server', () {
      final front = SampleDocument.fromJson({
        'id': 'sample_id_card_front_2', 'kind': 'id_front', 'label': 'Sample ID card, Elena Sofia', 'mediaTypes': ['document_front'],
        'documents': <String>[], 'backId': 'sample_id_card_back_2', 'imageUrl': 'https://api.example/f2.jpg', 'width': 1012, 'height': 638,
      });
      expect(front?.backId, 'sample_id_card_back_2');
      expect(_samples[0].backId, isNull);
    });
  });

  test('the list is read from the server this SDK talks to', () async {
    final server = _Server();
    final api = VerificationApiService(baseUrl: 'http://localhost:3001', apiKey: 'pk_test_x', httpClientAdapter: server);
    final samples = await api.sampleDocuments();
    expect(samples.map((s) => s.id), ['sample_passport']);
    expect(samples.single.imageUrl, 'http://localhost:3001/api/v1/assets/sample-documents/passport.jpg');
    expect(samples.single.documents, isEmpty);
  });

  test('a picked sample is uploaded by its id to /upload/sample, with no file sent', () async {
    final server = _Server();
    final api = VerificationApiService(
      baseUrl: 'https://api.example',
      apiKey: 'pk_test_x',
      uploadSession: () => 'sess_1',
      httpClientAdapter: server,
    );
    final bytes = Uint8List.fromList([0xff, 0xd8, 0xff]);
    rememberSampleBytes(bytes, 'sample_passport');
    expect(sampleIdOfBytes(bytes), 'sample_passport');
    final id = await api.upload(bytes, 'image/jpeg', MediaType.documentFront, capture: UploadCapture.upload);
    expect(id, 'med_sample');
    expect(server.requests.single.path, '/api/v1/upload/sample');
    expect(server.requests.single.data, {'sampleId': 'sample_passport', 'type': 'document_front', 'sessionId': 'sess_1'});
  });

  test('other bytes, even equal ones, upload as a file', () {
    final bytes = Uint8List.fromList([0xff, 0xd8, 0xff]);
    rememberSampleBytes(bytes, 'sample_passport');
    expect(sampleIdOfBytes(Uint8List.fromList([0xff, 0xd8, 0xff])), isNull);
  });
}
