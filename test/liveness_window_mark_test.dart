import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart' show ServerConfigStatus, ServerSdkConfig;
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/screens/liveness_window_mark.dart';

class _StubApi extends VerificationApiService {
  _StubApi() : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');
}

void main() {
  test('the mark fills the window and a little more, centred across it', () {
    final place = windowMarkPlacement(const Size(280, 370));
    // The drawn part (70% of the square) is 110% of the window.
    expect(place.size * 0.7, closeTo(280 * 1.1, 0.001));
    expect(place.x + place.size / 2, closeTo(140, 0.001));
  });

  test('it is fainter than the console sign-in page draws it, so the face shows through', () {
    expect(kWindowMarkSolid.a, lessThan(0.06));
    expect(kWindowMarkLight.a, lessThan(0.035));
    expect(kWindowMarkEdge.a, lessThan(0.16));
  });

  Widget host({SdkConfigBranding? branding, UiColorScheme scheme = UiColorScheme.light}) => ProviderScope(
        overrides: [
          verificationConfigProvider.overrideWithValue(
            const VerificationConfig(apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', country: 'NG'),
          ),
          verificationApiServiceProvider.overrideWithValue(_StubApi()),
          preloadedServerConfigProvider.overrideWithValue(
            ServerSdkConfig(status: ServerConfigStatus.ready, branding: branding),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(extensions: [scheme]),
          home: const Center(child: SizedBox(width: 280, height: 370, child: LivenessWindowMark())),
        ),
      );

  testWidgets('it paints inside a window, on a light screen and a dark one', (tester) async {
    await tester.pumpWidget(host());
    expect(find.byKey(const ValueKey('liveness-window-mark')), findsOneWidget);
    await tester.pumpWidget(host(scheme: UiColorScheme.dark));
    expect(find.byKey(const ValueKey('liveness-window-mark')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // A white-label flow's attribution is the organisation's own, so Toden's
  // mark is not in its liveness window (user, 2026-12-02).
  testWidgets('it is not drawn on a white-label flow', (tester) async {
    await tester.pumpWidget(host(
      branding: const SdkConfigBranding(trustAttribution: SdkTrustAttribution.custom(logo: 'https://x/l.png')),
    ));
    expect(find.byKey(const ValueKey('liveness-window-mark')), findsNothing);
  });
}
