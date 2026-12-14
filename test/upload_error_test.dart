import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/signature.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/config/upload_capture.dart';
import 'package:toden_flutter/src/config/upload_error.dart';
import 'package:toden_flutter/src/i18n/english_texts.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show ServerConfigStatus, ServerSdkConfig;
import 'package:toden_flutter/src/i18n/translate.dart';
import 'package:toden_flutter/src/screens/address/address_photo_actions.dart';
import 'package:toden_flutter/src/screens/business_documents_screen.dart';
import 'package:toden_flutter/src/screens/proof_of_address_screen.dart';
import 'package:toden_flutter/src/screens/supporting_documents_screen.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/immersive_controls.dart'
    show kDocumentShutterKey;
import 'package:toden_flutter/src/widgets/photo_saving_preview.dart';
import 'package:toden_flutter/src/widgets/signature_pad.dart';
import 'package:toden_flutter/src/widgets/upload_error_sheet.dart';

// ─── A failed upload opens the error sheet ───────────────────────────────────
//
// An upload that failed for want of a connection used to say so only in a
// line on the step, or on the photo's preview, which a person could miss
// (user, 2026-12-12). Every upload path now opens the upload error sheet: the
// kind of failure as its title, what to do as its line, Try again (the same
// file) and Close. The step keeps its file and preview underneath. The web
// and React Native SDKs pin the same kinds and the same order.

const _offlineTitle = 'No internet connection';
const _offlineBody =
    'Check your connection and try again. Your document has not been sent.';
const _saving = 'Saving…';

/// What the SDK's client throws when nothing answered (its dio mapping of a
/// connection error).
const _offline = VerificationApiException(
    statusCode: 0, error: 'network_error', message: 'Cannot connect');

/// A valid 1×1 PNG, the camera's still.
final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0,
  0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00,
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

// ── The classifier, against the SDK's own client ────────────────────────────

/// Answers every request with [status] and [body], or throws [error].
class _Adapter implements HttpClientAdapter {
  _Adapter({this.status = 200, this.body = '', this.error});

  final int status;
  final String body;
  final Object? error;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final e = error;
    if (e is DioExceptionType) {
      throw DioException(requestOptions: options, type: e);
    }
    if (e != null) throw e;
    return ResponseBody.fromString(body, status, headers: {
      Headers.contentTypeHeader: [
        body.startsWith('{') ? Headers.jsonContentType : 'text/html'
      ],
    });
  }

  @override
  void close({bool force = false}) {}
}

/// What the SDK's upload throws against [adapter].
Future<Object> _thrown(_Adapter adapter) async {
  final api = VerificationApiService(
      baseUrl: 'https://api.example',
      apiKey: 'pk_test_x',
      httpClientAdapter: adapter);
  try {
    await api.upload(_png, 'image/png', MediaType.supportingDocument,
        capture: UploadCapture.upload);
  } catch (e) {
    return e;
  }
  fail('the upload should have failed');
}

Future<UploadErrorKind> _kindOf(_Adapter adapter) async =>
    classifyUploadError(await _thrown(adapter)).kind;

// ── The steps ───────────────────────────────────────────────────────────────

/// Records every upload; throws [error] while it is set, else holds the
/// upload open until the test answers it.
class _Api extends VerificationApiService {
  _Api() : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

  final uploads = <Uint8List>[];
  final signatures = <SignatureDrawing>[];
  Object? error = _offline;
  final held = Completer<String>();

  @override
  Future<SessionStartResponse> startSession({
    String? externalUserId,
    String? workflowId,
    String? deviceRef,
    Map<String, dynamic>? device,
  }) async =>
      const SessionStartResponse(sessionId: 'hs_test', resumed: false);

  @override
  Future<void> saveProgress(
      String sessionId, Map<String, dynamic> progress) async {}

  @override
  Future<String> upload(Uint8List bytes, String mimeType, String type,
      {UploadCapture? capture}) {
    uploads.add(bytes);
    final e = error;
    return e != null ? Future.error(e) : held.future;
  }

  @override
  Future<String> uploadSignature(SignatureDrawing drawing) {
    signatures.add(drawing);
    final e = error;
    return e != null ? Future.error(e) : held.future;
  }
}

/// Files, answering one PDF.
class _Files extends FilePicker with MockPlatformInterfaceMixin {
  static final pdf = Uint8List.fromList(utf8.encode('%PDF-1.4 statement'));

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      FilePickerResult([
        PlatformFile(name: 'certificate.pdf', size: pdf.length, bytes: pdf),
      ]);
}

