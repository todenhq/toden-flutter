import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/document_specimen.dart';
import 'package:toden_flutter/src/widgets/document_ghost.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/widgets/ready_primer.dart';
import 'package:toden_flutter/src/widgets/ready_primer_content.dart';

// ─── "I'm ready" scrolls fully clear of "Use a sample document" ──────────────
//
// The document step fills the sheet's body: the primer above, the Sandbox
// "Use a sample document" pinned under it, "Protected by" under that. Only the
// sample is pinned (user, 2026-12-12: "only the use sample document"): the
// primer's button stays the last thing in its own scroll content. On a short
// phone it can start part-hidden at the scroll's edge, so what is pinned here
// is that it is never covered by the pinned action and scrolls fully into view
// above it, with the content's own bottom padding under it.

const _footerKey = Key('sample-action');

ReadyContent _passport() => documentReady(
      name: 'Passport',
      subject: const DocumentSpecimenSubject(
        idType: 'passport',
        title: 'Passport',
        country: 'Nigeria',
        side: SpecimenSide.front,
      ),
      aspect: 1.42,
      twoSided: false,
      accent: const Color(0xFF5645F5),
    );

/// The document step's composition (document_capture_screen.dart): the
/// primer Expanded, the sample action under it, on a phone-sized body.
Widget _step({required Size size}) => ProviderScope(
      overrides: [
        verificationConfigProvider.overrideWithValue(const VerificationConfig(
          apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          country: 'NG',
        )),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: const [UiColorScheme.light]),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ReadyPrimer(content: _passport(), onReady: () {}),
                  ),
                  // The sample action's height: its top gap and a 44pt button.
                  const SizedBox(key: _footerKey, height: 52),
                ],
              ),
            ),
          ),
        ),
      ),
    );

/// The primer's padding under its button, inside its scroll view.
const double _bottomPadding = 16;

Future<void> _expectButtonScrollsClear(WidgetTester tester, Size size) async {
  await tester.pumpWidget(_step(size: size));
  await tester.pump(const Duration(milliseconds: 300));
  expect(tester.takeException(), isNull, reason: 'nothing overflows');

  final footer = tester.getRect(find.byKey(_footerKey));
  final scroll = find.descendant(
      of: find.byType(ReadyPrimer), matching: find.byType(Scrollable));
  expect(scroll, findsOneWidget);
  // The button is in the scroll content, not pinned.
  expect(find.descendant(of: scroll, matching: find.byType(UiButton)),
      findsOneWidget);
  // The scroll view ends where the sample action begins: never under it.
  expect(tester.getRect(scroll).bottom, lessThanOrEqualTo(footer.top + 0.5));

  // Scrolled to the end, the whole button is in view, above the action.
  await tester.drag(scroll, const Offset(0, -2000));
  await tester.pump();
  final button = tester.getRect(find.byType(UiButton));
  expect(button.height, greaterThanOrEqualTo(44),
      reason: 'the whole button, at its full height');
  expect(button.top, greaterThanOrEqualTo(0));
  expect(footer.top - button.bottom, closeTo(_bottomPadding, 1),
      reason: 'the bottom padding of the content clears it from the action');

  await tester.pumpWidget(const SizedBox());
}

void main() {
  testWidgets(
      'a short phone: the button scrolls fully into view above the sample action',
      (tester) async {
    await _expectButtonScrollsClear(tester, const Size(360, 480));
  });

  testWidgets(
      'an iPhone body: the button scrolls fully into view above the sample action',
      (tester) async {
    await _expectButtonScrollsClear(tester, const Size(390, 600));
  });

  testWidgets('a tall phone: the button at the foot, above the sample action',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1100);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_step(size: const Size(390, 1000)));
    await tester.pump(const Duration(milliseconds: 300));
    final button = tester.getRect(find.byType(UiButton));
    final footer = tester.getRect(find.byKey(_footerKey));
    expect(footer.top - button.bottom, closeTo(_bottomPadding, 1),
        reason: 'at the foot of the content, not after it');
    await tester.pumpWidget(const SizedBox());
  });
}
