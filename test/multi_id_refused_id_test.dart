import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/bank_account.dart';
import 'package:toden_flutter/src/config/document_capture_preview.dart';
import 'package:toden_flutter/src/config/multi_id.dart';
import 'package:toden_flutter/src/config/submit_recovery.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show ServerConfigStatus, ServerSdkConfig, VerificationState, VerificationStep;
import 'package:toden_flutter/src/screens/submitted_screen.dart';
import 'package:toden_flutter/src/services/api_service.dart';

// Two fixes on a multi-ID run, mirroring the web and React Native SDKs:
// 1. Picking a DIFFERENT ID drops the earlier ID's number (its photos,
//    recordings and chip read already were, multi_id_media_back_test.dart),
//    so a document ID never submits a number-only ID's number.
// 2. A refusal naming one ID's photo (`multiId<n>Front`, `idCheckIndex`) makes
//    Go back reopen THAT ID on its camera, not only the last one.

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

const _ids = ['bvn', 'drivers-license', 'pvc'];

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

/// Captures both sides of [key] on its own screen and continues, as the
/// screens do.
void _capture(ProviderContainer c, String key) {
  final notifier = c.read(kYCNotifierProvider.notifier);
  notifier.setIdType(_id(key));
  notifier.goToStep(VerificationStep.documentCapture);
  notifier.clearDocumentMedia();
  notifier.setDocumentMediaId('${key}_front', side: 'front');
  notifier.setMediaId('documentFrontVideo', '${key}_front_video');
  notifier.setDocumentMediaId('${key}_back', side: 'back');
  notifier.setMediaId('documentBackVideo', '${key}_back_video');
  notifier.keepDocumentPreview(DocumentCapturePreview(idType: key, front: _png, back: _png));
  notifier.nextStep();
}

