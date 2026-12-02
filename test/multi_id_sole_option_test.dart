
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/multi_id.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show ServerConfigStatus, ServerSdkConfig, VerificationStep;
import 'package:toden_flutter/src/services/api_service.dart';

// ─── A later multi-ID check with one possible ID ─────────────────────────────
//
// Its picker is skipped (IdTypeScreen picks the ID), so Back from its screen
// steps into the check before it, as the web SDK's backFromCheckAction does,
// instead of onto a picker with a list of one (2026-12-02, BVN second).
// Mirrors the React Native SDK's __tests__/multiIdSoleOption.test.ts.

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

ProviderContainer _container(List<String> secondSlot) {
  final c = ProviderContainer(overrides: [
    verificationConfigProvider.overrideWithValue(VerificationConfig(
      apiKey: 'pk_test_stub',
      country: 'NG',
      consentStep: false,
      enableSelfie: false,
      multiId: const MultiIdConfig(count: 2, minPassed: 2),
      countries: [
        WorkflowCountryOption(country: 'NG', multiIdSlots: [const ['pvc'], secondSlot]),
      ],
    )),
    verificationApiServiceProvider.overrideWithValue(_Api()),
    preloadedServerConfigProvider.overrideWithValue(_server()),
  ]);
  addTearDown(c.dispose);
  return c;
}

IdTypeConfig _id(String key) => kCuratedIdTypes['NG']!.firstWhere((t) => t.key == key);

/// The first check (a PVC photo) committed, then the second picked as the picker does.
ProviderContainer _onSecondCheck(List<String> secondSlot, String picked) {
  final c = _container(secondSlot);
  final notifier = c.read(kYCNotifierProvider.notifier);
  notifier.setIdType(_id('pvc'));
  notifier.goToStep(VerificationStep.documentCapture);
  notifier.setMediaId('documentFront', 'med_pvc');
  notifier.nextStep();
  expect(c.read(kYCNotifierProvider).multiIdSlots.map((s) => s.idType), ['pvc']);
  // A check with one possible ID is picked on the way in (no list); one with a
  // choice is picked as the list does.
  if (c.read(kYCNotifierProvider).currentStep == VerificationStep.idType) {
    notifier.setIdType(_id(picked));
    notifier.nextStep();
  }
  expect(c.read(kYCNotifierProvider).selectedIdType?.key, picked);
  return c;
}

void main() {
  test('Back from the sole-option second check steps into the first, past the empty picker', () {
    final c = _onSecondCheck(['bvn'], 'bvn');
    expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.idInput);
    c.read(kYCNotifierProvider.notifier).previousStep();
    final s = c.read(kYCNotifierProvider);
    expect(s.currentStep, VerificationStep.documentCapture);
    expect(s.selectedIdType?.key, 'pvc');
    expect(s.multiIdSlots, isEmpty);
  });

  test('Back still goes to the picker when the check offers a choice', () {
    final c = _onSecondCheck(['bvn', 'nin-slip'], 'bvn');
    c.read(kYCNotifierProvider.notifier).previousStep();
    expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.idType);
  });

  // ONE ID to offer on ANY flow is no choice: the list is never shown (user,
  // 2026-12-02). Arrived at by Back, it steps on back past itself.
  test('Back from an ID screen onto the list is flagged, and any other step change drops it', () {
    final c = ProviderContainer(overrides: [
      verificationConfigProvider.overrideWithValue(const VerificationConfig(
        apiKey: 'pk_test_stub',
        country: 'NG',
        consentStep: false,
        enableSelfie: false,
      )),
      verificationApiServiceProvider.overrideWithValue(_Api()),
      preloadedServerConfigProvider.overrideWithValue(_server()),
    ]);
    addTearDown(c.dispose);
    final notifier = c.read(kYCNotifierProvider.notifier);
    notifier.setIdType(_id('bvn'));
    notifier.goToStep(VerificationStep.idInput);
    expect(notifier.arrivedBackOnIdList, isFalse);
    notifier.previousStep();
    expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.idType);
    expect(notifier.arrivedBackOnIdList, isTrue);
    notifier.nextStep();
    expect(notifier.arrivedBackOnIdList, isFalse);
  });

  test('Continue onto an ID list of one lands on its screen in one state change, and Back passes it again', () {
    final c = ProviderContainer(overrides: [
      verificationConfigProvider.overrideWithValue(const VerificationConfig(
        apiKey: 'pk_test_stub',
        country: 'NG',
        enableSelfie: false,
        idTypes: ['bvn'],
      )),
      verificationApiServiceProvider.overrideWithValue(_Api()),
      preloadedServerConfigProvider.overrideWithValue(_server()),
    ]);
    addTearDown(c.dispose);
    final notifier = c.read(kYCNotifierProvider.notifier);
    notifier.goToStep(VerificationStep.consent);
    notifier.nextStep();
    final s = c.read(kYCNotifierProvider);
    expect(s.currentStep, VerificationStep.idInput);
    expect(s.selectedIdType?.key, 'bvn');
    notifier.previousStep();
    expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.consent);
  });

  // A later check keeps what it held when the applicant steps back out of it
  // (2026-12-02: the BVN was empty again after Back to consent and forward).
  test('the second check gets its BVN back when it is walked again', () {
    final c = _onSecondCheck(['bvn'], 'bvn');
    final notifier = c.read(kYCNotifierProvider.notifier);
    notifier.setIdNumber('22222222222');
    notifier.previousStep();
    expect(c.read(kYCNotifierProvider).selectedIdType?.key, 'pvc');
    notifier.nextStep();
    final s = c.read(kYCNotifierProvider);
    expect(s.currentStep, VerificationStep.idInput);
    expect(s.selectedIdType?.key, 'bvn');
    expect(s.idNumber, '22222222222');
  });
}
