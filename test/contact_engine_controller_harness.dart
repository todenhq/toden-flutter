import 'package:toden_flutter/src/screens/contact_engine_controller.dart';
import 'package:toden_flutter/src/services/api_service.dart';

// The engine controller over scripted hooks: each resend and status call is
// recorded and answered from a queue (null throws a network error), on a
// fixed clock. Shared by the controller tests.

final int engineNow = DateTime.utc(2026, 11, 17, 10).millisecondsSinceEpoch;

EngineAnswer engineHttp(int status, Map<String, dynamic>? body) =>
    EngineAnswer.http(
      status: status,
      body: body,
      clock: EngineClock(receivedAtMs: engineNow),
      error: status == 200
          ? null
          : VerificationApiException(
              statusCode: status, error: body?['error'] as String? ?? 'x'),
    );

Map<String, dynamic> engineBody(String status, {Object? resendAt}) => {
      'challengeId': 'chal_1',
      'verified': false,
      'expiresAt': '2026-11-17T10:10:00.000Z',
      'deliveryChannel': 'sms',
      'codeLength': 6,
      'delivery': {
        'status': status,
        'sendCount': 1,
        'resendAvailableAt': resendAt
      },
    };

class EngineHarness {
  EngineHarness({this.retryDelay = const Duration(seconds: 1)});

  final Duration retryDelay;
  final resends = <String>[];
  final statuses = <String>[];

  /// The bearer each status read carried, and what each resend added.
  final statusTokens = <String?>[];
  final resendExtras = <SessionlessResend?>[];
  final resendSwitches = <String?>[];
  final resendAnswers = <EngineAnswer?>[];
  final statusAnswers = <EngineAnswer?>[];
  final applied = <EngineCall>[];

  /// The local clock the controller reads, and the step's other requests.
  int clock = engineNow;
  bool inFlight = false;
  late final ContactEngineController controller = ContactEngineController(
    ContactEngineHooks(
      resend: (id, requestId, switchTo, sessionless) async {
        resends.add(requestId);
        resendExtras.add(sessionless);
        resendSwitches.add(switchTo);
        final answer = resendAnswers.removeAt(0);
        if (answer == null) {
          throw const VerificationApiException(
              statusCode: 0, error: 'network_error');
        }
        return answer;
      },
      status: (id, token) async {
        statuses.add(id);
        statusTokens.add(token);
        final answer = statusAnswers.isEmpty
            ? engineHttp(200, engineBody('pending'))
            : statusAnswers.removeAt(0);
        if (answer == null) {
          throw const VerificationApiException(
              statusCode: 0, error: 'network_error');
        }
        return answer;
      },
      requestInFlight: () => inFlight,
      endsSession: (_) => false,
      resendStarting: () {},
      apply: (step, view, call) => applied.add(call),
    ),
    now: () => clock,
    retryDelay: retryDelay,
  );
}
