// ignore_for_file: invalid_use_of_protected_member
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/bank_account.dart';
import 'package:toden_flutter/src/config/multi_id.dart';
import 'package:toden_flutter/src/config/workflow_merge.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show ServerConfigStatus, ServerSdkConfig, VerificationStep;
import 'package:toden_flutter/src/services/api_service.dart';

// ─── Multi-ID switched off per country ───────────────────────────────────────
//
// A country entry's `multiId: false` runs an ordinary single-ID verification
// there; absent or true follows the workflow's multiId block. Switching between
// such countries before any ID is committed must flip the run cleanly, and a
// part-walked multi-ID run must not follow the applicant into a single-ID
// country. Mirrors the web SDK's lib/multi-id-country-off.test.ts and the
// React Native SDK's __tests__/multiIdCountryOff.test.ts.

class _Api extends VerificationApiService {
  _Api() : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

  VerifyRequest? submitted;

  @override
  Future<VerifyResponse> verify(VerifyRequest request) async {
    submitted = request;
    return const VerifyResponse(verificationId: 'ver_1', status: 'pending');
  }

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

const _rows = {
  'NG': ['bvn', 'pvc'],
  'GH': ['ghana-card', 'passport'],
  'KE': ['national-id', 'passport'],
};

final _countries = [
  WorkflowCountryOption.fromJson(const {'country': 'NG'}),
  WorkflowCountryOption.fromJson(const {'country': 'GH', 'multiId': false}),
  WorkflowCountryOption.fromJson(const {'country': 'KE', 'multiId': true}),
];

(ProviderContainer, _Api) _container() {
  final api = _Api();
  final c = ProviderContainer(overrides: [
    verificationConfigProvider.overrideWithValue(VerificationConfig(
      apiKey: 'pk_test_stub',
      country: 'NG',
      countries: _countries,
      consentStep: false,
      enableSelfie: false,
      silentCapture: false,
      multiId: const MultiIdConfig(count: 2, minPassed: 2),
      bankAccount: const WorkflowBankAccountConfig(enabled: true),
    )),
    verificationApiServiceProvider.overrideWithValue(api),
    preloadedServerConfigProvider.overrideWithValue(ServerSdkConfig(
      status: ServerConfigStatus.ready,
      idTypes: [
        for (final entry in _rows.entries)
          for (final id in entry.value)
            SdkConfigIdType(
              country: entry.key,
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
  return (c, api);
}

IdTypeConfig _id(String country, String key) =>
    kCuratedIdTypes[country]!.firstWhere((t) => t.key == key);

void main() {
  group("a country's multiId switch", () {
    test('is parsed off the country entry', () {
      expect(_countries[0].multiId, isNull);
      expect(_countries[1].multiId, isFalse);
      expect(_countries[2].multiId, isTrue);
      expect(
        WorkflowCountryOption.fromJson(const {'country': 'GH', 'multiId': 'no'}).multiId,
        isNull,
      );
    });

    test('survives the workflow merge', () {
      final merged = mergeWorkflowIntoConfig(
        const VerificationConfig(apiKey: 'pk_test_x'),
        WorkflowFlowConfig.fromJson(const {
          'country': 'NG',
          'multiId': {'count': 2, 'minPassed': 2},
          'countries': [
            {'country': 'NG'},
            {'country': 'GH', 'multiId': false},
          ],
        }),
      );
      expect(merged.countries!.map((c) => c.multiId), [null, false]);
      expect(multiIdSwitchedOff(merged.countries, 'GH'), isTrue);
      expect(multiIdSwitchedOff(merged.countries, 'gh'), isTrue);
      expect(multiIdSwitchedOff(merged.countries, 'NG'), isFalse);
      expect(multiIdSwitchedOff(null, 'NG'), isFalse);
    });

    test('turns the plan off in a country that switched it off', () {
      final (c, _) = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setCountry('GH');
      expect(notifier.multiIdPlan(), isNull);
    });

    test('keeps the plan in a country that is on or says nothing', () {
      final (c, _) = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setCountry('NG');
      expect(notifier.multiIdPlan()?.count, 2);
      notifier.setCountry('KE');
      expect(notifier.multiIdPlan()?.safeOptions, ['national-id', 'passport']);
    });
  });

  group('switching country between a multi-ID and a single-ID country', () {
    test('flips the plan off and on with nothing committed', () {
      final (c, _) = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setCountry('NG');
      notifier.setIdType(_id('NG', 'bvn'));
      expect(notifier.multiIdPlan(), isNotNull);
      notifier.setCountry('GH');
      expect(notifier.multiIdPlan(), isNull);
      expect(c.read(kYCNotifierProvider).selectedIdType, isNull);
      notifier.setCountry('NG');
      final plan = notifier.multiIdPlan();
      expect(plan?.index, 0);
      expect(plan?.picked, isEmpty);
    });

    test('walks one ID and sends no idChecks in the single-ID country', () async {
      final (c, api) = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setCountry('GH');
      notifier.setIdType(_id('GH', 'ghana-card'));
      notifier.goToStep(VerificationStep.documentCapture);
      notifier.setDocumentMediaId('med_front', side: 'front');
      notifier.setDocumentMediaId('med_back', side: 'back');
      notifier.nextStep();
      final s = c.read(kYCNotifierProvider);
      expect(s.multiIdSlots, isEmpty);
      expect(s.currentStep, isNot(VerificationStep.idType));
      await notifier.submitAsync();
      expect(api.submitted!.idType, 'ghana-card');
      expect(api.submitted!.idChecks, isNull);
    });

    test('clears a part-walked run on the way to a single-ID country', () {
      final (c, _) = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setCountry('NG');
      notifier.setIdType(_id('NG', 'bvn'));
      notifier.goToStep(VerificationStep.idInput);
      notifier.setIdNumber('22222222222');
      notifier.nextStep();
      expect(c.read(kYCNotifierProvider).multiIdSlots.map((s) => s.idType), ['bvn']);
      // The second check has one possible ID left, so its list is passed and
      // the run is on that ID's capture (2026-12-02).
      expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.documentCapture);

      notifier.setCountry('GH');
      final s = c.read(kYCNotifierProvider);
      expect(s.multiIdSlots, isEmpty);
      expect(s.multiIdHeldSlots, isEmpty);
      expect(s.multiIdSlotIndex, 0);
      expect(s.idNumber, isNull);
      expect(notifier.multiIdPlan(), isNull);
    });

    test('never sends idChecks from a single-ID country, whatever slots were left', () async {
      final (c, api) = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setCountry('GH');
      notifier.setIdType(_id('GH', 'ghana-card'));
      notifier.state = notifier.state.copyWith(multiIdSlots: const [
        MultiIdSlot(idType: 'bvn', idNumber: '22222222222'),
        MultiIdSlot(idType: 'pvc', documentFront: 'med_pvc'),
      ]);
      await notifier.submitAsync();
      expect(api.submitted!.idChecks, isNull);
    });
  });
}
