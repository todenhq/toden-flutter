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
    show ServerConfigStatus, ServerSdkConfig, VerificationStep;
import 'package:toden_flutter/src/screens/document_capture_screen.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/document_review.dart';
import 'package:toden_flutter/src/widgets/ready_primer.dart';

// ─── Back onto the capture on a multi-ID flow ────────────────────────────────
//
// Every ID is committed on the way out of its capture, which clears the
// working capture. With no selfie, the step after the last ID (the bank
// account here) has the capture right behind it in the order, and Back used to
// land on a capture screen with no ID picked, which the screen cannot draw.
// It must reopen the last ID with what it captured. Mirrors the web SDK's
// lib/capture-back.test.ts and the React Native SDK's
// __tests__/multiIdCaptureBack.test.ts.

class _Api extends VerificationApiService {
  _Api() : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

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

ServerSdkConfig _server({bool liveness = false}) => ServerSdkConfig(
      status: ServerConfigStatus.ready,
      idTypes: [
        for (final id in _ids)
          SdkConfigIdType(
            country: 'NG',
            idType: id,
            features: SdkIdTypeFeatures(
              documentVerification: true,
              livenessCheck: liveness,
              govDbCheck: true,
            ),
          ),
      ],
    );

ProviderContainer _container({
  int count = 3,
  bool selfie = false,
  WorkflowBankAccountConfig? bank = const WorkflowBankAccountConfig(enabled: true),
  ProofOfAddressConfig? proofOfAddress,
  QuestionnaireConfig? questionnaire,
  SupportingDocumentsConfig? supportingDocuments,
}) {
  final c = ProviderContainer(overrides: [
    verificationConfigProvider.overrideWithValue(VerificationConfig(
      apiKey: 'pk_test_stub',
      country: 'NG',
      consentStep: false,
      enableSelfie: selfie,
      multiId: MultiIdConfig(count: count, minPassed: 2),
      bankAccount: bank,
      proofOfAddress: proofOfAddress,
      questionnaire: questionnaire,
      supportingDocuments: supportingDocuments,
    )),
    verificationApiServiceProvider.overrideWithValue(_Api()),
    preloadedServerConfigProvider.overrideWithValue(_server(liveness: selfie)),
  ]);
  addTearDown(c.dispose);
  return c;
}

IdTypeConfig _id(String key) => kCuratedIdTypes['NG']!.firstWhere((t) => t.key == key);

/// A 1x1 PNG: real image bytes, so a review that draws them decodes cleanly.
final Uint8List _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// Each ID's review photo: its own object, so a test can tell whose came back.
final Map<String, Uint8List> _photos = {
  for (final id in _ids) id: Uint8List.fromList(_png),
};

/// Captures one ID on its own screen and moves on, as the screens do: the
/// capture screen hands its review over as it leaves.
void _capture(ProviderContainer c, String key) {
  final notifier = c.read(kYCNotifierProvider.notifier);
  final id = _id(key);
  notifier.setIdType(id);
  if (id.requiresDocumentCapture) {
    notifier.goToStep(VerificationStep.documentCapture);
    notifier.setMediaId('documentFront', 'med_$key');
    notifier.keepDocumentPreview(DocumentCapturePreview(idType: key, front: _photos[key]!));
  } else {
    notifier.goToStep(VerificationStep.idInput);
    notifier.setIdNumber('22222222222');
  }
  notifier.nextStep();
}

void _walk(ProviderContainer c, [List<String> ids = _ids]) {
  for (final id in ids) {
    _capture(c, id);
  }
}

void main() {
  group('Back from the bank account step on a multi-ID flow with no selfie', () {
    test('reaches the bank step with every ID committed and nothing left on the capture', () {
      final c = _container();
      _walk(c);
      final s = c.read(kYCNotifierProvider);
      expect(s.currentStep, VerificationStep.bankAccount);
      expect(s.multiIdSlots.map((slot) => slot.idType), _ids);
      expect(s.selectedIdType, isNull);
      expect(s.mediaIds.documentFront, isNull);
    });

    test("lands on the last ID's capture with what it captured", () {
      final c = _container();
      _walk(c);
      c.read(kYCNotifierProvider.notifier).previousStep();
      final s = c.read(kYCNotifierProvider);
      expect(s.currentStep, VerificationStep.documentCapture);
      expect(s.selectedIdType?.key, 'pvc');
      expect(s.mediaIds.documentFront, 'med_pvc');
      // The earlier IDs stay committed; only the last one is reopened.
      expect(s.multiIdSlots.map((slot) => slot.idType), ['bvn', 'nin-slip']);
      expect(s.immersiveCapture, isFalse);
    });

    test('lands on the number screen with the number when the last ID is number-only', () {
      final c = _container(count: 2);
      _walk(c, ['pvc', 'bvn']);
      expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.bankAccount);
      c.read(kYCNotifierProvider.notifier).previousStep();
      final s = c.read(kYCNotifierProvider);
      expect(s.currentStep, VerificationStep.idInput);
      expect(s.selectedIdType?.key, 'bvn');
      expect(s.idNumber, '22222222222');
    });

    test('walks on to the bank step again once the reopened ID is confirmed', () {
      final c = _container();
      _walk(c);
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.previousStep();
      notifier.nextStep();
      final s = c.read(kYCNotifierProvider);
      expect(s.currentStep, VerificationStep.bankAccount);
      expect(s.multiIdSlots.map((slot) => slot.idType), _ids);
    });
  });

