import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/repeat_refusal.dart';
import 'package:toden_flutter/src/config/session_cancelled.dart';
import 'package:toden_flutter/src/config/session_declined.dart';
import 'package:toden_flutter/src/config/submit_recovery.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/services/verification_error_mapper.dart';

// A workflow can refuse a repeat for someone already verified on it (on by
// default in Live): /session/start and /verify answer 409 { error:
// 'already_verified' | 'verification_pending', message, verificationId,
// status }. Exactly parallel to a cancelled or declined session: one terminal
// screen, Close only, onError hears the code once with the verification id.

const _verifiedTitle = "You're already verified";
const _verifiedBody = "You've already completed this verification. There's nothing more to do.";
const _pendingTitle = "We're still checking your details";
const _pendingBody = "Your earlier verification is still being checked, so there's no need to start again.";
const _serverVerified = "You're already verified. There's nothing more to do.";
const _id = 'ver_123';

VerificationApiException _refused(
  String code, {
  String? message,
  String? verificationId = _id,
  String status = 'approved',
}) {
  final body = <String, dynamic>{
    'error': code,
    if (message != null) 'message': message,
    if (verificationId != null) 'verificationId': verificationId,
    'status': status,
  };
  return VerificationApiException(
    statusCode: 409,
    error: code,
    message: message,
    details: errorDetailsFrom(409, body),
  );
}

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

const _config = VerificationConfig(
  apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  country: 'NG',
  consentStep: false,
  emailVerification: EmailVerificationConfig(enabled: true),
);

const _server = ServerSdkConfig(status: ServerConfigStatus.ready);

ProviderContainer _container() {
  final c = ProviderContainer(overrides: [
    verificationConfigProvider.overrideWithValue(_config),
    verificationApiServiceProvider.overrideWithValue(_Api(null)),
    preloadedServerConfigProvider.overrideWithValue(_server),
    kYCNotifierProvider.overrideWith(VerificationNotifier.new),
  ]);
  addTearDown(c.dispose);
  return c;
}

Future<void> _settleStart(WidgetTester tester) async {
  // The session start reads the device id and metadata first: real async.
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }
}

Widget _flow(Object? start, List<VerificationError> errors, void Function() onClose) => ProviderScope(
      overrides: [
        verificationApiServiceProvider.overrideWithValue(_Api(start)),
        preloadedServerConfigProvider.overrideWithValue(_server),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: VerificationWidget(config: _config, onError: errors.add, onClose: onClose),
        ),
      ),
    );

