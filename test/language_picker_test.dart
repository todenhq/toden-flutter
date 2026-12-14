import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/workflow_merge.dart';
import 'package:toden_flutter/src/i18n/english_texts.dart';
import 'package:toden_flutter/src/i18n/flow_language_rebuild.dart';
import 'package:toden_flutter/src/i18n/language_pack.dart';
import 'package:toden_flutter/src/i18n/languages.g.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/language_filter.dart';
import 'package:toden_flutter/src/widgets/language_picker.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/widgets/icons/icons.dart';
import 'package:toden_flutter/src/widgets/sheet_bar.dart';
import 'package:toden_flutter/src/widgets/sheet_parts.dart' show SheetHero;
import 'package:toden_flutter/src/widgets/themed_sheet.dart' show UiSheetCloseButton;
import 'package:toden_flutter/src/widgets/verification_bottom_sheet.dart'
    show kFlowCloseKey;

import 'helpers/language_packs.dart';

// The language picker in the flow's header: a globe and the language's code,
// shown when `languageSelector` is on, opening a searchable list. A pick
// switches the whole flow at once: its words, and its direction. Mirrors the
// React Native SDK's __tests__/languagePicker.test.ts.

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
  Future<void> saveProgress(
      String sessionId, Map<String, dynamic> progress) async {}
}

VerificationConfig _config({bool? languageSelector}) => VerificationConfig(
      apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      country: 'NG',
      languageSelector: languageSelector,
    );

/// Opens the flow with Verification.show, as a host app does.
Future<void> _open(WidgetTester tester, VerificationConfig config) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      verificationApiServiceProvider.overrideWithValue(_Api()),
      preloadedServerConfigProvider.overrideWithValue(
          const ServerSdkConfig(status: ServerConfigStatus.ready)),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () =>
                Verification.show(context: context, config: config),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('Open'));
  await _settle(tester);
  expect(find.byType(VerificationBottomSheet), findsOneWidget);
}

/// The session start reads the device id first: real async, then frames.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

VerificationConfig _flowConfig(WidgetTester tester) =>
    ProviderScope.containerOf(
            tester.element(find.byType(VerificationBottomSheet)),
            listen: false)
        .read(verificationConfigProvider);

/// Opens the picker, searches for [query] and picks [native].
Future<void> _pick(WidgetTester tester, String query, String native) async {
  await tester.tap(find.byKey(kLanguageButtonKey));
  await tester.pumpAndSettle();
  expect(find.text('Search languages'), findsOneWidget);
  await tester.enterText(find.byType(TextField).last, query);
  await tester.pump();
  await tester.tap(find.text(native));
  await _settle(tester);
}