void _phone(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(393, 852);
  tester.view.viewPadding = const FakeViewPadding(top: 59, bottom: 34);
  tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
  addTearDown(tester.view.reset);
}

final _android = TargetPlatformVariant.only(TargetPlatform.android);

Future<void> _pumpStep(WidgetTester tester, _Api api, VerificationConfig config,
    Widget step) async {
  _phone(tester);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      verificationConfigProvider.overrideWithValue(config),
      verificationApiServiceProvider.overrideWithValue(api),
      preloadedServerConfigProvider.overrideWithValue(const ServerSdkConfig(
          status: ServerConfigStatus.ready, environment: 'PRODUCTION')),
    ],
    child: MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(body: SingleChildScrollView(child: step)),
    ),
  ));
  await tester.pump();
  await tester.pump();
}

Future<void> _frames(WidgetTester tester, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Real time for the photo's re-encode, until [done].
Future<void> _settle(WidgetTester tester, bool Function() done) =>
    tester.runAsync(() async {
      for (var i = 0; i < 100 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });

/// "Take a photo", then the shutter, until the photo's upload has run.
Future<void> _shoot(WidgetTester tester, _Api api) async {
  final before = api.uploads.length;
  await tester.ensureVisible(find.text('Take a photo').first);
  await tester.tap(find.text('Take a photo').first);
  await _frames(tester, 10);
  await tester.tap(find.byKey(kDocumentShutterKey));
  await tester.pump();
  await _settle(tester, () => api.uploads.length > before);
  await _frames(tester);
}

bool _sheetShowing() => find.byType(UploadErrorSheet).evaluate().isNotEmpty;

/// The camera path of a step: a connection failure opens the sheet over the
/// photo's preview; Close keeps the preview with its Try again and Retake; a
/// second failure's Try again sends the same photo again.
Future<void> _cameraPathOpensTheSheet(WidgetTester tester, _Api api) async {
  await _shoot(tester, api);
  expect(api.uploads, hasLength(1));
  expect(_sheetShowing(), isTrue);
  expect(find.text(_offlineTitle), findsOneWidget);
  expect(find.text(_offlineBody), findsOneWidget);
  expect(find.text('Try again'), findsWidgets);

  // Close: the step as it was, the photo kept with its own Try again.
  await tester.tap(find.byKey(kUploadErrorSecondaryKey));
  await _frames(tester);
  expect(_sheetShowing(), isFalse);
  expect(find.byKey(kPhotoSavingPreviewKey), findsOneWidget);
  expect(find.byKey(kPhotoSavingRetryKey), findsOneWidget);
  expect(find.byKey(kPhotoSavingRetakeKey), findsOneWidget);
  expect(api.uploads, hasLength(1));

  // The preview's Try again fails again: the sheet again.
  await tester.ensureVisible(find.byKey(kPhotoSavingRetryKey));
  await tester.tap(find.byKey(kPhotoSavingRetryKey));
  await _settle(tester, () => api.uploads.length > 1);
  await _frames(tester);
  expect(_sheetShowing(), isTrue);

  // The sheet's Try again sends the same photo, which now saves.
  api.error = null;
  await tester.tap(find.byKey(kUploadErrorRetryKey));
  await _settle(tester, () => api.uploads.length > 2);
  await _frames(tester);
  expect(_sheetShowing(), isFalse);
  expect(api.uploads, hasLength(3));
  expect(api.uploads[2], api.uploads[0]);
  expect(find.byKey(kPhotoSavingPreviewKey), findsOneWidget);
  expect(find.text(_saving), findsWidgets);
  await tester.pumpWidget(const SizedBox());
}

void main() {
  group('the texts', () {
    test('every kind has its title and line, fixed and in UK English', () {
      for (final keys in kUploadErrorKeys.values) {
        for (final key in [keys.title, keys.body]) {
          expect(kEnglishTexts[key], isNotNull, reason: key);
          expect(kCustomisableTextKeys.contains(key), isFalse, reason: key);
          expect(kEnglishTexts[key], isNot(contains('—')), reason: key);
        }
      }
      expect(kEnglishTexts['uploadError.offline.title'], _offlineTitle);
      expect(kEnglishTexts['uploadError.offline.body'], _offlineBody);
      expect(kEnglishTexts['uploadError.retry'], 'Try again');
      expect(kEnglishTexts['uploadError.close'], 'Close');
      expect(kEnglishTexts['uploadError.chooseAnother'], 'Choose another file');
    });
  });

  group('classifyUploadError', () {
    test('a device known to be offline wins over anything else', () {
      expect(
          classifyUploadError(
                  const VerificationApiException(statusCode: 500, error: 'x'),
                  offline: true)
              .kind,
          UploadErrorKind.offline);
    });

    test('no answer at all is no connection', () async {
      expect(await _kindOf(_Adapter(error: DioExceptionType.connectionError)),
          UploadErrorKind.offline);
      expect(
          await _kindOf(_Adapter(error: const SocketException('Failed host lookup'))),
          UploadErrorKind.offline);
      expect(classifyUploadError(_offline).kind, UploadErrorKind.offline);
      expect(classifyUploadError(const SocketException('refused')).kind,
          UploadErrorKind.offline);
      expect(
          classifyUploadError(DioException(
                  requestOptions: RequestOptions(),
                  type: DioExceptionType.connectionError))
              .kind,
          UploadErrorKind.offline);
    });

    test('a timeout, sending or waiting, is the upload taking too long',
        () async {
      expect(await _kindOf(_Adapter(error: DioExceptionType.sendTimeout)),
          UploadErrorKind.timeout);
      expect(await _kindOf(_Adapter(error: DioExceptionType.receiveTimeout)),
          UploadErrorKind.timeout);
      expect(await _kindOf(_Adapter(error: DioExceptionType.connectionTimeout)),
          UploadErrorKind.timeout);
      expect(classifyUploadError(TimeoutException('slow')).kind,
          UploadErrorKind.timeout);
      expect(await _kindOf(_Adapter(status: 504, body: '<html>')),
          UploadErrorKind.timeout);
      expect(await _kindOf(_Adapter(status: 408, body: '<html>')),
          UploadErrorKind.timeout);
    });

    test('a file too large: a 413, or the server saying so', () async {
      expect(await _kindOf(_Adapter(status: 413, body: '<html>Too big</html>')),
          UploadErrorKind.tooLarge);
      expect(
          await _kindOf(_Adapter(
              status: 400,
              body: jsonEncode({'error': 'File too large (max 25MB)'}))),
          UploadErrorKind.tooLarge);
    });

    test('a file type refused, and a locked PDF in its own words', () async {
      expect(
          await _kindOf(_Adapter(
              status: 400,
              body: jsonEncode({
                'error':
                    'mimeType one of image/jpeg, image/png, image/webp, video/webm, video/mp4, application/pdf'
              }))),
          UploadErrorKind.fileType);
      expect(await _kindOf(_Adapter(status: 415, body: '<html>')),
          UploadErrorKind.fileType);
      final locked = classifyUploadError(await _thrown(_Adapter(
          status: 400,
          body: jsonEncode(
              {'error': 'Locked', 'code': 'pdf_password_protected'}))));
      expect(locked.kind, UploadErrorKind.fileType);
      expect(locked.messageKey, 'general.error.pdfPasswordProtected');
    });

    test('a server fault, after its own words were checked', () async {
      expect(
          await _kindOf(_Adapter(
              status: 503,
              body: jsonEncode({'error': 'storage_unavailable'}))),
          UploadErrorKind.server);
      expect(
          await _kindOf(_Adapter(
              status: 500,
              body: jsonEncode({
                'error': 'upload_failed',
                'message': 'The file could not be uploaded. Please try again.'
              }))),
          UploadErrorKind.server);
    });

    test('anything else is Upload failed, with a 4xx sentence when there is one',
        () async {
      final said = classifyUploadError(await _thrown(_Adapter(
          status: 422,
          body: jsonEncode({
            'error': 'sample_upload_refused',
            'message': 'Sample documents are not accepted here.'
          }))));
      expect(said.kind, UploadErrorKind.other);
      expect(said.titleKey, 'uploadError.other.title');
      expect(said.serverMessage, 'Sample documents are not accepted here.');

      final token = classifyUploadError(await _thrown(
          _Adapter(status: 400, body: jsonEncode({'error': 'bad_request'}))));
      expect(token.kind, UploadErrorKind.other);
      expect(token.serverMessage, isNull);
      expect(token.messageKey, 'uploadError.other.body');

      expect(classifyUploadError(Exception('boom')).kind, UploadErrorKind.other);
      expect(classifyUploadError(Exception('boom')).serverMessage, isNull);
    });

    test('only a refused file suggests choosing another', () {
      expect(
          UploadErrorKind.values.where(uploadErrorSuggestsAnotherFile),
          [UploadErrorKind.tooLarge, UploadErrorKind.fileType]);
    });
  });

  group('the sheet', () {
    Future<List<String>> open(WidgetTester tester, Object error,
        {bool canChoose = true}) async {
      _phone(tester);
      final calls = <String>[];
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: const [UiColorScheme.light]),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showUploadErrorSheet(context, error,
                  onRetry: () => calls.add('retry'),
                  onChooseAnother:
                      canChoose ? () => calls.add('another') : null),
              child: const Text('upload'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('upload'));
      await tester.pumpAndSettle();
      return calls;
    }

    testWidgets('no connection: its title and line, Try again and Close',
        (tester) async {
      final calls = await open(tester, _offline);
      expect(find.text(_offlineTitle), findsOneWidget);
      expect(find.text(_offlineBody), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
      expect(find.text('Choose another file'), findsNothing);
      await tester.tap(find.byKey(kUploadErrorRetryKey));
      await tester.pumpAndSettle();
      expect(calls, ['retry']);
      expect(find.byType(UploadErrorSheet), findsNothing);
    });

    testWidgets('Close runs nothing', (tester) async {
      final calls = await open(tester, _offline);
      await tester.tap(find.byKey(kUploadErrorSecondaryKey));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(find.byType(UploadErrorSheet), findsNothing);
    });

    testWidgets('a file too large offers another file', (tester) async {
      final calls = await open(
          tester, const VerificationApiException(statusCode: 413, error: 'x'));
      expect(find.text('File too large'), findsOneWidget);
      await tester.tap(find.text('Choose another file'));
      await tester.pumpAndSettle();
      expect(calls, ['another']);
    });

    testWidgets('without a way to pick, a refused file still offers Close',
        (tester) async {
      await open(tester, const VerificationApiException(statusCode: 413, error: 'x'),
          canChoose: false);
      expect(find.text('Choose another file'), findsNothing);
      expect(find.text('Close'), findsOneWidget);
    });

    testWidgets('the server\'s own sentence is the line', (tester) async {
      await open(
          tester,
          const VerificationApiException(
              statusCode: 422,
              error: 'refused',
              message: 'This document was refused.'));
      expect(find.text('Upload failed'), findsOneWidget);
      expect(find.text('This document was refused.'), findsOneWidget);
    });
  });

  // The selfie and its recording, and the address entrance photo (user,
  // 2026-12-12). The selfie's line says "selfie", not "document"; Try again
  // sends the same selfie and recording, with no retake.
  group('the selfie', () {
    const selfieLine =
        'Your selfie could not be sent. Check your connection and try again.';

    test("takes the selfie's own line, the kind's title still", () {
      final info = withMessageKeys(
          classifyUploadError(_offline), kSelfieUploadMessageKeys);
      expect(info.titleKey, 'uploadError.offline.title');
      expect(kEnglishTexts[info.messageKey], selfieLine);
      final server = withMessageKeys(
          classifyUploadError(
              const VerificationApiException(statusCode: 503, error: 'x')),
          kSelfieUploadMessageKeys);
      expect(server.messageKey, 'uploadError.server.body');
      final sentence = withMessageKeys(
          classifyUploadError(const VerificationApiException(
              statusCode: 422, error: 'x', message: 'This selfie was refused.')),
          kSelfieUploadMessageKeys);
      expect(sentence.serverMessage, 'This selfie was refused.');
    });

    testWidgets('a lost connection opens the sheet with the selfie line; Try again resends',
        (tester) async {
      _phone(tester);
      var retries = 0;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: const [UiColorScheme.light]),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showUploadErrorSheet(context, _offline,
                  onRetry: () => retries++,
                  messageKeys: kSelfieUploadMessageKeys),
              child: const Text('selfie'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('selfie'));
      await tester.pumpAndSettle();
      expect(find.text(_offlineTitle), findsOneWidget);
      expect(find.text(selfieLine), findsOneWidget);
      await tester.tap(find.byKey(kUploadErrorRetryKey));
      await tester.pumpAndSettle();
      expect(retries, 1);
    });

    test('is wired: the review keeps its alert, the sheet resends the same selfie', () {
      final src = File('lib/src/screens/liveness_screen.dart').readAsStringSync();
      expect(src, contains('onRetry: () => unawaited(_uploadSelfieAndVideo())'));
      expect(src, contains('messageKeys: kSelfieUploadMessageKeys'));
      expect(src, contains("const sendFailures = {'upload_failed', 'network_error'};"));
    });
  });

  group('the address entrance photo', () {
    test('a send that fails answers its error and keeps the inline line', () async {
      final photo = _AddressPhoto(_Api());
      final failed = await photo.uploadPhoto(_png, 'image/png', '/synthetic/entrance.png',
          capture: UploadCapture.camera);
      expect(failed, same(_offline));
      expect(photo.error, 'address.photo.error.upload');
      expect(photo.uploading, isFalse);
      expect(classifyUploadError(failed!).kind, UploadErrorKind.offline);
    });

    test('is wired: Try again sends the same photo, Choose another picks again', () {
      final src = File('lib/src/screens/address/address_entrance_step.dart').readAsStringSync();
      expect(src, contains('onRetry: () => unawaited(_send(photo))'));
      expect(src, contains('onChooseAnother: () => unawaited(_pick())'));
    });
  });

  group('every upload path opens it on a lost connection', () {
    const permissions =
        MethodChannel('flutter.baseflow.com/permissions/methods');
    const native = MethodChannel('kyc_sdk_flutter/document_camera');

    setUp(() {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(permissions, (call) async {
        if (call.method == 'checkPermissionStatus') return 1;
        return null;
      });
      messenger.setMockMethodCallHandler(native, (call) async {
        switch (call.method) {
          case 'start':
            return {
              'textureId': 7,
              'rotation': 90,
              'previewWidth': 1920,
              'previewHeight': 1080,
            };
          case 'hasTorch':
            return false;
          case 'captureStill':
            return _png;
        }
        return null;
      });
    });

    tearDown(() {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(permissions, null);
      messenger.setMockMethodCallHandler(native, null);
    });

    testWidgets('a supporting document photo', variant: _android,
        (tester) async {
      final api = _Api();
      await _pumpStep(
          tester,
          api,
          VerificationConfig(
            apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            country: 'NG',
            supportingDocuments: SupportingDocumentsConfig.fromJson({
              'enabled': true,
              'types': [
                {'key': 'employment_letter', 'label': 'Employment letter'},
              ],
            }),
          ),
          const SupportingDocumentsScreen());
      await _cameraPathOpensTheSheet(tester, api);
    });

    testWidgets('a proof of address photo', variant: _android, (tester) async {
      final api = _Api();
      await _pumpStep(
          tester,
          api,
          VerificationConfig(
            apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            country: 'NG',
            proofOfAddress: ProofOfAddressConfig.fromJson({
              'enabled': true,
              'countries': ['NG'],
              'documentTypes': ['utility_bill', 'bank_statement'],
            }),
          ),
          const SizedBox(width: 390, child: ProofOfAddressScreen()));
      await tester.tap(find.text('Utility bill'));
      await tester.pump();
      await _cameraPathOpensTheSheet(tester, api);
    });

    testWidgets('a company document photo', variant: _android,
        (tester) async {
      final api = _Api();
      await _pumpStep(
          tester,
          api,
          VerificationConfig(
            apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            country: 'NG',
            workflowId: 'wf_test',
            subjectType: 'business',
            business: WorkflowBusinessConfig.fromJson({
              'country': 'NG',
              'documents': {
                'enabled': true,
                'types': [
                  {'key': 'incorporation_certificate', 'required': true},
                ],
              },
            }),
          ),
          const SizedBox(width: 390, child: BusinessDocumentsScreen()));
      await _cameraPathOpensTheSheet(tester, api);
    });

    testWidgets('a company document file: Close keeps the step, Try again '
        'sends the same file', (tester) async {
      FilePicker.platform = _Files();
      final api = _Api();
      await _pumpStep(
          tester,
          api,
          VerificationConfig(
            apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            country: 'NG',
            workflowId: 'wf_test',
            subjectType: 'business',
            business: WorkflowBusinessConfig.fromJson({
              'country': 'NG',
              'documents': {
                'enabled': true,
                'types': [
                  {'key': 'incorporation_certificate', 'required': true},
                ],
              },
            }),
          ),
          const SizedBox(width: 390, child: BusinessDocumentsScreen()));
      await tester.ensureVisible(find.text('Upload a file'));
      await tester.tap(find.text('Upload a file'));
      await _frames(tester);
      await tester.tap(find.text('Choose a file'));
      await _frames(tester);

      expect(api.uploads, hasLength(1));
      expect(api.uploads.single, _Files.pdf);
      expect(_sheetShowing(), isTrue);
      expect(find.text(_offlineTitle), findsOneWidget);
      expect(find.text(_offlineBody), findsOneWidget);

      // Close: the step as it was, its inline error kept, nothing sent again.
      await tester.tap(find.byKey(kUploadErrorSecondaryKey));
      await _frames(tester);
      expect(_sheetShowing(), isFalse);
      expect(find.text('Cannot connect'), findsOneWidget);
      expect(api.uploads, hasLength(1));

      // Upload again, fail again; the sheet's Try again sends the same file
      // without picking it again.
      await tester.ensureVisible(find.text('Upload a file'));
      await tester.tap(find.text('Upload a file'));
      await _frames(tester);
      await tester.tap(find.text('Choose a file'));
      await _frames(tester);
      expect(api.uploads, hasLength(2));
      api.error = null;
      await tester.tap(find.byKey(kUploadErrorRetryKey));
      await _frames(tester);
      expect(_sheetShowing(), isFalse);
      expect(api.uploads, hasLength(3));
      expect(api.uploads[2], _Files.pdf);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a signature: Try again saves the same drawing',
        (tester) async {
      final api = _Api();
      await _pumpStep(
          tester,
          api,
          VerificationConfig(
            apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            country: 'NG',
            supportingDocuments: SupportingDocumentsConfig.fromJson({
              'enabled': true,
              'types': [
                {
                  'key': 'consent_form',
                  'label': 'Consent form',
                  'capture': 'draw',
                },
              ],
            }),
          ),
          const SupportingDocumentsScreen());

      final pad = tester.getRect(find.byType(SignaturePad));
      final pen = await tester.startGesture(pad.centerLeft + const Offset(20, 0));
      for (var i = 0; i < 20; i++) {
        await pen.moveBy(Offset(pad.width / 25, i.isEven ? 12 : -12));
        await tester.pump();
      }
      await pen.up();
      await tester.pump();
      await tester.ensureVisible(find.text('Use this signature'));
      await tester.tap(find.text('Use this signature'));
      await _frames(tester);

      expect(api.signatures, hasLength(1));
      expect(_sheetShowing(), isTrue);
      expect(find.text(_offlineTitle), findsOneWidget);
      expect(find.text(_offlineBody), findsOneWidget);

      api.error = null;
      await tester.tap(find.byKey(kUploadErrorRetryKey));
      await _frames(tester);
      expect(_sheetShowing(), isFalse);
      expect(api.signatures, hasLength(2));
      expect(jsonEncode(api.signatures[1].toJson()),
          jsonEncode(api.signatures[0].toJson()));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a signature: Close keeps the pad and its drawing',
        (tester) async {
      final api = _Api();
      await _pumpStep(
          tester,
          api,
          VerificationConfig(
            apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            country: 'NG',
            supportingDocuments: SupportingDocumentsConfig.fromJson({
              'enabled': true,
              'types': [
                {'key': 'consent_form', 'label': 'Consent form', 'capture': 'draw'},
              ],
            }),
          ),
          const SupportingDocumentsScreen());
      final pad = tester.getRect(find.byType(SignaturePad));
      final pen = await tester.startGesture(pad.centerLeft + const Offset(20, 0));
      for (var i = 0; i < 20; i++) {
        await pen.moveBy(Offset(pad.width / 25, i.isEven ? 12 : -12));
        await tester.pump();
      }
      await pen.up();
      await tester.pump();
      await tester.ensureVisible(find.text('Use this signature'));
      await tester.tap(find.text('Use this signature'));
      await _frames(tester);
      await tester.tap(find.byKey(kUploadErrorSecondaryKey));
      await _frames(tester);
      expect(_sheetShowing(), isFalse);
      // The drawing is still there: its button can save it again.
      final save = tester.widget<UiButton>(
          find.widgetWithText(UiButton, 'Use this signature'));
      expect(save.onPressed, isNotNull);
      expect(api.signatures, hasLength(1));
      await tester.pumpWidget(const SizedBox());
    });
  });
}

/// The entrance photo's upload, alone (address_photo_actions.dart).
class _AddressPhoto extends ChangeNotifier with AddressPhotoActions {
  _AddressPhoto(this.api);

  @override
  final VerificationApiService api;

  @override
  VerificationNotifier get notifier => throw StateError('not on a failure');

  @override
  bool get alive => true;

  String? error;

  @override
  void setError(String? message) => error = message;

  @override
  TextFn get flowText => (key, {vars, legacy, fallback}) => key;
}
