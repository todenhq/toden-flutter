import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/business_details_validity.dart';
import 'package:toden_flutter/src/config/business_register_gap.dart';
import 'package:toden_flutter/src/providers/step_order.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show BusinessCheckState, ServerConfigStatus, ServerSdkConfig;
import 'package:toden_flutter/src/services/api_service.dart';

// ─── A company the register cannot find ──────────────────────────────────────
//
// A KYB `found: false` answer carries the company details to type in instead,
// and the flow continues: the details screen shows and requires each of them,
// and the documents step stays the workflow's own. Without that block
// `found: false` still stops the flow. The same cases run in the web
// (lib/business-register-gap.test.ts) and RN
// (__tests__/businessRegisterGap.test.ts) SDKs.

const _required = [
  'registrationName',
  'address',
  'dateOfIncorporation',
  'companyType',
];

const _notFoundJson = {'checked': true, 'found': false, 'charged': false};
const _gapJson = {
  ..._notFoundJson,
  'registerGap': {'requiredFields': _required},
};

class _Api extends VerificationApiService {
  _Api(this.answer) : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

  final Map<String, dynamic> answer;
  int selects = 0;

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
  Future<BusinessSelectResponse> businessSelect({
    required String sessionId,
    required String country,
    required String registrationNumber,
    String? subdivisionCode,
    String? registrationName,
    String? product,
    String? sandboxOutcome,
  }) async {
    selects++;
    return BusinessSelectResponse.fromJson(answer);
  }
}

final _documentsOff = WorkflowBusinessConfig.fromJson({
  'country': 'SC',
  'keyPeople': {'enabled': true, 'collect': true},
});

final _documentsOn = WorkflowBusinessConfig.fromJson({
  'country': 'SC',
  'documents': {
    'enabled': true,
    'types': [
      {'key': 'memart'},
    ],
  },
});