void main() {
  group('the list', () {
    test('lists every supported language with no query', () {
      expect(filterLanguages(kSupportedLanguages, '  '),
          hasLength(kSupportedLanguages.length));
    });

    test('finds a language by its own name, its English name or its code', () {
      List<String> codes(String q) =>
          filterLanguages(kSupportedLanguages, q).map((l) => l.code).toList();
      expect(codes('français'), ['fr']);
      expect(codes('arabic'), ['ar']);
      expect(codes('pt-b'), ['pt-BR']);
      expect(codes('klingon'), isEmpty);
    });

    test('the header names a language by its code in capitals', () {
      expect(languageBadge('en'), 'EN');
      expect(languageBadge('pt-BR'), 'PT-BR');
    });

    test('its words are the React Native SDK\'s, by key', () {
      expect(kEnglishTexts['welcome.language.title'], 'Language');
      expect(kEnglishTexts['welcome.language.change'],
          'Change language, now {language}');
      expect(kEnglishTexts['welcome.language.search'], 'Search languages');
      expect(kEnglishTexts['welcome.language.noMatch'],
          'No language matches your search');
      expect(kEnglishTexts['welcome.language.close'], 'Close language picker');
    });
  });

  group('the workflow', () {
    const base = VerificationConfig(apiKey: 'pk_test_x');

    test('offers it unless the app says otherwise', () {
      final flow =
          WorkflowFlowConfig.fromJson(const {'languageSelector': true});
      expect(mergeWorkflowIntoConfig(base, flow).languageSelector, isTrue);
      expect(
          mergeWorkflowIntoConfig(base.copyWith(languageSelector: false), flow)
              .languageSelector,
          isFalse);
    });

    test('says nothing when it does not set it', () {
      final flow = WorkflowFlowConfig.fromJson(const {});
      expect(mergeWorkflowIntoConfig(base, flow).languageSelector, isNull);
    });
  });

  group('in the header', () {
    setUp(resetLanguagePacksForTests);
    tearDown(resetLanguagePacksForTests);

    testWidgets('is not there unless the flow offers it', (tester) async {
      await _open(tester, _config());
      expect(find.byKey(kLanguageButtonKey), findsNothing);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('shows the language code, and a pick switches the whole flow',
        (tester) async {
      final semantics = tester.ensureSemantics();
      holdTestPack('fr', texts: const {'Close': 'Fermer'});
      await _open(tester, _config(languageSelector: true));
      expect(find.byKey(kLanguageButtonKey), findsOneWidget);
      expect(find.text('EN'), findsOneWidget);
      expect(tester.getSemantics(find.byKey(kFlowCloseKey)).label, 'Close');

      await _pick(tester, 'fran', 'Français');

      expect(find.text('Search languages'), findsNothing,
          reason: 'the sheet closes on a pick');
      expect(_flowConfig(tester).language, 'fr');
      expect(find.text('FR'), findsOneWidget);
      expect(tester.getSemantics(find.byKey(kFlowCloseKey)).label, 'Fermer');
      semantics.dispose();
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
        'opens with the house hero: the globe in its rings, the large title, '
        'then the search 24 in (user, 2026-12-12)', (tester) async {
      await _open(tester, _config(languageSelector: true));
      await tester.tap(find.byKey(kLanguageButtonKey));
      await tester.pumpAndSettle();

      final hero = find.byType(SheetHero);
      expect(hero, findsOneWidget);
      expect(tester.widget<SheetHero>(hero).icon, UiIcons.globe);
      final title = find.descendant(
          of: find.byType(UiSheetLargeTitle), matching: find.text('Language'));
      expect(title, findsOneWidget);
      expect(tester.widget<Text>(title).style?.fontSize,
          tester.element(hero).myazaText.heading2.fontSize);

      // The hero, the title and the search start 24 in from the sheet's edge.
      final search = tester.getRect(find.byKey(kLanguageSearchKey));
      final icon = tester.getRect(find.descendant(
          of: find.byKey(kLanguageSearchKey), matching: find.byType(UiIcon)));
      expect(icon.left - search.left, 24);
      expect(tester.getRect(hero).left - search.left, 24);
      expect(tester.getRect(title).left - search.left, 24);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
        'the hero scrolls away, the search pins under the bar and the compact '
        'title shows', (tester) async {
      await _open(tester, _config(languageSelector: true));
      await tester.tap(find.byKey(kLanguageButtonKey));
      await tester.pumpAndSettle();

      final bar = tester.getRect(find.byKey(kUiSheetBarKey));
      final close = tester.getRect(find.byType(UiSheetCloseButton));
      await tester.drag(
          find.byType(CustomScrollView).last, const Offset(0, -600));
      await tester.pumpAndSettle();

      expect(find.byType(SheetHero).hitTestable(), findsNothing,
          reason: 'the hero scrolled away under the bar');
      expect(tester.getRect(find.byKey(kLanguageSearchKey)).top, bar.bottom,
          reason: 'the search is pinned right under the bar');
      expect(tester.getRect(find.byType(UiSheetCloseButton)), close);
      expect(
          tester
              .widget<AnimatedOpacity>(find.byKey(kUiSheetCompactTitleKey))
              .opacity,
          1);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('a right-to-left pick turns the flow right to left',
        (tester) async {
      holdTestPack('ar');
      await _open(tester, _config(languageSelector: true));
      final sheet = find.byType(VerificationBottomSheet);
      expect(Directionality.of(tester.element(sheet)), TextDirection.ltr);

      await _pick(tester, 'arabic', 'العربية');

      expect(_flowConfig(tester).language, 'ar');
      expect(Directionality.of(tester.element(sheet)), TextDirection.rtl);
      await tester.pump(const Duration(seconds: 2));
    });
  });

  testWidgets('a new language rebuilds every widget under it, const ones too',
      (tester) async {
    _builds = 0;
    Widget tree(String language) =>
        FlowLanguageRebuild(language: language, child: const _Counted());
    await tester.pumpWidget(tree('en'));
    expect(_builds, 1);
    await tester.pumpWidget(tree('en'));
    expect(_builds, 1, reason: 'the same language rebuilds nothing');
    await tester.pumpWidget(tree('fr'));
    expect(_builds, 2);
  });
}

var _builds = 0;

/// A const widget, which its parent's rebuild alone never rebuilds.
class _Counted extends StatelessWidget {
  const _Counted();

  @override
  Widget build(BuildContext context) {
    _builds++;
    return const SizedBox();
  }
}
