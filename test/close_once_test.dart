import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/session_declined.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/verification_bottom_sheet.dart' show kFlowCloseKey;

// ─── The host's onClose, once per close ──────────────────────────────────────
//
// README: onClose is "called when the user closes the flow". Verification.show
// used to tell it up to three times for one close: the X (or a screen's own
// Close) told it, the pop that followed reached the sheet's PopScope, which
// told it again, and the route's Future told it a third time. Every way of
// closing now tells it exactly once, and the Future still completes.

class _Api extends VerificationApiService {
  _Api(this.start) : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

  final Object? start;

  @override
  Future<SessionStartResponse> startSession({
    String? externalUserId,
    String? workflowId,
    String? deviceRef,
    Map<String, dynamic>? device,
  }) async {
    if (start != null) throw start!;
    return const SessionStartResponse(sessionId: 'hs_test', resumed: false);
  }

  @override
  Future<void> saveProgress(String sessionId, Map<String, dynamic> progress) async {}
}

const _midFlow = VerificationConfig(
  apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  country: 'NG',
  consentStep: false,
  emailVerification: EmailVerificationConfig(enabled: true),
);

const _onConsent = VerificationConfig(
  apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  country: 'NG',
);

const _server = ServerSdkConfig(status: ServerConfigStatus.ready);

const _leave = Key('leave-confirm-leave');
const _stay = Key('leave-confirm-stay');

class _Host {
  int closes = 0;
  int completed = 0;
  late BuildContext context;
}

/// Opens the flow with Verification.show, as a host app does, and waits for
/// its first screen.
Future<_Host> _open(
  WidgetTester tester, {
  VerificationConfig config = _midFlow,
  Object? startRefusal,
}) async {
  final host = _Host();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      verificationApiServiceProvider.overrideWithValue(_Api(startRefusal)),
      preloadedServerConfigProvider.overrideWithValue(_server),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) {
          host.context = context;
          return Scaffold(
            body: TextButton(
              onPressed: () => Verification.show(
                context: context,
                config: config,
                onClose: () => host.closes++,
              ).then((_) => host.completed++),
              child: const Text('Open'),
            ),
          );
        },
      ),
    ),
  ));
  await tester.tap(find.text('Open'));
  await _settle(tester);
  expect(find.byType(VerificationBottomSheet), findsOneWidget);
  return host;
}

/// The session start reads the device id first: real async, then frames.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _expectClosedOnce(WidgetTester tester, _Host host) async {
  await _settle(tester);
  expect(find.byType(VerificationBottomSheet), findsNothing);
  expect(host.closes, 1, reason: 'the host hears one close');
  expect(host.completed, 1, reason: "Verification.show's Future completes");
  // Let the screens' own timers run out before the tree goes.
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  testWidgets('the header X, then Leave', (tester) async {
    final host = await _open(tester);
    await tester.tap(find.byKey(kFlowCloseKey));
    await _settle(tester);
    expect(find.text('Leave verification?'), findsOneWidget);
    await tester.tap(find.byKey(_leave));
    await _expectClosedOnce(tester, host);
  });

  testWidgets('Keep going tells the host nothing; a later Leave once', (tester) async {
    final host = await _open(tester);
    await tester.tap(find.byKey(kFlowCloseKey));
    await _settle(tester);
    await tester.tap(find.byKey(_stay));
    await _settle(tester);
    expect(find.byType(VerificationBottomSheet), findsOneWidget);
    expect(host.closes, 0);
    expect(host.completed, 0);
    await tester.tap(find.byKey(kFlowCloseKey));
    await _settle(tester);
    await tester.tap(find.byKey(_leave));
    await _expectClosedOnce(tester, host);
  });

  testWidgets('the header X where nothing is asked (the consent screen)', (tester) async {
    final host = await _open(tester, config: _onConsent);
    await tester.tap(find.byKey(kFlowCloseKey));
    await _settle(tester);
    expect(find.text('Leave verification?'), findsNothing);
    await _expectClosedOnce(tester, host);
  });

  testWidgets('the system back on the first step, then Leave', (tester) async {
    final host = await _open(tester);
    await tester.state<NavigatorState>(find.byType(Navigator).first).maybePop();
    await _settle(tester);
    expect(find.text('Leave verification?'), findsOneWidget);
    await tester.tap(find.byKey(_leave));
    await _expectClosedOnce(tester, host);
  });

  testWidgets('the drag down on the sheet, then Leave', (tester) async {
    final host = await _open(tester);
    await tester.drag(find.byKey(kFlowCloseKey), const Offset(0, 400));
    await _settle(tester);
    expect(find.text('Leave verification?'), findsOneWidget);
    await tester.tap(find.byKey(_leave));
    await _expectClosedOnce(tester, host);
  });

  testWidgets("a screen that ends the flow, by its own Close", (tester) async {
    final host = await _open(
      tester,
      startRefusal: const VerificationApiException(statusCode: 409, error: kSessionDeclinedCode),
    );
    expect(find.text('Close'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await _expectClosedOnce(tester, host);
  });

  testWidgets('the host taking the flow down itself', (tester) async {
    final host = await _open(tester);
    Navigator.of(host.context).pop();
    await _expectClosedOnce(tester, host);
  });
}