  group('Back onto the capture from every step after it on a multi-ID flow', () {
    final questionnaire = QuestionnaireConfig.fromJson({
      'enabled': true,
      'fields': [
        {'key': 'q', 'label': 'Q', 'type': 'text'},
      ],
    });
    final cases = <String, (ProviderContainer Function(), VerificationStep)>{
      'Proof of Address': (
        () => _container(bank: null, proofOfAddress: const ProofOfAddressConfig(enabled: true)),
        VerificationStep.proofOfAddress,
      ),
      'the questionnaire': (
        () => _container(bank: null, questionnaire: questionnaire),
        VerificationStep.questionnaire,
      ),
      'the selfie': (
        () => _container(bank: null, selfie: true, questionnaire: questionnaire),
        VerificationStep.liveness,
      ),
    };
    cases.forEach((name, entry) {
      test(name, () {
        final (make, after) = entry;
        final c = make();
        _walk(c);
        expect(c.read(kYCNotifierProvider).currentStep, after);
        c.read(kYCNotifierProvider.notifier).previousStep();
        final s = c.read(kYCNotifierProvider);
        expect(s.currentStep, VerificationStep.documentCapture);
        expect(s.selectedIdType?.key, 'pvc');
        expect(s.mediaIds.documentFront, 'med_pvc');
      });
    });
  });

  // The step after the last ID is worked out before that ID is committed, so
  // a supporting document asked for only because of the last ID's type must
  // still bring its step in.
  group('The step after the last ID on a multi-ID flow', () {
    SupportingDocumentsConfig slipFor(String idType) => SupportingDocumentsConfig(
          enabled: true,
          types: [
            SupportingDocumentRequest(key: 'slip', label: 'Slip', required: true, idTypes: ['NG/$idType']),
          ],
        );

    test('asks for a document scoped to the ID picked last', () {
      final c = _container(bank: null, supportingDocuments: slipFor('pvc'));
      _walk(c);
      expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.supportingDocuments);
    });

    test('asks for a document scoped to an earlier ID', () {
      final c = _container(bank: null, supportingDocuments: slipFor('nin-slip'));
      _walk(c);
      expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.supportingDocuments);
    });

