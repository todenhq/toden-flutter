import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/business_application.dart';
import 'package:toden_flutter/src/config/document_capture_preview.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/config/verification_config.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/screens/business_document_upload_card.dart';
import 'package:toden_flutter/src/screens/proof_of_address_uploaded_row.dart';
import 'package:toden_flutter/src/screens/supporting_document_card.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/services/restored_media.dart';
import 'package:toden_flutter/src/widgets/document_card.dart';
import 'package:toden_flutter/src/widgets/document_viewer.dart';
import 'package:toden_flutter/src/widgets/signature_preview.dart';
import 'package:toden_flutter/src/widgets/uploaded_document_page.dart';
import 'package:toden_flutter/src/widgets/verification_flow_scope.dart';

// ─── A resumed session's uploads show their real files ───────────────────────
//
// Saved progress carries media ids, never bytes, so a session closed and
// reopened has its uploads back as ids. Their files are fetched back from the
// session's media route and drawn as a fresh upload is: proof of address,
// company and supporting documents, and a signature signed on screen. Only ids
// restored with the progress are asked for, each once. Synthetic ids only.

/// A 1×1 PNG. Nothing here inspects the pixels.
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

const _session = 'ses_resumed';

// ── The api, over a fake HTTP adapter ────────────────────────────────────────

class _MediaAdapter implements HttpClientAdapter {
  _MediaAdapter(this.answer);

  final ResponseBody Function(RequestOptions options) answer;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return answer(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _file(Uint8List bytes, String type) =>
    ResponseBody.fromBytes(bytes, 200, headers: {
      Headers.contentTypeHeader: [type],
    });

ResponseBody _notFound() =>
    ResponseBody.fromString(jsonEncode({'error': 'not_found'}), 404, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });

VerificationApiService _api(_MediaAdapter adapter) => VerificationApiService(
      baseUrl: 'https://api.example',
      apiKey: 'pk_test_restored',
      httpClientAdapter: adapter,
    );

// ── A fake fetch, for the widgets: every ask recorded, answered by hand ──────

class _FakeFetch {
  final List<String> asked = [];
  final Map<String, Completer<SessionMediaPreview>> pending = {};

  Future<SessionMediaPreview> call(String sessionId, String mediaId) {
    expect(sessionId, _session);
    asked.add(mediaId);
    return (pending[mediaId] = Completer<SessionMediaPreview>()).future;
  }

  void answer(String mediaId, {String type = 'image/png'}) =>
      pending[mediaId]!.complete(SessionMediaPreview(bytes: _png, contentType: type));

  void fail(String mediaId, {int status = 404}) => pending[mediaId]!
      .completeError(VerificationApiException(statusCode: status, error: 'x'));
}

RestoredMedia _restored(_FakeFetch fetch, List<String> ids) => RestoredMedia()
  ..remember(sessionId: _session, mediaIds: ids, fetch: fetch.call);

Future<void> _pump(WidgetTester tester, RestoredMedia media, Widget child) =>
    tester.pumpWidget(ProviderScope(
      overrides: [restoredMediaProvider.overrideWithValue(media)],
      child: MaterialApp(
        theme: ThemeData(extensions: const [UiColorScheme.light]),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(width: 390, child: Center(child: child)),
          ),
        ),
      ),
    ));

final _skeleton = find.byKey(const ValueKey('kyc.mediaSkeleton'));

// ── A flow mounting a session, as pinned_workflow_test.dart mounts one ──────

class _SessionApi extends VerificationApiService {
  _SessionApi(this.answer, _MediaAdapter adapter)
      : super(
            baseUrl: 'https://api.example',
            apiKey: 'pk_test_restored',
            httpClientAdapter: adapter);

  final SessionStartResponse answer;

  @override
  Future<SessionStartResponse> startSession({
    String? externalUserId,
    String? workflowId,
    String? deviceRef,
    Map<String, dynamic>? device,
  }) async =>
      answer;

  @override
  Future<void> saveProgress(
      String sessionId, Map<String, dynamic> progress) async {}
}

