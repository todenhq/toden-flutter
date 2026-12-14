import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/test_result.dart';
import 'package:toden_flutter/src/i18n/english_texts.dart';
import 'package:toden_flutter/src/providers/session_progress.dart';
import 'package:toden_flutter/src/providers/session_restore.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/sandbox_banner.dart';
import 'package:toden_flutter/src/widgets/sheet_parts.dart';
import 'package:toden_flutter/src/widgets/test_result_sheet.dart';
import 'package:toden_flutter/src/widgets/themed_sheet.dart';

// ─── The tester's "Test result" pick ─────────────────────────────────────────
//
// In Sandbox and Development, while Core offers it (`testResultPicker: true`),
// Continue on the flow's opening step opens a sheet that picks how the
// verification ends (2026-12-12; an inline card before).
// The pick rides the submission as `testOutcome` and the session's progress,
// so a resume keeps it. Never in Production, never without Core's say-so.

class _Api extends VerificationApiService {
  _Api({this.snapshot}) : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

  final Map<String, dynamic>? snapshot;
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
      SessionStartResponse(sessionId: 'hs_test', resumed: false, configSnapshot: snapshot);

  @override
  Future<void> saveProgress(String sessionId, Map<String, dynamic> progress) async {}
}

ServerSdkConfig _server(String environment, {bool picker = true}) => ServerSdkConfig(
      status: ServerConfigStatus.ready,
      environment: environment,
      testResultPicker: picker,
    );

IdTypeConfig get _passport => kCuratedIdTypes['NG']!.firstWhere((t) => t.key == 'passport');

(ProviderContainer, _Api) _container(ServerSdkConfig server, {Map<String, dynamic>? snapshot}) {
  final api = _Api(snapshot: snapshot);
  final c = ProviderContainer(overrides: [
    verificationConfigProvider.overrideWithValue(const VerificationConfig(
      apiKey: 'pk_test_stub',
      country: 'NG',
      userId: 'user_1',
    )),
    verificationApiServiceProvider.overrideWithValue(api),
    preloadedServerConfigProvider.overrideWithValue(server),
  ]);
  return (c, api);
}

