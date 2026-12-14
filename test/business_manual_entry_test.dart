import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/business_details_validity.dart';
import 'package:toden_flutter/src/config/business_register_gap.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show ServerConfigStatus, ServerSdkConfig;
import 'package:toden_flutter/src/screens/business_details_screen.dart';
import 'package:toden_flutter/src/services/api_service.dart';

// ─── "Not in the registry?": the company typed in by choice ──────────────────
//
// The card under the search opens the full details form at once (no number
// entry screen). The check settles as `manual`: the registration number,
// registered name, address, incorporation date and company type are required,
// Continue goes on without asking the register, and going back to the search
// clears it all, the test-result pin included. The same cases run in the web
// (lib/business-manual-entry.test.tsx) and RN
// (__tests__/businessManualEntry.test.ts) SDKs.

const _search = 'Search by business name or registration number';
const _title = 'Not in the registry?';
const _body = 'Enter the details yourself.';
const _confirm = 'Confirm details & continue';

class _Api extends VerificationApiService {
  _Api() : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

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
    return const BusinessSelectResponse(checked: true, found: true);
  }

  @override
  Future<BusinessRegionsResponse> businessRegions(String country) async =>
      const BusinessRegionsResponse();

  @override
  Future<List<String>> businessCompanyTypes(String country) async => const [];
}

List<Override> _overrides(_Api api) => [
      verificationConfigProvider.overrideWithValue(VerificationConfig(
        apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        country: 'SC',
        workflowId: 'wf_test',
        subjectType: 'business',
        consentStep: false,
        business: WorkflowBusinessConfig.fromJson({'country': 'SC'}),
      )),
      verificationApiServiceProvider.overrideWithValue(api),
      preloadedServerConfigProvider.overrideWithValue(
        const ServerSdkConfig(status: ServerConfigStatus.ready),
      ),
    ];

bool _enabled(WidgetTester tester, String label) => tester
    .widgetList<UiButton>(find.byType(UiButton))
    .where((b) => b.label == label)
    .last
    .onPressed != null;