void main() {
  group('reading the refusal', () {
    test('both codes, with the server message and the verification id', () {
      expect(
        repeatRefusalFrom(_refused(kAlreadyVerifiedCode, message: _serverVerified)),
        const RepeatRefusal(code: kAlreadyVerifiedCode, message: _serverVerified, verificationId: _id),
      );
      expect(
        repeatRefusalFrom(_refused(kVerificationPendingCode, status: 'in_review')),
        const RepeatRefusal(code: kVerificationPendingCode, verificationId: _id),
      );
      expect(errorDetailsFrom(409, {'verificationId': _id, 'status': 'processing'}),
          {'verificationId': _id, 'status': 'processing'});
    });

    test('a blank message, or the bare token, is no message; a missing id is null', () {
      expect(repeatRefusalFrom(_refused(kAlreadyVerifiedCode, message: '  '))!.message, isNull);
      expect(repeatRefusalFrom(_refused(kAlreadyVerifiedCode, message: kAlreadyVerifiedCode))!.message, isNull);
      expect(repeatRefusalFrom(_refused(kAlreadyVerifiedCode, verificationId: null))!.verificationId, isNull);
    });

    test('ignores every other failure, including a cancellation or decline', () {
      expect(repeatRefusalFrom(const VerificationApiException(statusCode: 409, error: kSessionCancelledCode)), isNull);
      expect(repeatRefusalFrom(const VerificationApiException(statusCode: 409, error: kSessionDeclinedCode)), isNull);
      expect(repeatRefusalFrom(const VerificationApiException(statusCode: 500, error: 'internal_error')), isNull);
      expect(repeatRefusalFrom(Exception('offline')), isNull);
      expect(repeatRefusalFrom(null), isNull);
    });
  });

  group('the words', () {
    test('the catalogue defaults, by code', () {
      final verified = repeatRefusalFrom(_refused(kAlreadyVerifiedCode))!;
      final pending = repeatRefusalFrom(_refused(kVerificationPendingCode))!;
      expect(repeatRefusalTitle(verified), _verifiedTitle);
      expect(repeatRefusalText(verified), _verifiedBody);
      expect(repeatRefusalTitle(pending), _pendingTitle);
      expect(repeatRefusalText(pending), _pendingBody);
    });

    test('the server message wins over the default body', () {
      expect(repeatRefusalText(repeatRefusalFrom(_refused(kAlreadyVerifiedCode, message: _serverVerified))!),
          _serverVerified);
    });

    test('no default carries an em dash', () {
      for (final copy in [_verifiedTitle, _verifiedBody, _pendingTitle, _pendingBody]) {
        expect(copy.contains('—'), isFalse);
      }
    });
  });

  group('every path', () {
    test('a session start refusal stops the flow', () {
      expect(sessionStartStopsFlow(_refused(kAlreadyVerifiedCode)), isTrue);
      expect(sessionStartStopsFlow(_refused(kVerificationPendingCode)), isTrue);
    });

    test('the submission maps to its own code with the verification id, never a retry or Go back', () {
      for (final code in [kAlreadyVerifiedCode, kVerificationPendingCode]) {
        final e = mapToVerificationError(_refused(code), context: ErrorContext.verify);
        expect(e.code, code);
        expect(e.verificationId, _id);
        expect(e.details?['verificationId'], _id);
        expect(e.message, contains('verif'));
        const order = [VerificationStep.consent, VerificationStep.liveness, VerificationStep.submitted];
        expect(recoveryStepFor(code, order), isNull);
      }
      expect(mapToVerificationError(_refused(kAlreadyVerifiedCode, message: _serverVerified),
              context: ErrorContext.verify)
          .message, _serverVerified);
    });

    test('the flow ends on the refusal, and a reset keeps it', () {
      final c = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      expect(notifier.endOnSessionRefusal(Exception('offline')), isFalse);
      expect(c.read(kYCNotifierProvider).repeatRefusal, isNull);

      expect(notifier.endOnSessionRefusal(_refused(kVerificationPendingCode)), isTrue);
      expect(c.read(kYCNotifierProvider).repeatRefusal!.code, kVerificationPendingCode);

      // A fresh start would only meet the same answer: kept.
      notifier.reset();
      expect(c.read(kYCNotifierProvider).repeatRefusal!.code, kVerificationPendingCode);
    });

    test('first end wins: a refusal is not reworded by a later one of any kind', () {
      final c = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.endOnSessionRefusal(_refused(kAlreadyVerifiedCode, message: _serverVerified));
      notifier.endOnSessionRefusal(_refused(kVerificationPendingCode));
      notifier.endOnSessionRefusal(const VerificationApiException(statusCode: 409, error: kSessionCancelledCode));
      notifier.endOnSessionRefusal(const VerificationApiException(statusCode: 409, error: kSessionDeclinedCode));
      final s = c.read(kYCNotifierProvider);
      expect(s.repeatRefusal,
          const RepeatRefusal(code: kAlreadyVerifiedCode, message: _serverVerified, verificationId: _id));
      expect(s.sessionCancelledMessage, isNull);
      expect(s.sessionDeclined, isNull);
    });

    test('first end wins: a cancelled or declined run is not reworded as a repeat', () {
      final cancelled = _container();
      cancelled.read(kYCNotifierProvider.notifier)
        ..endOnSessionRefusal(const VerificationApiException(statusCode: 409, error: kSessionCancelledCode))
        ..endOnSessionRefusal(_refused(kAlreadyVerifiedCode));
      expect(cancelled.read(kYCNotifierProvider).sessionCancelledMessage, isNotNull);
      expect(cancelled.read(kYCNotifierProvider).repeatRefusal, isNull);

      final declined = _container();
      declined.read(kYCNotifierProvider.notifier)
        ..endOnSessionRefusal(const VerificationApiException(statusCode: 409, error: kSessionDeclinedCode))
        ..endOnSessionRefusal(_refused(kVerificationPendingCode));
      expect(declined.read(kYCNotifierProvider).sessionDeclined, isNotNull);
      expect(declined.read(kYCNotifierProvider).repeatRefusal, isNull);
    });
  });

  testWidgets('an already-verified session start shows its screen and reports once', (tester) async {
    final errors = <VerificationError>[];
    var closed = 0;
    await tester.pumpWidget(_flow(_refused(kAlreadyVerifiedCode, message: _serverVerified), errors, () => closed++));
    await _settleStart(tester);

    expect(tester.takeException(), isNull);
    expect(find.text(_verifiedTitle), findsOneWidget);
    // The screen keeps the SDK's own words; the server's sentence goes to onError.
    expect(find.text(_verifiedBody), findsOneWidget);
    expect(find.text(_serverVerified), findsNothing);
    expect(errors.single.message, _serverVerified);
    expect(find.text('Close'), findsOneWidget);
    expect(find.textContaining('try again'), findsNothing);
    expect(errors.map((e) => e.code), [kAlreadyVerifiedCode]);
    expect(errors.single.verificationId, _id);

    await tester.tap(find.text('Close'));
    await tester.pump();
    expect(closed, 1);
    expect(errors, hasLength(1));
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a still-pending session start shows the neutral screen with the default words', (tester) async {
    final errors = <VerificationError>[];
    await tester.pumpWidget(_flow(_refused(kVerificationPendingCode, status: 'processing'), errors, () {}));
    await _settleStart(tester);

    expect(find.text(_pendingTitle), findsOneWidget);
    expect(find.text(_pendingBody), findsOneWidget);
    // Where the earlier verification is: received, being checked now, then the result.
    expect(find.text('Details received'), findsOneWidget);
    expect(find.text('Being checked'), findsOneWidget);
    expect(find.text("You'll hear back"), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);
    expect(errors.map((e) => e.code), [kVerificationPendingCode]);
    expect(errors.single.verificationId, _id);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a refused submission ends on the same screen and reports once', (tester) async {
    final errors = <VerificationError>[];
    await tester.pumpWidget(_flow(null, errors, () {}));
    await _settleStart(tester);
    // The flow is running on its first step.
    expect(find.text(_verifiedTitle), findsNothing);

    // What the submission's catch does with a /verify refusal
    // (screens/submitted_screen.dart): it returns, leaving the report to the
    // terminal screen.
    // The flow's own scope, which sits inside the widget: read from a step's text.
    final container = ProviderScope.containerOf(tester.element(find.byType(Text).first));
    final notifier = container.read(kYCNotifierProvider.notifier);
    expect(notifier.endOnSessionRefusal(_refused(kAlreadyVerifiedCode)), isTrue);
    await tester.pump();
    await tester.pump();

    expect(find.text(_verifiedTitle), findsOneWidget);
    expect(find.text(_verifiedBody), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);
    expect(errors.map((e) => e.code), [kAlreadyVerifiedCode]);
    expect(errors.single.verificationId, _id);

    // A second refusal (a late progress save) neither rewords nor re-reports.
    notifier.endOnSessionRefusal(_refused(kVerificationPendingCode));
    await tester.pump();
    await tester.pump();
    expect(find.text(_verifiedTitle), findsOneWidget);
    expect(errors, hasLength(1));
    await tester.pump(const Duration(seconds: 2));
  });
}