Future<void> _pumpFlow(WidgetTester tester, ServerSdkConfig server, {bool consentStep = true}) async {
  // Wide: the test font draws every glyph a full em wide.
  tester.view.physicalSize = const Size(3000, 6000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      verificationApiServiceProvider.overrideWithValue(_Api()),
      preloadedServerConfigProvider.overrideWithValue(server),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: VerificationWidget(
          config: VerificationConfig(
            apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            country: 'NG',
            consentStep: consentStep,
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

ProviderContainer _container0(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(TestResultSheetHost)));

VerificationState _flow(WidgetTester tester) => _container0(tester).read(kYCNotifierProvider);

VerificationNotifier _notifier(WidgetTester tester) => _container0(tester).read(kYCNotifierProvider.notifier);

/// Lets a sheet finish rising or going away (a single long pump is one frame).
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

/// The labels of the sheet's checked radios.
List<String> _checked(WidgetTester tester) => [
      for (final row in tester.widgetList<SheetRow>(find.byType(SheetRow)))
        if (row.radio && row.selected) row.title,
    ];

void main() {
  group('when the picker is offered', () {
    test('only when Core serves it and the environment is Sandbox or Development', () {
      expect(testResultPickerShown(environment: 'SANDBOX', served: true), isTrue);
      expect(testResultPickerShown(environment: 'DEVELOPMENT', served: true), isTrue);
      expect(testResultPickerShown(environment: 'PRODUCTION', served: true), isFalse);
      expect(testResultPickerShown(environment: null, served: true), isFalse);
      expect(testResultPickerShown(environment: 'SANDBOX', served: false), isFalse);
    });

    test('a served value turns it on only when it is true', () {
      expect(testResultPickerServed(true), isTrue);
      for (final raw in [null, false, 'true', 1]) {
        expect(testResultPickerServed(raw), isFalse);
      }
      expect(SdkConfigResponse.fromJson(const {'testResultPicker': true}).testResultPicker, isTrue);
      expect(SdkConfigResponse.fromJson(const {}).testResultPicker, isFalse);
      // A workflow mount reads it beside the config or inside it.
      expect(WorkflowResolution.fromJson(const {'testResultPicker': true}).testResultPicker, isTrue);
      expect(
        WorkflowResolution.fromJson(const {'config': {'testResultPicker': true}}).testResultPicker,
        isTrue,
      );
      expect(WorkflowResolution.fromJson(const {}).testResultPicker, isFalse);
    });

    test("the session's own config can offer it", () {
      const state = VerificationState(
        serverConfig: ServerSdkConfig(status: ServerConfigStatus.ready, environment: 'SANDBOX'),
        testResultPickerFromSession: true,
      );
      expect(testResultPickerOn(state), isTrue);
    });

    test("a session started with it on turns it on for a mount /config said nothing to", () async {
      final (c, _) = _container(_server('SANDBOX', picker: false), snapshot: const {'testResultPicker': true});
      addTearDown(c.dispose);
      c.read(kYCNotifierProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(testResultPickerOn(c.read(kYCNotifierProvider)), isTrue);
    });

    testWidgets('the opening step no longer draws the card', (tester) async {
      await _pumpFlow(tester, _server('SANDBOX'));
      expect(find.text('Test result'), findsNothing);
      expect(find.text('FOR TESTERS'), findsNothing);
      expect(find.byType(TestResultSheetBody), findsNothing);
      await _unmount(tester);
    });

    testWidgets('Continue opens the sheet in Sandbox: three results, Approved selected', (tester) async {
      await _pumpFlow(tester, _server('SANDBOX'));
      await tester.tap(find.text('Continue'));
      await _settle(tester);
      expect(find.byType(TestResultSheetBody), findsOneWidget);
      expect(find.text('Test result'), findsOneWidget);
      expect(find.text('FOR TESTERS'), findsOneWidget);
      expect(find.text('Real result'), findsNothing);
      for (final label in ['Approved', 'In review', 'Declined']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(_checked(tester), ['Approved']);
      expect(_flow(tester).currentStep, VerificationStep.consent);
      await _unmount(tester);
    });

    testWidgets('Continue opens the sheet in Development: four results, Real result selected', (tester) async {
      await _pumpFlow(tester, _server('DEVELOPMENT'));
      await tester.tap(find.text('Continue'));
      await _settle(tester);
      for (final label in ['Real result', 'Approved', 'In review', 'Declined']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(_checked(tester), ['Real result']);
      await _unmount(tester);
    });

    testWidgets('on the first real step when the consent screen is off', (tester) async {
      await _pumpFlow(tester, _server('SANDBOX'), consentStep: false);
      final notifier = _notifier(tester);
      final opening = notifier.state.currentStep;
      notifier.nextStep();
      await _settle(tester);
      expect(find.byType(TestResultSheetBody), findsOneWidget);
      expect(_flow(tester).currentStep, opening);
      await _unmount(tester);
    });

    testWidgets('closing the sheet stays on the step with no pick; Continue asks again', (tester) async {
      await _pumpFlow(tester, _server('SANDBOX'));
      await tester.tap(find.text('Continue'));
      await _settle(tester);
      await tester.tap(find.byType(UiSheetCloseButton));
      await _settle(tester);
      expect(find.byType(TestResultSheetBody), findsNothing);
      expect(_flow(tester).currentStep, VerificationStep.consent);
      expect(_flow(tester).testOutcomeChosen, isFalse);
      expect(_flow(tester).testResultAsking, isFalse);
      await tester.tap(find.text('Continue'));
      await _settle(tester);
      expect(find.byType(TestResultSheetBody), findsOneWidget);
      await _unmount(tester);
    });

    testWidgets("the sheet's Continue saves the pick and moves on", (tester) async {
      await _pumpFlow(tester, _server('SANDBOX'));
      await tester.tap(find.text('Continue'));
      await _settle(tester);
      await tester.tap(find.text('Declined'));
      await tester.pump();
      await tester.tap(find.descendant(of: find.byType(TestResultSheetBody), matching: find.text('Continue')));
      await _settle(tester);
      expect(find.byType(TestResultSheetBody), findsNothing);
      expect(_flow(tester).testOutcome, 'declined');
      expect(_flow(tester).currentStep, isNot(VerificationStep.consent));
      // The strip still says the result is forced.
      expect(find.text('Test result: Declined'), findsOneWidget);
      await _unmount(tester);
    });

    testWidgets('Continue moves on directly once a pick exists', (tester) async {
      await _pumpFlow(tester, _server('DEVELOPMENT'));
      _notifier(tester).setTestOutcome(null);
      await tester.tap(find.text('Continue'));
      await _settle(tester);
      expect(find.byType(TestResultSheetBody), findsNothing);
      expect(_flow(tester).currentStep, isNot(VerificationStep.consent));
      await _unmount(tester);
    });

    testWidgets('Continue moves on directly in Production or while Core does not offer it', (tester) async {
      for (final server in [_server('PRODUCTION'), _server('SANDBOX', picker: false)]) {
        await _pumpFlow(tester, server);
        await tester.tap(find.text('Continue'));
        await _settle(tester);
        expect(find.byType(TestResultSheetBody), findsNothing);
        expect(_flow(tester).currentStep, isNot(VerificationStep.consent));
        await _unmount(tester);
      }
    });
  });

  group("the header's tester control", () {
    Future<void> pickDeclined(WidgetTester tester) async {
      await tester.tap(find.text('Continue'));
      await _settle(tester);
      await tester.tap(find.text('Declined'));
      await tester.pump();
      await tester.tap(find.descendant(of: find.byType(TestResultSheetBody), matching: find.text('Continue')));
      await _settle(tester);
    }

    testWidgets('shows only once a pick is made, in the header', (tester) async {
      await _pumpFlow(tester, _server('SANDBOX'));
      expect(find.byKey(kTestResultControlKey), findsNothing);
      await pickDeclined(tester);
      expect(find.byKey(kTestResultControlKey), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(kTestResultControlKey)).label,
        'Change test result, now Declined',
      );
      await _unmount(tester);
    });

    testWidgets('never where the picker is not offered', (tester) async {
      for (final server in [_server('PRODUCTION'), _server('SANDBOX', picker: false)]) {
        await _pumpFlow(tester, server);
        _notifier(tester).setTestOutcome('approved');
        await tester.pump();
        expect(find.byKey(kTestResultControlKey), findsNothing);
        await _unmount(tester);
      }
    });

    test('shows only when offered, picked and not submitted', () {
      final picked = VerificationState(serverConfig: _server('SANDBOX'), testOutcome: 'review', testOutcomeChosen: true);
      expect(testResultControlShown(picked, submitted: false), isTrue);
      expect(testResultControlShown(picked, submitted: true), isFalse);
      expect(testResultControlShown(picked.copyWith(clearTestOutcome: true), submitted: false), isFalse);
      expect(
        testResultControlShown(
          VerificationState(serverConfig: _server('DEVELOPMENT'), testOutcomeChosen: true),
          submitted: false,
        ),
        isTrue,
      );
      expect(testResultControlShown(VerificationState(serverConfig: _server('PRODUCTION'), testOutcome: 'review', testOutcomeChosen: true), submitted: false), isFalse);
    });

    test("the dot's tint follows the pick", () {
      expect(testResultTone('approved'), TestResultTone.success);
      expect(testResultTone('review'), TestResultTone.warning);
      expect(testResultTone('declined'), TestResultTone.error);
      expect(testResultTone(null), TestResultTone.neutral);
    });

    testWidgets('its dot is red for Declined', (tester) async {
      await _pumpFlow(tester, _server('SANDBOX'));
      await pickDeclined(tester);
      final dot = tester.widget<Container>(find.byKey(kTestResultDotKey));
      expect((dot.decoration! as BoxDecoration).color, UiColors.error);
      await _unmount(tester);
    });

    testWidgets('change mode: the current pick selected, Continue saves the new one and stays', (tester) async {
      await _pumpFlow(tester, _server('SANDBOX'));
      await pickDeclined(tester);
      final step = _flow(tester).currentStep;
      await tester.tap(find.byKey(kTestResultControlKey));
      await _settle(tester);
      expect(find.byType(TestResultSheetBody), findsOneWidget);
      expect(_checked(tester), ['Declined']);
      await tester.tap(find.text('Approved'));
      await tester.pump();
      await tester.tap(find.descendant(of: find.byType(TestResultSheetBody), matching: find.text('Continue')));
      await _settle(tester);
      expect(find.byType(TestResultSheetBody), findsNothing);
      expect(_flow(tester).testOutcome, 'approved');
      expect(_flow(tester).testOutcomeChosen, isTrue);
      expect(_flow(tester).currentStep, step);
      expect((progressFromState(_flow(tester))['data'] as Map)['testOutcome'], 'approved');
      await _unmount(tester);
    });

    testWidgets('closing the change sheet changes nothing', (tester) async {
      await _pumpFlow(tester, _server('SANDBOX'));
      await pickDeclined(tester);
      final step = _flow(tester).currentStep;
      await tester.tap(find.byKey(kTestResultControlKey));
      await _settle(tester);
      await tester.tap(find.text('Approved'));
      await tester.pump();
      await tester.tap(find.byType(UiSheetCloseButton));
      await _settle(tester);
      expect(find.byType(TestResultSheetBody), findsNothing);
      expect(_flow(tester).testOutcome, 'declined');
      expect(_flow(tester).testResultChanging, isFalse);
      expect(_flow(tester).currentStep, step);
      await _unmount(tester);
    });

    testWidgets('the banner stays plain text, with no button', (tester) async {
      await _pumpFlow(tester, _server('SANDBOX'));
      await pickDeclined(tester);
      final banner = find.byType(SandboxBanner);
      expect(find.descendant(of: banner, matching: find.text('Test result: Declined')), findsOneWidget);
      expect(find.descendant(of: banner, matching: find.byType(InkWell)), findsNothing);
      expect(find.descendant(of: banner, matching: find.byType(GestureDetector)), findsNothing);
      await tester.tap(find.text('Test result: Declined'), warnIfMissed: false);
      await _settle(tester);
      expect(find.byType(TestResultSheetBody), findsNothing);
      await _unmount(tester);
    });
  });

  group('the choices', () {
    test('Sandbox: the three results, Approved first and selected', () {
      expect(testResultChoices('SANDBOX'), ['approved', 'review', 'declined']);
    });

    test('Development: all four, Real result first and selected', () {
      expect(testResultChoices('DEVELOPMENT'), [null, 'approved', 'review', 'declined']);
    });

    test('a Real result counts as no pick in Sandbox', () {
      expect(testResultPickMade(environment: 'SANDBOX', chosen: true, pick: null), isFalse);
      expect(testResultPickMade(environment: 'SANDBOX', chosen: true, pick: 'approved'), isTrue);
      expect(testResultPickMade(environment: 'DEVELOPMENT', chosen: true, pick: null), isTrue);
      expect(testResultPickMade(environment: 'DEVELOPMENT', chosen: false, pick: null), isFalse);
    });
  });

  group('the submission', () {
    test('carries the pick as testOutcome', () async {
      final (c, api) = _container(_server('SANDBOX'));
      addTearDown(c.dispose);
      final notifier = c.read(kYCNotifierProvider.notifier)..setTestOutcome('review');
      notifier.setIdType(_passport);
      await notifier.submitAsync();
      expect(api.submitted!.toJson()['testOutcome'], 'review');
    });

    test('leaves the key out for the real result', () async {
      final (c, api) = _container(_server('SANDBOX'));
      addTearDown(c.dispose);
      final notifier = c.read(kYCNotifierProvider.notifier)
        ..setTestOutcome('approved')
        ..setTestOutcome(null);
      notifier.setIdType(_passport);
      await notifier.submitAsync();
      expect(api.submitted!.toJson().containsKey('testOutcome'), isFalse);
    });

    test('never sends a pick in Production or once Core stops offering it', () async {
      for (final server in [_server('PRODUCTION'), _server('SANDBOX', picker: false)]) {
        final (c, api) = _container(server);
        addTearDown(c.dispose);
        final notifier = c.read(kYCNotifierProvider.notifier)..setTestOutcome('declined');
        notifier.setIdType(_passport);
        await notifier.submitAsync();
        expect(api.submitted!.toJson().containsKey('testOutcome'), isFalse);
      }
    });

    test('ignores a value Core does not know', () {
      expect(testOutcomeToSend(pick: 'verified', shown: true), isNull);
      expect(testOutcomeOf('approve'), isNull);
    });
  });

  group('a resume', () {
    test('keeps the pick through the saved progress', () {
      const before = VerificationState(currentStep: VerificationStep.idType, testOutcome: 'declined');
      final progress = progressFromState(before);
      expect((progress['data'] as Map)['testOutcome'], 'declined');
      final restored = restoredState(const VerificationState(), progress);
      expect(restored.testOutcome, 'declined');
    });

    test('the real result saves nothing, and a bad value restores nothing', () {
      final progress = progressFromState(const VerificationState(currentStep: VerificationStep.idType));
      expect((progress['data'] as Map).containsKey('testOutcome'), isFalse);
      final restored = restoredState(const VerificationState(), {
        'step': 'id-type',
        'data': {'testOutcome': 'verified'},
      });
      expect(restored.testOutcome, isNull);
    });
  });

  group('a resume and the sheet', () {
    test('a saved pick is not asked again, Real result included in Development', () {
      final progress = progressFromState(const VerificationState(testOutcomeChosen: true));
      expect((progress['data'] as Map)['testOutcomeChosen'], isTrue);
      final restored = restoredState(VerificationState(serverConfig: _server('DEVELOPMENT')), progress);
      expect(restored.testOutcomeChosen, isTrue);
      expect(testResultAskDue(restored), isFalse);
    });

    test('a saved Real result in Sandbox counts as no pick', () {
      final restored = restoredState(VerificationState(serverConfig: _server('SANDBOX')), {
        'step': 'consent',
        'data': {'testOutcomeChosen': true},
      });
      expect(testResultAskDue(restored), isTrue);
    });
  });

  test('the texts are in the English catalogue', () {
    expect(kEnglishTexts['testResult.title'], 'Test result');
    expect(kEnglishTexts['testResult.indicator'], 'Test result: {result}');
    expect(kEnglishTexts['testResult.option.review'], 'In review');
    expect(kEnglishTexts['testResult.change'], 'Change test result, now {result}');
  });
}
