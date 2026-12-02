import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/presence/background_ask_controller.dart';
import 'package:toden_flutter/src/screens/background_ask_screen.dart';

// The "allow all the time" screen after a submission sits inside the sheet's
// own scroll view, where the height is unbounded. Its Expanded could not be
// laid out there, and the success screen stayed blank on Android, the one
// platform that asks (2026-12-02).

const _config = VerificationConfig(
  apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  country: 'NG',
  scope: 'address',
  addressCollection: AddressCollectionConfig(enabled: true, presenceEnabled: true),
);

Widget _host(Widget child, {required bool scrolls}) => MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(body: scrolls ? SingleChildScrollView(child: child) : child),
    );

void main() {
  for (final scrolls in [true, false]) {
    testWidgets('lays out ${scrolls ? 'inside a scroll view' : 'in a bounded box'}', (tester) async {
      final controller = BackgroundAskController(_config);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(BackgroundAskScreen(config: _config, controller: controller, onDone: () {}), scrolls: scrolls),
      );
      await tester.pump(const Duration(milliseconds: 600));

      expect(tester.takeException(), isNull);
      expect(find.text('Not now'), findsOneWidget);
      expect(tester.getSize(find.byType(BackgroundAskScreen)).height, greaterThan(0));
    });
  }
}
