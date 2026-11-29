import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/bank_account.dart';
import 'package:toden_flutter/src/config/document_capture_preview.dart';
import 'package:toden_flutter/src/config/multi_id.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show ServerConfigStatus, ServerSdkConfig, VerificationState, VerificationStep;
import 'package:toden_flutter/src/screens/submitted_screen.dart';
import 'package:toden_flutter/src/services/api_service.dart';

// ─── Go back after a refused document photo on a multi-ID flow ───────────────
//
// The server refused a document photo (`invalid_media`) and Go back reopens the
// last ID. Its review must NOT come back: Continue there moves on without
// uploading, so the refused photo would be sent again. The ID opens on its
// camera with the refused side cleared. Ordinary Back still reopens the review
// (multi_id_capture_back_test.dart). Mirrors the React Native SDK.

class _Api extends VerificationApiService {
  _Api(this.refusal) : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

  final VerificationApiException refusal;

  @override
  Future<VerifyResponse> verify(VerifyRequest request) async => throw refusal;

  @override
  Future<SessionStartResponse> startSession({
    String? externalUserId,
    String? workflowId,
    String? deviceRef,
    Map<String, dynamic>? device,
  }) async =>
      const SessionStartResponse(sessionId: 'hs_test', resumed: false);

  @override
  Future<void> saveProgress(String sessionId, Map<String, dynamic> progress) async {}
}

const _ids = ['bvn', 'nin-slip', 'pvc'];

ProviderContainer _container(VerificationApiException refusal) {
  final c = ProviderContainer(overrides: [
    verificationConfigProvider.overrideWithValue(const VerificationConfig(
      apiKey: 'pk_test_stub',
      country: 'NG',
      consentStep: false,
      enableSelfie: false,
      silentCapture: false,
      multiId: MultiIdConfig(count: 2, minPassed: 2),
      bankAccount: WorkflowBankAccountConfig(enabled: true),
    )),
    verificationApiServiceProvider.overrideWithValue(_Api(refusal)),
    preloadedServerConfigProvider.overrideWithValue(ServerSdkConfig(
      status: ServerConfigStatus.ready,
      idTypes: [
        for (final id in _ids)
          SdkConfigIdType(
            country: 'NG',
            idType: id,
            features: const SdkIdTypeFeatures(
              documentVerification: true,
              livenessCheck: false,
              govDbCheck: true,
            ),
          ),
      ],
    )),
  ]);
  addTearDown(c.dispose);
  return c;
}

IdTypeConfig _id(String key) => kCuratedIdTypes['NG']!.firstWhere((t) => t.key == key);

final Uint8List _png = Uint8List.fromList(const [0x89, 0x50, 0x4E, 0x47]);

/// Captures [key] on its own screen and continues, as the screens do.
void _capture(ProviderContainer c, String key) {
  final notifier = c.read(kYCNotifierProvider.notifier);
  final id = _id(key);
  final twoSided = id.scanSides == ScanSides.frontAndBack;
  notifier.setIdType(id);
  notifier.goToStep(VerificationStep.documentCapture);
  notifier.clearDocumentMedia();
  notifier.setDocumentMediaId('${key}_front', side: 'front');
  notifier.setMediaId('documentFrontVideo', '${key}_front_video');
  if (twoSided) {
    notifier.setDocumentMediaId('${key}_back', side: 'back');
    notifier.setMediaId('documentBackVideo', '${key}_back_video');
  }
  notifier.keepDocumentPreview(
    DocumentCapturePreview(idType: key, front: _png, back: twoSided ? _png : null),
  );
  notifier.nextStep();
}

/// Walks both IDs, submits on the submitted screen, is refused, and taps Go
/// back. Returns the state Go back left.
Future<VerificationState> _refusedThenGoBack(
  WidgetTester tester,
  VerificationApiException refusal,
) async {
  final c = _container(refusal);
  _capture(c, 'nin-slip');
  _capture(c, 'pvc');
  final notifier = c.read(kYCNotifierProvider.notifier);
  expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.bankAccount);
  notifier.goToStep(VerificationStep.submitted);

  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: const Scaffold(body: SubmittedScreen()),
    ),
  ));
  // The submission runs on real async work (the device report, the request):
  // let it land, then draw the refusal.
  for (var i = 0; i < 50 && find.text('Go back').evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.tap(find.text('Go back'));
  await tester.pump();
  final s = c.read(kYCNotifierProvider);
  await tester.pumpWidget(const SizedBox());
  // Let the progress save the state change scheduled run out.
  await tester.pump(const Duration(seconds: 5));
  return s;
}

const _refusedBack = VerificationApiException(
  statusCode: 400,
  error: 'invalid_media',
  message: 'One or more uploaded files are no longer available. Upload them again.',
  details: {'mediaKey': 'documentBack'},
);

void main() {
  testWidgets('reopens the last ID on its camera with the refused side cleared', (tester) async {
    final s = await _refusedThenGoBack(tester, _refusedBack);
    expect(s.currentStep, VerificationStep.documentCapture);
    expect(s.selectedIdType?.key, 'pvc', reason: 'the capture had no ID to show');
    expect(s.multiIdSlots.map((slot) => slot.idType), ['nin-slip']);
    expect(documentPreviewToRestore(s), isNull,
        reason: 'the review would send the refused photo again');
    expect(s.docReviewPhase, 'camera');
    expect(s.mediaIds.documentBack, isNull);
    expect(s.mediaIds.documentBackVideo, isNull);
    // The side nobody refused is left as it was.
    expect(s.mediaIds.documentFront, 'pvc_front');
  });

  testWidgets('a refused front is cleared the same way', (tester) async {
    final s = await _refusedThenGoBack(
      tester,
      const VerificationApiException(
        statusCode: 400,
        error: 'invalid_media',
        details: {'mediaKey': 'documentFront'},
      ),
    );
    expect(s.selectedIdType?.key, 'pvc');
    expect(documentPreviewToRestore(s), isNull);
    expect(s.mediaIds.documentFront, isNull);
    expect(s.mediaIds.documentFrontVideo, isNull);
    expect(s.mediaIds.documentBack, 'pvc_back');
  });

  testWidgets('a refusal about something else leaves the IDs committed', (tester) async {
    final s = await _refusedThenGoBack(
      tester,
      const VerificationApiException(statusCode: 400, error: 'invalid_bank_account'),
    );
    expect(s.currentStep, VerificationStep.bankAccount);
    expect(s.multiIdSlots.map((slot) => slot.idType), ['nin-slip', 'pvc']);
  });
}