void main() {
  group('the typed-in form', () {
    final base = (
      modes: {for (final f in CompanyInfoField.values) f: CompanyInfoMode.off},
      nameRequired: false,
    );

    test('requires the fallback fields, whatever the workflow set for them', () {
      expect(registerGapFallbackFields,
          ['registrationName', 'address', 'dateOfIncorporation', 'companyType']);
      final req = detailsRequirementsForCheck(base,
          status: 'manual', registerGapRequiredFields: null);
      expect(req.nameRequired, isTrue);
      expect(req.modes[CompanyInfoField.address], CompanyInfoMode.required);
      expect(req.modes[CompanyInfoField.dateOfIncorporation], CompanyInfoMode.required);
      expect(req.modes[CompanyInfoField.companyType], CompanyInfoMode.required);
      expect(req.modes[CompanyInfoField.email], CompanyInfoMode.off);
    });

    test('continues and shows no "could not find" note', () {
      expect(isManualEntry('manual'), isTrue);
      expect(isManualEntry('register_gap'), isFalse);
      expect(businessCheckContinues('manual'), isTrue);
      expect(checkPanelVisible('manual'), isFalse);
    });
  });

  group('typing the company in, in the notifier', () {
    Future<(ProviderContainer, _Api)> flow() async {
      final api = _Api();
      final c = ProviderContainer(overrides: [
        ..._overrides(api),
        kYCNotifierProvider.overrideWith(VerificationNotifier.new),
      ]);
      addTearDown(c.dispose);
      c.read(kYCNotifierProvider.notifier);
      for (var i = 0; i < 20 && c.read(kYCNotifierProvider).sessionId == null; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      return (c, api);
    }

    test('pins not found outside production and never asks the register', () async {
      final (c, api) = await flow();
      final n = c.read(kYCNotifierProvider.notifier);
      n.setBusinessManualEntry(true);
      expect(c.read(kYCNotifierProvider).businessSandboxOutcome, 'not_found');
      // Typing the number does not undo the choice.
      n.setBusinessField('registrationNumber', '123456');
      n.setBusinessField('country', 'KE');
      expect(c.read(kYCNotifierProvider).businessCheck.status, 'manual');
      final result = await n.checkBusiness();
      expect(result.canContinue, isTrue);
      expect(api.selects, 0);
    });

    test('back to the search clears the choice, the pin and the company typed in',
        () async {
      final (c, api) = await flow();
      final n = c.read(kYCNotifierProvider.notifier);
      n.setBusinessManualEntry(true);
      n.setBusinessField('registrationNumber', '123456');
      n.setBusinessField('registrationName', 'Acme Holdings');
      n.setBusinessManualEntry(false);
      final s = c.read(kYCNotifierProvider);
      expect(s.businessCheck.status, 'idle');
      expect(s.businessSandboxOutcome, 'verified');
      expect(s.registrationNumber, '');
      expect(s.registrationName, '');
      // A company picked next is checked again.
      n.setBusinessField('registrationNumber', '654321');
      await n.checkBusiness();
      expect(api.selects, 1);
    });
  });

  group('the business step', () {
    Future<ProviderContainer> mount(WidgetTester tester, _Api api) async {
      await tester.pumpWidget(ProviderScope(
        overrides: _overrides(api),
        child: MaterialApp(
          theme: ThemeData(extensions: const [UiColorScheme.light]),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(width: 390, child: BusinessDetailsScreen()),
            ),
          ),
        ),
      ));
      await tester.pump();
      return ProviderScope.containerOf(
          tester.element(find.byType(BusinessDetailsScreen)));
    }

    testWidgets('the search reads its new placeholder, with the card under it',
        (tester) async {
      await mount(tester, _Api());
      expect(find.widgetWithText(TextField, _search), findsOneWidget);
      expect(find.text(_title), findsOneWidget);
      expect(find.text(_body), findsOneWidget);
      expect(find.bySemanticsLabel('$_title $_body'), findsOneWidget);
    });

    testWidgets('the card opens the full form, and Continue asks no register',
        (tester) async {
      final api = _Api();
      final c = await mount(tester, api);
      await tester.tap(find.text(_title));
      await tester.pumpAndSettle();

      // Straight to the full form: the company fields, the confirm button.
      expect(find.widgetWithText(TextField, _search), findsNothing);
      expect(find.textContaining('Registered address'), findsOneWidget);
      expect(find.text(_confirm), findsOneWidget);
      expect(find.text(_title), findsNothing);
      expect(_enabled(tester, _confirm), isFalse);

      // Everything but the number: still held.
      final n = c.read(kYCNotifierProvider.notifier);
      n.setBusinessField('registrationName', 'Acme Holdings');
      n.setBusinessField('address', '1 Main Street');
      n.setBusinessField('dateOfIncorporation', '2020-01-01');
      n.setBusinessField('companyType', 'Private company');
      await tester.pump();
      expect(_enabled(tester, _confirm), isFalse);
      n.setBusinessField('registrationNumber', '123456');
      await tester.pump();
      expect(_enabled(tester, _confirm), isTrue);

      final before = c.read(kYCNotifierProvider).currentStep;
      await tester.ensureVisible(find.text(_confirm));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_confirm));
      await tester.pumpAndSettle();
      expect(api.selects, 0);
      expect(c.read(kYCNotifierProvider).currentStep, isNot(before));
    });

    testWidgets('the link back returns to the search and clears the choice',
        (tester) async {
      final c = await mount(tester, _Api());
      await tester.tap(find.text(_title));
      await tester.pumpAndSettle();
      expect(c.read(kYCNotifierProvider).businessSandboxOutcome, 'not_found');

      await tester.tap(find.text(_search));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, _search), findsOneWidget);
      expect(find.text(_title), findsOneWidget);
      expect(find.textContaining('Registered address'), findsNothing);
      expect(c.read(kYCNotifierProvider).businessCheck.status, 'idle');
      expect(c.read(kYCNotifierProvider).businessSandboxOutcome, 'verified');
    });
  });
}