/// Walks both IDs, submits on the submitted screen, is refused, and taps Go
/// back. Returns the container, left where Go back put it.
Future<ProviderContainer> _refusedThenGoBack(
  WidgetTester tester,
  VerificationApiException refusal,
) async {
  final c = _container(refusal);
  _capture(c, 'drivers-license');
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
  for (var i = 0; i < 50 && find.text('Go back').evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.tap(find.text('Go back'));
  await tester.pump();
  await tester.pumpWidget(const SizedBox());
  // Let the progress save the state change scheduled run out.
  await tester.pump(const Duration(seconds: 5));
  return c;
}

/// Lets the progress save a state change scheduled run out.
Future<void> _settle(WidgetTester tester) => tester.pump(const Duration(seconds: 5));

VerificationApiException _refused(Map<String, dynamic> body) => VerificationApiException(
      statusCode: 400,
      error: 'invalid_media',
      message: 'The photo of ID 1 is no longer available. Take it again and resubmit.',
      details: errorDetailsFrom(400, body),
    );

void main() {
  group("picking a different ID drops the earlier ID's number", () {
    test('a document ID picked after a number-only one does not carry its number', () {
      final c = _container(_refused(const {}));
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setIdType(_id('bvn'));
      notifier.setIdNumber('22222222222');
      notifier.setIdType(_id('pvc'));
      expect(c.read(kYCNotifierProvider).idNumber, isNull);
      notifier.setDocumentMediaId('pvc_front', side: 'front');
      notifier.commitMultiIdSlot(VerificationStep.idType);
      expect(c.read(kYCNotifierProvider).multiIdSlots.single.toWire(), {
        'idType': 'pvc',
        'documentFront': 'pvc_front',
      });
    });

    test('the same ID picked again keeps its number', () {
      final c = _container(_refused(const {}));
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setIdType(_id('bvn'));
      notifier.setIdNumber('22222222222');
      notifier.setIdType(_id('bvn'));
      expect(c.read(kYCNotifierProvider).idNumber, '22222222222');
    });
  });

  group("Go back after a refusal that names one ID's photo", () {
    test('reads the named ID off the refusal, and off a slot key alone', () {
      final details = errorDetailsFrom(400, const {
        'error': 'invalid_media',
        'mediaKey': 'multiId0Front',
        'idCheckIndex': 0,
        'side': 'front',
      });
      expect(details, {'mediaKey': 'multiId0Front', 'idCheckIndex': 0, 'side': 'front'});
      expect(refusedIdCheckOf(details), const RefusedIdCheck(index: 0, side: 'front'));
      expect(refusedIdCheckOf(const {'mediaKey': 'multiId1BackVideo'}),
          const RefusedIdCheck(index: 1, side: 'back'));
      expect(refusedIdCheckOf(const {'mediaKey': 'documentFront'}), isNull);
      expect(refusedIdCheckOf(null), isNull);
      expect(
        recoveryStepFor('invalid_media', const [
          VerificationStep.documentCapture,
          VerificationStep.bankAccount,
          VerificationStep.submitted,
        ], mediaKey: 'multiId0Front'),
        VerificationStep.documentCapture,
      );
    });

    testWidgets('refusal naming ID 1 of 2 reopens ID 1 on its camera with that side cleared',
        (tester) async {
      final c = await _refusedThenGoBack(
        tester,
        _refused(const {'mediaKey': 'multiId0Front', 'idCheckIndex': 0, 'side': 'front'}),
      );
      VerificationState s = c.read(kYCNotifierProvider);
      expect(s.currentStep, VerificationStep.documentCapture);
      expect(s.selectedIdType?.key, 'drivers-license');
      expect(documentPreviewToRestore(s), isNull,
          reason: 'the review would send the refused photo again');
      expect(s.docReviewPhase, 'camera');
      expect(s.mediaIds.documentFront, isNull);
      expect(s.mediaIds.documentFrontVideo, isNull);
      expect(s.mediaIds.documentBack, 'drivers-license_back');
      // ID 2 is held, still committed, behind the reopened one.
      expect(s.multiIdSlots, isEmpty);
      expect(s.multiIdHeldSlots.map((slot) => slot.idType), ['pvc']);

      // Retake the front and Continue: back to the step after the IDs.
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setDocumentMediaId('drivers-license_front_2', side: 'front');
      notifier.nextStep();
      s = c.read(kYCNotifierProvider);
      expect(s.currentStep, VerificationStep.bankAccount);
      expect(s.multiIdHeldSlots, isEmpty);
      expect(s.multiIdSlotIndex, 2);
      expect(s.multiIdSlots.map((slot) => slot.toWire()).toList(), [
        {
          'idType': 'drivers-license',
          'documentFront': 'drivers-license_front_2',
          'documentBack': 'drivers-license_back',
          'documentBackVideo': 'drivers-license_back_video',
        },
        {
          'idType': 'pvc',
          'documentFront': 'pvc_front',
          'documentBack': 'pvc_back',
          'documentFrontVideo': 'pvc_front_video',
          'documentBackVideo': 'pvc_back_video',
        },
      ]);
      await _settle(tester);
    });

    testWidgets('a different ID picked for the reopened one walks the IDs after it again',
        (tester) async {
      final c = await _refusedThenGoBack(
        tester,
        _refused(const {'mediaKey': 'multiId0Back', 'idCheckIndex': 0, 'side': 'back'}),
      );
      c.read(kYCNotifierProvider.notifier).setIdType(_id('bvn'));
      final s = c.read(kYCNotifierProvider);
      expect(s.multiIdHeldSlots, isEmpty);
      expect(s.mediaIds.documentFront, isNull);
      await _settle(tester);
    });

    testWidgets('refusal naming no ID reopens the last ID, as before', (tester) async {
      final c = await _refusedThenGoBack(tester, _refused(const {'mediaKey': 'documentFront'}));
      final s = c.read(kYCNotifierProvider);
      expect(s.selectedIdType?.key, 'pvc');
      expect(s.multiIdSlots.map((slot) => slot.idType), ['drivers-license']);
      expect(s.multiIdHeldSlots, isEmpty);
      expect(s.mediaIds.documentFront, isNull);
      expect(s.mediaIds.documentBack, 'pvc_back');
    });
  });
}