    test('leaves the step out when the document is scoped to an ID nobody picked', () {
      final c = _container(
        bank: null,
        supportingDocuments: slipFor('passport'),
        proofOfAddress: const ProofOfAddressConfig(enabled: true),
      );
      _walk(c);
      expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.proofOfAddress);
    });

    test('comes back to it after Back reopens the last ID and it is confirmed again', () {
      final c = _container(bank: null, supportingDocuments: slipFor('pvc'));
      _walk(c);
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.previousStep();
      expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.documentCapture);
      expect(c.read(kYCNotifierProvider).selectedIdType?.key, 'pvc');
      notifier.nextStep();
      expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.supportingDocuments);
    });

    test('a single-ID flow asks for a document scoped to its ID', () {
      final c = ProviderContainer(overrides: [
        verificationConfigProvider.overrideWithValue(VerificationConfig(
          apiKey: 'pk_test_stub',
          country: 'NG',
          consentStep: false,
          enableSelfie: false,
          supportingDocuments: slipFor('pvc'),
        )),
        verificationApiServiceProvider.overrideWithValue(_Api()),
        preloadedServerConfigProvider.overrideWithValue(_server()),
      ]);
      addTearDown(c.dispose);
      _capture(c, 'pvc');
      expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.supportingDocuments);
    });
  });

  // Back into a committed ID reopens its capture on the REVIEW, with the
  // photos it took, exactly as the person left it: not on the camera.
  group('Back into a committed ID reopens its review with its photos', () {
    final questionnaire = QuestionnaireConfig.fromJson({
      'enabled': true,
      'fields': [
        {'key': 'q', 'label': 'Q', 'type': 'text'},
      ],
    });
    final cases = <String, (ProviderContainer Function(), VerificationStep)>{
      'the bank account step': (_container, VerificationStep.bankAccount),
      'the supporting documents step': (
        () => _container(
              bank: null,
              supportingDocuments: const SupportingDocumentsConfig(
                enabled: true,
                types: [SupportingDocumentRequest(key: 'slip', label: 'Slip', required: true)],
              ),
            ),
        VerificationStep.supportingDocuments,
      ),
      'the questionnaire': (
        () => _container(bank: null, questionnaire: questionnaire),
        VerificationStep.questionnaire,
      ),
    };
    cases.forEach((name, entry) {
      test('from $name', () {
        final (make, after) = entry;
        final c = make();
        _walk(c);
        expect(c.read(kYCNotifierProvider).currentStep, after);
        c.read(kYCNotifierProvider.notifier).previousStep();
        final s = c.read(kYCNotifierProvider);
        expect(s.currentStep, VerificationStep.documentCapture);
        final review = documentPreviewToRestore(s);
        expect(review, isNotNull, reason: 'the capture would open on the camera');
        expect(identical(review!.front, _photos['pvc']), isTrue);
        expect(s.docReviewPhase, 'review');
      });
    });

    test("from the next ID's picker", () {
      final c = _container();
      _capture(c, 'nin-slip');
      expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.idType);
      // The next ID starts with nothing of the last one's.
      expect(c.read(kYCNotifierProvider).documentPreview, isNull);
      c.read(kYCNotifierProvider.notifier).previousStep();
      final s = c.read(kYCNotifierProvider);
      expect(s.currentStep, VerificationStep.documentCapture);
      expect(s.selectedIdType?.key, 'nin-slip');
      final review = documentPreviewToRestore(s);
      expect(review, isNotNull, reason: 'the capture would open on the camera');
      expect(identical(review!.front, _photos['nin-slip']), isTrue);
    });

    test('keeps both sides and their recordings', () {
      final c = _container(count: 2);
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setIdType(_id('pvc'));
      notifier.goToStep(VerificationStep.documentCapture);
      notifier.setMediaId('documentFront', 'med_front');
      notifier.setMediaId('documentBack', 'med_back');
      final back = Uint8List.fromList(_png);
      notifier.keepDocumentPreview(DocumentCapturePreview(
        idType: 'pvc',
        front: _photos['pvc']!,
        back: back,
        frontRecording: '/tmp/front.mp4',
        backRecording: '/tmp/back.mp4',
      ));
      notifier.nextStep();
      notifier.previousStep();
      final review = documentPreviewToRestore(c.read(kYCNotifierProvider))!;
      expect(identical(review.back, back), isTrue);
      expect(review.frontRecording, '/tmp/front.mp4');
      expect(review.backRecording, '/tmp/back.mp4');
    });

    test('keeps the review once the reopened ID is confirmed again', () {
      final c = _container();
      _walk(c);
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.previousStep();
      notifier.nextStep();
      expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.bankAccount);
      notifier.previousStep();
      final review = documentPreviewToRestore(c.read(kYCNotifierProvider));
      expect(review, isNotNull);
      expect(identical(review!.front, _photos['pvc']), isTrue);
    });

    test('another ID picked in its place is captured afresh', () {
      final c = _container();
      _capture(c, 'nin-slip');
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.previousStep();
      // Back again to the picker, and a different ID for this check.
      notifier.goToStep(VerificationStep.idType);
      notifier.setIdType(_id('pvc'));
      final s = c.read(kYCNotifierProvider);
      expect(s.documentPreview, isNull);
      expect(documentPreviewToRestore(s), isNull);
    });

    testWidgets('the capture screen opens on the review with the photos, not the camera',
        (tester) async {
      final c = _container();
      _walk(c);
      c.read(kYCNotifierProvider.notifier).previousStep();
      await tester.pumpWidget(_screen(c));
      await tester.pump();
      expect(find.byType(DocumentReview), findsOneWidget);
      expect(find.byType(ReadyPrimer), findsNothing);
      final image = tester.widget<Image>(find.descendant(
        of: find.byKey(kDocumentReviewCardKey),
        matching: find.byType(Image),
      ));
      // The card decodes at its own size: the photo is inside the resize.
      final provider = image.image;
      final shown = provider is ResizeImage ? provider.imageProvider : provider;
      expect(identical((shown as MemoryImage).bytes, _photos['pvc']), isTrue);
      expect(c.read(kYCNotifierProvider).docReviewPhase, 'review');
    });

    testWidgets("Back from the next ID's picker opens the capture screen on the review",
        (tester) async {
      final c = _container();
      _capture(c, 'nin-slip');
      c.read(kYCNotifierProvider.notifier).previousStep();
      await tester.pumpWidget(_screen(c));
      await tester.pump();
      expect(find.byType(DocumentReview), findsOneWidget);
      expect(find.byType(ReadyPrimer), findsNothing);
    });
  });

  group('Back it must leave alone', () {
    test('a single-ID flow', () {
      final c = ProviderContainer(overrides: [
        verificationConfigProvider.overrideWithValue(const VerificationConfig(
          apiKey: 'pk_test_stub',
          country: 'NG',
          consentStep: false,
          enableSelfie: false,
          bankAccount: WorkflowBankAccountConfig(enabled: true),
        )),
        verificationApiServiceProvider.overrideWithValue(_Api()),
        preloadedServerConfigProvider.overrideWithValue(_server()),
      ]);
      addTearDown(c.dispose);
      _capture(c, 'pvc');
      expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.bankAccount);
      c.read(kYCNotifierProvider.notifier).previousStep();
      final s = c.read(kYCNotifierProvider);
      expect(s.currentStep, VerificationStep.documentCapture);
      expect(s.selectedIdType?.key, 'pvc');
      expect(s.multiIdSlots, isEmpty);
      // Nothing is kept on a single-ID run: the capture opens as it always has.
      expect(s.documentPreview, isNull);
      expect(documentPreviewToRestore(s), isNull);
    });

    testWidgets('a single-ID flow: the capture screen opens as before, not on a review',
        (tester) async {
      final c = ProviderContainer(overrides: [
        verificationConfigProvider.overrideWithValue(const VerificationConfig(
          apiKey: 'pk_test_stub',
          country: 'NG',
          consentStep: false,
          enableSelfie: false,
          bankAccount: WorkflowBankAccountConfig(enabled: true),
        )),
        verificationApiServiceProvider.overrideWithValue(_Api()),
        preloadedServerConfigProvider.overrideWithValue(_server()),
      ]);
      addTearDown(c.dispose);
      _capture(c, 'pvc');
      c.read(kYCNotifierProvider.notifier).previousStep();
      await tester.pumpWidget(_screen(c));
      await tester.pump();
      expect(find.byType(ReadyPrimer), findsOneWidget);
      expect(find.byType(DocumentReview), findsNothing);
      await _closeScreen(tester);
    });

    test("an ID still being walked: Back from its capture keeps the earlier IDs committed", () {
      final c = _container();
      _capture(c, 'bvn');
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setIdType(_id('pvc'));
      notifier.goToStep(VerificationStep.documentCapture);
      notifier.previousStep();
      final s = c.read(kYCNotifierProvider);
      expect(s.currentStep, VerificationStep.idType);
      expect(s.multiIdSlots.map((slot) => slot.idType), ['bvn']);
    });
  });
}

/// The capture screen on its own, over [c].
Widget _screen(ProviderContainer c) => UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: ThemeData(extensions: const [UiColorScheme.light]),
        home: const Scaffold(body: DocumentCaptureScreen()),
      ),
    );

/// Takes the screen down and lets its entrance animations' timers run out.
Future<void> _closeScreen(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}
