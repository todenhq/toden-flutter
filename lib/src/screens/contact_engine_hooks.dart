import '../config/contact_engine_state.dart';
import '../config/contact_engine_view.dart';
import '../services/api_service.dart';

// ─── Phone code engine: what the controller needs from the step ──────────────
//
// The calls and callbacks the screen hands ContactEngineController
// (contact_engine_controller.dart), split out for the 200-line rule.

/// What a sessionless code's resend adds (4.9.0): the bearer its send handed
/// out, and the length that send asked for, since Core reads a sessionless
/// code's settings from the body. Lives only for the one request.
class SessionlessResend {
  final String resendToken;
  final int? codeLength;
  const SessionlessResend(this.resendToken, this.codeLength);

  @override
  String toString() => 'SessionlessResend(codeLength: $codeLength)';
}

enum EngineCall { send, resend, status }

class ContactEngineHooks {
  /// `POST /contact/resend`; throws only when no HTTP answer arrived.
  /// [switchTo] `'sms'` is "Text me instead"; [sessionless] carries a
  /// sessionless code's bearer and length (null with a session).
  final Future<EngineAnswer> Function(String challengeId, String requestId,
      String? switchTo, SessionlessResend? sessionless) resend;

  /// `GET /contact/challenges/:id`; same answer rules. [challengeToken] is a
  /// sessionless code's bearer, for the `X-Toden-Challenge-Token` header.
  final Future<EngineAnswer> Function(
      String challengeId, String? challengeToken) status;

  /// A send or a check of the step is in flight: the poller skips a tick
  /// and the automatic retry waits.
  final bool Function() requestInFlight;

  /// The step's session-end helper; true when it ended the flow.
  final bool Function(Object error) endsSession;

  /// A resend tap is starting (the step clears its alert).
  final void Function() resendStarting;

  final void Function(EngineStep step, EngineView view, EngineCall call) apply;

  const ContactEngineHooks({
    required this.resend,
    required this.status,
    required this.requestInFlight,
    required this.endsSession,
    required this.resendStarting,
    required this.apply,
  });
}