Future<ProviderContainer> _mountFlow(
    SessionStartResponse answer, _MediaAdapter adapter) async {
  final c = ProviderContainer(overrides: [
    ...verificationFlowOverrides(
      const VerificationConfig(apiKey: 'pk_test_restored', country: 'NG'),
      const ServerSdkConfig(status: ServerConfigStatus.ready),
    ),
    verificationApiServiceProvider.overrideWithValue(_SessionApi(answer, adapter)),
  ]);
  c.read(kYCNotifierProvider);
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (c.read(kYCNotifierProvider).sessionId == null &&
      DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  return c;
}

void main() {
  group('the session media route', () {
    test('a restored upload asks for its preview with the session, key and device',
        () async {
      final adapter = _MediaAdapter((_) => _file(_png, 'image/png'));
      final file = await _api(adapter).sessionMediaPreview(
          _session, 'med_restored_front',
          deviceRef: 'device-synthetic-flutter');
      final request = adapter.requests.single;
      expect(request.method, 'GET');
      expect(request.path, '/api/v1/session/ses_resumed/media/med_restored_front');
      expect(request.headers['Authorization'], 'Bearer pk_test_restored');
      expect(request.headers['X-SDK-Version'], isNotNull);
      expect(request.headers['X-Myaza-Device-Id'], 'device-synthetic-flutter');
      expect(file.bytes, _png);
      expect(file.contentType, 'image/png');
      expect(file.isPdf, isFalse);
    });

    test('a PDF says so', () async {
      final adapter = _MediaAdapter((_) => _file(_png, 'application/pdf'));
      final file =
          await _api(adapter).sessionMediaPreview(_session, 'med_restored_pdf');
      expect(file.isPdf, isTrue);
    });

    test('a refusal is a 404', () async {
      final adapter = _MediaAdapter((_) => _notFound());
      await expectLater(
        _api(adapter).sessionMediaPreview(_session, 'med_restored_gone'),
        throwsA(isA<VerificationApiException>()
            .having((e) => e.statusCode, 'statusCode', 404)),
      );
    });
  });

  group('a resumed flow', () {
    test('learns the restored ids and fetches them through its session',
        () async {
      final adapter = _MediaAdapter((_) => _file(_png, 'image/jpeg'));
      final c = await _mountFlow(
        const SessionStartResponse(
          sessionId: 'ses_resumed_flow',
          resumed: true,
          progress: {
            'step': 'proof-of-address',
            'mediaIds': {'proofOfAddress': 'med_restored_poa'},
            'data': <String, dynamic>{},
          },
        ),
        adapter,
      );
      addTearDown(c.dispose);
      final media = c.read(restoredMediaProvider);
      expect(media.isRestored('med_restored_poa'), isTrue);
      expect(media.isRestored('med_fresh_poa'), isFalse);
      final file = await media.preview('med_restored_poa')!.future;
      expect(file?.contentType, 'image/jpeg');
      final request = adapter.requests
          .singleWhere((r) => r.path.contains('/media/'));
      expect(request.path,
          '/api/v1/session/ses_resumed_flow/media/med_restored_poa');
      expect(request.headers['Authorization'], 'Bearer pk_test_restored');
    });

    test('a fresh session restores nothing to fetch', () async {
      final adapter = _MediaAdapter((_) => _file(_png, 'image/jpeg'));
      final c = await _mountFlow(
        const SessionStartResponse(sessionId: 'ses_fresh', resumed: false),
        adapter,
      );
      addTearDown(c.dispose);
      expect(c.read(restoredMediaProvider).preview('med_restored_poa'), isNull);
      expect(adapter.requests.where((r) => r.path.contains('/media/')), isEmpty);
    });
  });

  group('which saved ids are previewed', () {
    test('the document kinds of the saved progress, never the selfie', () {
      final ids = restoredPreviewIdsOf({
        'mediaIds': {
          'documentFront': 'med_restored_front',
          'documentBack': 'med_restored_back',
          'proofOfAddress': 'med_restored_poa',
          'selfie': 'med_restored_selfie',
          'documentFrontVideo': 'med_restored_video',
          'addressPhoto': 'med_restored_entrance',
        },
        'data': {
          'supportingDocuments': [
            {'type': 'mandate', 'mediaId': 'med_restored_signature', 'method': 'drawn'},
            {'type': 'bank_letter', 'mediaId': 'med_restored_letter'},
          ],
          'businessApplication': {
            'documents': [
              {'type': 'incorporation_certificate', 'mediaId': 'med_restored_cert'},
            ],
          },
          'multiIdSlots': [
            {
              'idType': 'national_id',
              'documentFront': 'med_restored_slot_front',
              'documentBack': 'med_restored_slot_back',
              'documentFrontVideo': 'med_restored_slot_video',
            },
          ],
        },
      });
      expect(ids, {
        'med_restored_front',
        'med_restored_back',
        'med_restored_poa',
        'med_restored_signature',
        'med_restored_letter',
        'med_restored_cert',
        'med_restored_slot_front',
        'med_restored_slot_back',
      });
    });

    test('an old or odd snapshot restores less, never throws', () {
      expect(restoredPreviewIdsOf(const {}), isEmpty);
      expect(
        restoredPreviewIdsOf({
          'mediaIds': 'x',
          'data': {'supportingDocuments': 'x', 'multiIdSlots': [1, null]},
        }),
        isEmpty,
      );
    });
  });

  group('the cache', () {
    test('asks once per media id, and never for a fresh upload', () async {
      final fetch = _FakeFetch();
      final media = _restored(fetch, ['med_restored_poa']);
      final first = media.preview('med_restored_poa');
      final again = media.preview('med_restored_poa');
      expect(identical(first, again), isTrue);
      expect(media.preview('med_fresh_upload'), isNull);
      expect(media.preview(null), isNull);
      fetch.answer('med_restored_poa');
      await first!.future;
      expect(media.preview('med_restored_poa')!.value?.bytes, _png);
      expect(fetch.asked, ['med_restored_poa']);
    });

    test('a 404 is final; another failure is asked again by a later caller',
        () async {
      final fetch = _FakeFetch();
      final media = _restored(fetch, ['med_restored_gone', 'med_restored_flaky']);
      final gone = media.preview('med_restored_gone')!;
      final flaky = media.preview('med_restored_flaky')!;
      fetch.fail('med_restored_gone');
      fetch.fail('med_restored_flaky', status: 0);
      expect(await gone.future, isNull);
      expect(await flaky.future, isNull);
      expect(identical(media.preview('med_restored_gone'), gone), isTrue);
      expect(identical(media.preview('med_restored_flaky'), flaky), isFalse);
      expect(fetch.asked,
          ['med_restored_gone', 'med_restored_flaky', 'med_restored_flaky']);
    });

    test('another session starts the list again', () {
      final fetch = _FakeFetch();
      final media = _restored(fetch, ['med_restored_poa']);
      media.remember(
          sessionId: 'ses_other', mediaIds: const [], fetch: fetch.call);
      expect(media.isRestored('med_restored_poa'), isFalse);
    });
  });

  group('the ID review', () {
    VerificationState state({String? front, String? back}) =>
        const VerificationState().copyWith(
          mediaIds: VerificationMediaIds(documentFront: front, documentBack: back),
        );
    bool restored(String? id) => id != null && id.startsWith('med_restored');

    test('reopens on restored sides', () {
      expect(
        restoredReviewSides(
            state(front: 'med_restored_front', back: 'med_restored_back'),
            isRestored: restored,
            needsBack: true),
        (front: 'med_restored_front', back: 'med_restored_back'),
      );
      expect(
        restoredReviewSides(state(front: 'med_restored_front'),
            isRestored: restored, needsBack: false),
        (front: 'med_restored_front', back: null),
      );
    });

    test('a fresh capture, or a two-sided ID missing its back, is the camera',
        () {
      expect(
        restoredReviewSides(state(front: 'med_fresh_front'),
            isRestored: restored, needsBack: false),
        isNull,
      );
      expect(
        restoredReviewSides(state(front: 'med_restored_front'),
            isRestored: restored, needsBack: true),
        isNull,
      );
    });
  });

  group('the uploaded page', () {
    testWidgets('a restored upload shows the page skeleton, then its file',
        (tester) async {
      final fetch = _FakeFetch();
      await _pump(
          tester,
          _restored(fetch, ['med_restored_poa']),
          const UploadedDocumentPage(
              label: 'Utility bill', mediaId: 'med_restored_poa'));
      expect(_skeleton, findsOneWidget);
      expect(tester.getSize(_skeleton),
          const Size(UploadedDocumentPage.width, UploadedDocumentPage.height));
      fetch.answer('med_restored_poa');
      await tester.pump();
      expect(_skeleton, findsNothing);
      expect(find.byType(DocumentCard), findsOneWidget);
      expect(fetch.asked, ['med_restored_poa']);
      // Tap to enlarge, as a fresh upload.
      await tester.tap(find.byType(DocumentCard));
      await tester.pumpAndSettle();
      expect(find.byType(DocumentViewer), findsOneWidget);
    });

    testWidgets('a failed fetch falls back to the plain page', (tester) async {
      final fetch = _FakeFetch();
      await _pump(
          tester,
          _restored(fetch, ['med_restored_gone']),
          const UploadedDocumentPage(
              label: 'Utility bill', mediaId: 'med_restored_gone'));
      fetch.fail('med_restored_gone');
      await tester.pump();
      await tester.pump();
      expect(_skeleton, findsNothing);
      expect(find.byType(DocumentCard), findsNothing);
      expect(find.byKey(const ValueKey('kyc.uploadedDocumentPage')),
          findsOneWidget);
      // Rebuilds do not ask again.
      await tester.pump(const Duration(seconds: 1));
      expect(fetch.asked, ['med_restored_gone']);
    });

    testWidgets('a restored PDF is the PDF page', (tester) async {
      final fetch = _FakeFetch();
      await _pump(
          tester,
          _restored(fetch, ['med_restored_pdf']),
          const UploadedDocumentPage(
              label: 'Bank statement', mediaId: 'med_restored_pdf'));
      fetch.answer('med_restored_pdf', type: 'application/pdf');
      await tester.pump();
      expect(find.text('PDF'), findsOneWidget);
      expect(find.byType(DocumentCard), findsNothing);
    });

    testWidgets('a fresh upload is unchanged and never fetches',
        (tester) async {
      final fetch = _FakeFetch();
      await _pump(
          tester,
          _restored(fetch, ['med_restored_poa']),
          Column(children: [
            UploadedDocumentPage(
                label: 'Utility bill', bytes: _png, mediaId: 'med_fresh_poa'),
            const UploadedDocumentPage(
                label: 'Bank statement', mediaId: 'med_fresh_letter'),
          ]));
      expect(find.byType(DocumentCard), findsOneWidget);
      expect(_skeleton, findsNothing);
      expect(fetch.asked, isEmpty);
    });

    testWidgets('two pages of one upload ask once', (tester) async {
      final fetch = _FakeFetch();
      await _pump(
          tester,
          _restored(fetch, ['med_restored_cert']),
          const Column(children: [
            UploadedDocumentPage(label: 'Certificate', mediaId: 'med_restored_cert'),
            UploadedDocumentPage(label: 'Certificate', mediaId: 'med_restored_cert'),
          ]));
      fetch.answer('med_restored_cert');
      await tester.pump();
      expect(find.byType(DocumentCard), findsNWidgets(2));
      expect(fetch.asked, ['med_restored_cert']);
    });

    testWidgets('with no flow above, a page draws as before', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: const [UiColorScheme.light]),
        home: const Scaffold(
          body: Center(
            child: UploadedDocumentPage(
                label: 'Utility bill', mediaId: 'med_restored_poa'),
          ),
        ),
      ));
      expect(_skeleton, findsNothing);
      expect(find.byKey(const ValueKey('kyc.uploadedDocumentPage')),
          findsOneWidget);
    });
  });

  group('the surfaces pass the id', () {
    testWidgets('proof of address', (tester) async {
      final fetch = _FakeFetch();
      await _pump(
          tester,
          _restored(fetch, ['med_restored_poa']),
          PoaUploadedCard(
            fileName: null,
            typeLabel: 'Utility bill',
            previewBytes: null,
            isPdf: false,
            mediaId: 'med_restored_poa',
            onReplace: () {},
            onRemove: () {},
          ));
      fetch.answer('med_restored_poa');
      await tester.pump();
      expect(find.byType(DocumentCard), findsOneWidget);
    });

    testWidgets('a company document, and a saved PDF never fetches',
        (tester) async {
      final fetch = _FakeFetch();
      BusinessDocumentUploadCard card(String mediaId, {bool pdf = false}) =>
          BusinessDocumentUploadCard(
            title: 'Legal presence',
            uploaded: BusinessDocumentUpload(
              type: 'incorporation_certificate',
              mediaId: mediaId,
              fileName: '',
              isPdf: pdf,
            ),
            uploading: false,
            error: null,
            previewBytes: null,
            isPdf: false,
            onChoose: () {},
            onRemove: () {},
          );
      await _pump(
          tester,
          _restored(fetch, ['med_restored_cert', 'med_restored_cert_pdf']),
          Column(children: [
            card('med_restored_cert'),
            card('med_restored_cert_pdf', pdf: true),
          ]));
      fetch.answer('med_restored_cert');
      await tester.pump();
      expect(find.byType(DocumentCard), findsOneWidget);
      expect(find.text('PDF'), findsOneWidget);
      expect(fetch.asked, ['med_restored_cert']);
    });

    testWidgets('a supporting document', (tester) async {
      final fetch = _FakeFetch();
      await _pump(
          tester,
          _restored(fetch, ['med_restored_letter']),
          const SupportingDocumentCard(
            position: 1,
            total: 1,
            label: 'Bank letter',
            description: null,
            required: true,
            reads: [],
            fileName: 'bank_letter',
            uploading: false,
            mediaId: 'med_restored_letter',
          ));
      fetch.answer('med_restored_letter');
      await tester.pump();
      expect(find.byType(DocumentCard), findsOneWidget);
    });
  });

  group('a signature signed on screen', () {
    final restoredTile =
        find.byKey(const ValueKey('kyc.signaturePreview.restored'));
    final penMark = find.byKey(const ValueKey('kyc.signaturePreview.penMark'));

    Widget row(String mediaId) => SignedSignatureRow(
          drawing: null,
          mediaId: mediaId,
          label: 'Mandate',
          onEdit: () {},
          onRemove: () {},
        );

    testWidgets('a restored signature shows its saved picture',
        (tester) async {
      final fetch = _FakeFetch();
      await _pump(tester, _restored(fetch, ['med_restored_signature']),
          row('med_restored_signature'));
      expect(_skeleton, findsOneWidget);
      expect(tester.getSize(_skeleton), const Size(72, 40));
      fetch.answer('med_restored_signature');
      await tester.pump();
      expect(restoredTile, findsOneWidget);
      expect(penMark, findsNothing);
      expect(fetch.asked, ['med_restored_signature']);
    });

    testWidgets('a failed fetch keeps the pen mark', (tester) async {
      final fetch = _FakeFetch();
      await _pump(tester, _restored(fetch, ['med_restored_signature']),
          row('med_restored_signature'));
      fetch.fail('med_restored_signature');
      await tester.pump();
      await tester.pump();
      expect(penMark, findsOneWidget);
      expect(restoredTile, findsNothing);
    });

    testWidgets('a signature from this run never fetches', (tester) async {
      final fetch = _FakeFetch();
      await _pump(tester, _restored(fetch, ['med_restored_signature']),
          row('med_fresh_signature'));
      expect(penMark, findsOneWidget);
      expect(fetch.asked, isEmpty);
    });

    testWidgets('the supporting card shows it in its Signed row',
        (tester) async {
      final fetch = _FakeFetch();
      await _pump(
          tester,
          _restored(fetch, ['med_restored_signature']),
          const SupportingDocumentCard(
            position: 1,
            total: 1,
            label: 'Mandate',
            description: null,
            required: true,
            reads: [],
            fileName: 'mandate',
            uploading: false,
            drawn: true,
            mediaId: 'med_restored_signature',
          ));
      fetch.answer('med_restored_signature');
      await tester.pump();
      expect(restoredTile, findsOneWidget);
      expect(find.byType(SignedSignatureRow), findsOneWidget);
    });
  });
}