void main() {
  group('registerGapRequiredFields', () {
    test('reads the fields the server asks for', () {
      expect(registerGapRequiredFields(_gapJson), _required);
      expect(
          registerGapRequiredFields({
            'registerGap': {
              'requiredFields': ['taxId', 'taxId', 'website'],
            },
          }),
          ['taxId', 'website']);
      expect(
          BusinessSelectResponse.fromJson(_gapJson).registerGapRequiredFields,
          _required);
    });

    test('is null without the block (an older server)', () {
      expect(registerGapRequiredFields(_notFoundJson), isNull);
      expect(registerGapRequiredFields({'registerGap': null}), isNull);
      expect(registerGapRequiredFields({'registerGap': []}), isNull);
      expect(
          BusinessSelectResponse.fromJson(_notFoundJson)
              .registerGapRequiredFields,
          isNull);
    });

    test(
        'falls back when the list is empty, missing or names nothing it can show',
        () {
      for (final gap in [
        <String, dynamic>{},
        {'requiredFields': []},
        {
          'requiredFields': ['shoeSize', 7],
        },
      ]) {
        expect(registerGapRequiredFields({'registerGap': gap}),
            registerGapFallbackFields);
      }
      expect(
          registerGapRequiredFields({
            'registerGap': {
              'requiredFields': ['shoeSize', 'phone'],
            },
          }),
          ['phone']);
    });
  });

  group('businessCheckContinues', () {
    test('blocks only on not_found', () {
      expect(businessCheckContinues('not_found'), isFalse);
      for (final status in [
        'register_gap',
        'found',
        'skipped',
        'limit_reached',
        'unavailable',
      ]) {
        expect(businessCheckContinues(status), isTrue);
      }
    });
  });

  group('the details screen after a register gap', () {
    // The workflow had the address optional, the date and the company type
    // off, and the registered name not required.
    final workflow = WorkflowBusinessConfig.fromJson({
      'country': 'SC',
      'companyInfo': {
        'address': 'optional',
        'dateOfIncorporation': 'off',
        'companyType': 'off',
        'email': 'off',
      },
    });
    final DetailsRequirements base =
        (modes: workflow.companyInfoModes, nameRequired: false);
    DetailsRequirements gap() => detailsRequirementsForCheck(base,
        status: 'register_gap', registerGapRequiredFields: _required);
    const filled = {
      'registrationNumber': '123456',
      'registrationName': 'Acme Holdings',
      'address': '1 Main Street',
      'dateOfIncorporation': '2020-01-01',
      'companyType': 'Private company',
    };
    bool valid(Map<String, String> values, DetailsRequirements req) =>
        businessDetailsValid(
          phase: 'details',
          values: values,
          modes: req.modes,
          product: 'company',
          numberValid: true,
          nameRequired: req.nameRequired,
          showContactEmail: false,
        );

    test(
        'shows and requires every field asked for, even ones the workflow had off',
        () {
      final req = gap();
      expect(req.nameRequired, isTrue);
      expect(req.modes[CompanyInfoField.address], CompanyInfoMode.required);
      expect(req.modes[CompanyInfoField.dateOfIncorporation],
          CompanyInfoMode.required);
      expect(req.modes[CompanyInfoField.companyType], CompanyInfoMode.required);
      // Everything else keeps the workflow's own mode.
      expect(req.modes[CompanyInfoField.email], CompanyInfoMode.off);
      expect(req.modes[CompanyInfoField.website], CompanyInfoMode.optional);
    });

    test('holds Continue until each one is filled', () {
      expect(valid(filled, gap()), isTrue);
      for (final field in _required) {
        expect(valid({...filled, field: '  '}, gap()), isFalse, reason: field);
      }
      // Without the gap, the workflow alone decides: the off fields are not
      // asked.
      expect(
          valid({
            ...filled,
            'dateOfIncorporation': '',
            'companyType': '',
            'registrationName': '',
          }, base),
          isTrue);
    });

    test('leaves the requirements alone for every other answer', () {
      for (final status in [
        'idle',
        'found',
        'not_found',
        'skipped',
        'unavailable',
        'limit_reached',
      ]) {
        expect(
            identical(
                detailsRequirementsForCheck(base,
                    status: status, registerGapRequiredFields: null),
                base),
            isTrue);
      }
      expect(
          identical(
              detailsRequirementsForCheck(base,
                  status: 'register_gap', registerGapRequiredFields: null),
              base),
          isTrue);
    });
  });

  group('the register check in the flow', () {
    Future<(ProviderContainer, _Api)> flowAnswering(Map<String, dynamic> answer,
        {WorkflowBusinessConfig? business}) async {
      final api = _Api(answer);
      final c = ProviderContainer(overrides: [
        verificationConfigProvider.overrideWithValue(VerificationConfig(
          apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          country: 'SC',
          workflowId: 'wf_test',
          subjectType: 'business',
          consentStep: false,
          business: business ?? _documentsOff,
        )),
        verificationApiServiceProvider.overrideWithValue(api),
        preloadedServerConfigProvider.overrideWithValue(
          const ServerSdkConfig(status: ServerConfigStatus.ready),
        ),
        kYCNotifierProvider.overrideWith(VerificationNotifier.new),
      ]);
      addTearDown(c.dispose);
      c.read(kYCNotifierProvider.notifier);
      // The notifier mints its attempt session at launch; the check needs it.
      for (var i = 0;
          i < 20 && c.read(kYCNotifierProvider).sessionId == null;
          i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(c.read(kYCNotifierProvider).sessionId, 'hs_test');
      c
          .read(kYCNotifierProvider.notifier)
          .setBusinessField('registrationNumber', '123456');
      return (c, api);
    }

    List<VerificationStep> order(ProviderContainer c) => buildStepOrder(
        c.read(verificationConfigProvider), c.read(kYCNotifierProvider));

    test('continues on a register gap and keeps the fields asked for',
        () async {
      final (c, _) = await flowAnswering(_gapJson);
      final result = await c.read(kYCNotifierProvider.notifier).checkBusiness();
      expect(result.canContinue, isTrue);
      expect(result.company, isNull);
      final check = c.read(kYCNotifierProvider).businessCheck;
      expect(check.status, 'register_gap');
      expect(check.registerGapRequiredFields, _required);
      // Nothing comes from a register that has no record.
      expect(check.company, isNull);
      expect(check.prefilled, isEmpty);
    });

    test('still stops on not_found without the block', () async {
      final (c, _) = await flowAnswering(_notFoundJson);
      final result = await c.read(kYCNotifierProvider.notifier).checkBusiness();
      expect(result.canContinue, isFalse);
      final check = c.read(kYCNotifierProvider).businessCheck;
      expect(check.status, 'not_found');
      expect(check.registerGapRequiredFields, isNull);
    });

    test('reuses a remembered answer with its meaning, without asking again',
        () async {
      final (gap, gapApi) = await flowAnswering(_gapJson);
      await gap.read(kYCNotifierProvider.notifier).checkBusiness();
      final again =
          await gap.read(kYCNotifierProvider.notifier).checkBusiness();
      expect(again.canContinue, isTrue);
      expect(gapApi.selects, 1);
      expect(
          gap.read(kYCNotifierProvider).businessCheck.registerGapRequiredFields,
          _required);

      final (missing, missingApi) = await flowAnswering(_notFoundJson);
      await missing.read(kYCNotifierProvider.notifier).checkBusiness();
      final blocked =
          await missing.read(kYCNotifierProvider.notifier).checkBusiness();
      expect(blocked.canContinue, isFalse);
      expect(missingApi.selects, 1);
    });

    test('clears the gap when the company changes', () async {
      final (c, _) = await flowAnswering(_gapJson);
      await c.read(kYCNotifierProvider.notifier).checkBusiness();
      c
          .read(kYCNotifierProvider.notifier)
          .setBusinessField('registrationNumber', '654321');
      final check = c.read(kYCNotifierProvider).businessCheck;
      expect(check.status, const BusinessCheckState().status);
      expect(check.registerGapRequiredFields, isNull);
    });

    test('leaves the documents step to the workflow', () async {
      final (off, _) = await flowAnswering(_gapJson);
      await off.read(kYCNotifierProvider.notifier).checkBusiness();
      expect(order(off), isNot(contains(VerificationStep.businessDocuments)));

      final (on, _) = await flowAnswering(_gapJson, business: _documentsOn);
      await on.read(kYCNotifierProvider.notifier).checkBusiness();
      expect(order(on), contains(VerificationStep.businessDocuments));
    });
  });
}
