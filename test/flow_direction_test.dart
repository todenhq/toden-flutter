import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'helpers/language_packs.dart';
import 'package:toden_flutter/src/i18n/text_scope.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/widgets/icons/icons.dart';
import 'package:toden_flutter/src/widgets/themed_sheet.dart';

// A right-to-left language lays the flow out right to left: the flow itself,
// a sheet it opens (a sibling route, which would otherwise take the app's
// direction), and the arrows that point along the line of reading.

VerificationConfig _config(String? language) => VerificationConfig(
      apiKey: 'pk_test_stub',
      country: 'NG',
      language: language,
    );

Widget _flow(String? language, Widget Function(BuildContext) body) =>
    ProviderScope(
      overrides: [
        verificationConfigProvider.overrideWithValue(_config(language))
      ],
      child: MaterialApp(
        home: Consumer(
          builder: (context, ref, _) => inFlowDirection(
            ref.read(verificationConfigProvider),
            Scaffold(body: Builder(builder: body)),
          ),
        ),
      ),
    );

bool _mirrored(WidgetTester tester, Finder icon) => find
    .descendant(of: icon, matching: find.byType(Transform))
    .evaluate()
    .isNotEmpty;

void main() {
  test('the flow reads right to left in Arabic, Hebrew and Persian', () {
    for (final code in ['ar', 'he', 'fa']) {
      expect(flowTextDirectionOf(_config(code)), TextDirection.rtl,
          reason: code);
    }
    expect(flowTextDirectionOf(_config('fr')), TextDirection.ltr);
    expect(flowTextDirectionOf(_config(null)), TextDirection.ltr);
  });

  testWidgets('a sheet opened from an Arabic flow is right to left too',
      (tester) async {
    late BuildContext flowContext;
    await tester.pumpWidget(_flow('ar', (context) {
      flowContext = context;
      return const SizedBox.expand();
    }));
    expect(Directionality.of(flowContext), TextDirection.rtl);

    showUiSheet<void>(
      flowContext,
      showHeader: false,
      builder: (_) => const SizedBox(key: Key('sheet-body'), height: 40),
    );
    await tester.pumpAndSettle();
    expect(
      Directionality.of(tester.element(find.byKey(const Key('sheet-body')))),
      TextDirection.rtl,
    );
  });

  testWidgets('arrows along the line of reading mirror; other icons do not',
      (tester) async {
    await tester.pumpWidget(_flow(
      'ar',
      (_) => const Row(children: [
        UiIcon(UiIcons.chevronRight, key: Key('chevron')),
        UiIcon(UiIcons.camera, key: Key('camera')),
        UiIcon(UiIcons.arrowLeft,
            key: Key('pinned'), matchTextDirection: false),
      ]),
    ));
    expect(_mirrored(tester, find.byKey(const Key('chevron'))), isTrue);
    expect(_mirrored(tester, find.byKey(const Key('camera'))), isFalse);
    expect(_mirrored(tester, find.byKey(const Key('pinned'))), isFalse);

    await tester.pumpWidget(_flow(
      'en',
      (_) => const UiIcon(UiIcons.chevronRight, key: Key('chevron')),
    ));
    expect(_mirrored(tester, find.byKey(const Key('chevron'))), isFalse);
  });

  test('country names come in the flow language, English otherwise', () {
    expect(countryLabel('ng'), 'Nigeria');
    holdTestPack('ar', regions: const {'NG': 'نيجيريا'});
    expect(countryLabel('NG', language: 'ar'), 'نيجيريا');
    expect(countryLabel('NG', language: 'xx'), 'Nigeria');
    expect(countryLabel('ZZ', language: 'ar'), 'ZZ');
  });
}
