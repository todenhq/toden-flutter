import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/business_region.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show ServerConfigStatus, ServerSdkConfig;
import 'package:toden_flutter/src/screens/business_details_screen.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/ui_select.dart';

// ─── "My state or region isn't listed", and the federal register note ────────
//
// The select's last option opens the typed-in form and is sent as
// `regionNotListed: true` (a listed region as `subdivisionCode`, neither
// without regions); a region or going back clears it; a `-FD` region is named
// under the select. Also in web lib/business-region.test.tsx and RN
// __tests__/businessRegionNotListed.test.ts.

const _notListed = "My state or region isn't listed";
const _federal = 'Federally incorporated? Choose Canada Federal Companies.';
const _confirm = 'Confirm details & continue';
const _ca = [BusinessRegion(code: 'CA-ON', name: 'Ontario'), BusinessRegion(code: 'CA-FD', name: 'Canada Federal Companies')];

class _Api extends VerificationApiService {
  _Api([this.regions = _ca]) : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');
  final List<BusinessRegion> regions;
  int selects = 0;
  VerifyRequest? submitted;
  @override
  Future<SessionStartResponse> startSession(
          {String? externalUserId, String? workflowId, String? deviceRef, Map<String, dynamic>? device}) async =>
      const SessionStartResponse(sessionId: 'hs_test', resumed: false);
  @override
  Future<void> saveProgress(String sessionId, Map<String, dynamic> progress) async {}

  @override
  Future<BusinessSelectResponse> businessSelect(
      {required String sessionId,
      required String country,
      required String registrationNumber,
      String? subdivisionCode,
      String? registrationName,
      String? product,
      String? sandboxOutcome}) async {
    selects++;
    return const BusinessSelectResponse(checked: true, found: true);
  }

  @override
  Future<BusinessRegionsResponse> businessRegions(String country) async =>
      BusinessRegionsResponse(regions: regions);

  @override
  Future<List<String>> businessCompanyTypes(String country) async => const [];

  @override
  Future<VerifyResponse> verify(VerifyRequest request) async {
    submitted = request;
    return const VerifyResponse(verificationId: 'ver_1', status: 'pending');
  }
}

List<Override> _overrides(_Api api) => [
      verificationConfigProvider.overrideWithValue(VerificationConfig(
          apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', country: 'CA', workflowId: 'wf_test',
          subjectType: 'business', consentStep: false,
          business: WorkflowBusinessConfig.fromJson({'country': 'CA'}))),
      verificationApiServiceProvider.overrideWithValue(api),
      preloadedServerConfigProvider
          .overrideWithValue(const ServerSdkConfig(status: ServerConfigStatus.ready)),
    ];

Future<(ProviderContainer, _Api)> _flow() async {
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

Future<Map<String, dynamic>> _submittedBusiness(ProviderContainer c, _Api api) async {
  c.read(kYCNotifierProvider.notifier).setBusinessField('registrationNumber', '123456');
  await c.read(kYCNotifierProvider.notifier).submitAsync();
  return api.submitted!.business!.toJson();
}

void main() {
  group('choosing "isn\'t listed", in the notifier', () {
    test('opens the typed-in form (pinned not found, no register) and is sent',
        () async {
      final (c, api) = await _flow();
      final n = c.read(kYCNotifierProvider.notifier);
      n.setBusinessRegion('CA-ON');
      n.setBusinessRegion(kRegionNotListed);
      final s = c.read(kYCNotifierProvider);
      expect(s.businessCheck.status, 'manual');
      expect(s.businessRegionNotListed, isTrue);
      expect(s.businessSubdivisionCode, '');
      expect(s.businessSandboxOutcome, 'not_found');
      expect(regionFieldValue(s.businessSubdivisionCode, true), kRegionNotListed);
      expect(regionAnswered(_ca, s.businessSubdivisionCode, true), isTrue);
      n.setBusinessField('registrationNumber', '123456');
      expect((await n.checkBusiness()).canContinue, isTrue);
      expect(api.selects, 0);
      final body = await _submittedBusiness(c, api);
      expect(body['regionNotListed'], isTrue);
      expect(body.containsKey('subdivisionCode'), isFalse);
    });

    test('a listed region chosen afterwards clears it and is sent instead',
        () async {
      final (c, api) = await _flow();
      final n = c.read(kYCNotifierProvider.notifier);
      n.setBusinessRegion(kRegionNotListed);
      n.setBusinessRegion('CA-ON');
      final s = c.read(kYCNotifierProvider);
      expect(s.businessRegionNotListed, isFalse);
      expect(s.businessSubdivisionCode, 'CA-ON');
      expect(s.businessCheck.status, 'manual');
      final body = await _submittedBusiness(c, api);
      expect(body['subdivisionCode'], 'CA-ON');
      expect(body.containsKey('regionNotListed'), isFalse);
    });

    test('back to the search clears it; a country change clears both',
        () async {
      final (c, api) = await _flow();
      final n = c.read(kYCNotifierProvider.notifier);
      n.setBusinessRegion(kRegionNotListed);
      n.setBusinessManualEntry(false);
      final s = c.read(kYCNotifierProvider);
      expect((s.businessRegionNotListed, s.businessCheck.status), (false, 'idle'));
      expect(regionAnswered(_ca, s.businessSubdivisionCode, false), isFalse);
      n.setBusinessRegion('CA-ON');
      n.setBusinessRegion('');
      expect(regionAnswered(const [], c.read(kYCNotifierProvider).businessSubdivisionCode, false), isTrue);
      final body = await _submittedBusiness(c, api);
      expect(body.containsKey('subdivisionCode'), isFalse);
      expect(body.containsKey('regionNotListed'), isFalse);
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
                    child: SizedBox(width: 390, child: BusinessDetailsScreen())))),
      ));
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(
          tester.element(find.byType(BusinessDetailsScreen)));
    }

    testWidgets('offers it last and opens the full form, showing it as chosen',
        (tester) async {
      final api = _Api();
      final c = await mount(tester, api);
      expect(find.text(_federal), findsOneWidget);
      await tester.tap(find.text('Select an option'));
      await tester.pumpAndSettle();
      final options =
          tester.widgetList<UiSelect<String>>(find.byType(UiSelect<String>)).first.options;
      expect(options.last.label, _notListed);
      expect(options.last.footer, isTrue);
      expect(options.where((o) => o.footer), hasLength(1));
      await tester.tap(find.text(_notListed).last);
      await tester.pumpAndSettle();
      expect(c.read(kYCNotifierProvider).businessCheck.status, 'manual');
      expect(find.text(_confirm), findsOneWidget);
      expect(find.textContaining('Registered address'), findsOneWidget);
      // The region field on the form shows the answer.
      expect(find.text(_notListed), findsOneWidget);
      expect(api.selects, 0);
    });

    testWidgets('names the federal register only when the list has one',
        (tester) async {
      expect(federalRegion(_ca)?.name, 'Canada Federal Companies');
      expect(federalRegion(const []), isNull);
      const states = [BusinessRegion(code: 'US-DE', name: 'Delaware')];
      expect(federalRegion(states), isNull);
      await mount(tester, _Api(states));
      expect(find.textContaining('Federally incorporated'), findsNothing);
    });
  });
}
