import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show ServerConfigStatus, ServerSdkConfig;
import 'package:toden_flutter/src/screens/business_region_select.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/icons/icons.dart';

// The state or region field explains itself: the info icon after its label
// shows, under the label, why a region is asked (there is no hover on a
// phone), and hides it again. The web SDK shows the same text as a tooltip.

const _hint =
    'Companies here are registered by state or region, not nationally. Choose the one your company was registered in so we check the right register.';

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

void main() {
  testWidgets('the info icon after the label shows and hides the hint',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        verificationConfigProvider.overrideWithValue(VerificationConfig(
          apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          country: 'US',
          workflowId: 'wf_test',
          subjectType: 'business',
          business: WorkflowBusinessConfig.fromJson({'country': 'US'}),
        )),
        verificationApiServiceProvider.overrideWithValue(_Api()),
        preloadedServerConfigProvider.overrideWithValue(
          const ServerSdkConfig(status: ServerConfigStatus.ready),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: const [UiColorScheme.light]),
        home: const Scaffold(
          body: BusinessRegionSelect(
            regions: [BusinessRegion(code: 'US-DE', name: 'Delaware')],
          ),
        ),
      ),
    ));
    await tester.pump();

    expect(find.text('State or region of registration'), findsOneWidget);
    expect(find.text(_hint), findsNothing);
    // The icon announces the hint, so a screen reader reaches it unopened.
    expect(
      tester.getSemantics(find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.hint == _hint)),
      matchesSemantics(
        label: 'State or region of registration',
        hint: _hint,
        isButton: true,
        hasExpandedState: true,
      ),
    );

    final icon = find.byWidgetPredicate(
        (w) => w is UiIcon && identical(w.icon, UiIcons.info));
    await tester.tap(icon);
    await tester.pump();
    expect(find.text(_hint), findsOneWidget);

    await tester.tap(icon);
    await tester.pump();
    expect(find.text(_hint), findsNothing);
  });
}
