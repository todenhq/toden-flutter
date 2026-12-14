import '../services/api_service.dart';
import 'contact_engine_answer.dart';
import 'contact_engine_refusals.dart';
import 'contact_engine_state.dart';
import 'contact_engine_view.dart';

// ─── Phone code engine: the resend answer ────────────────────────────────────
//
// `POST /contact/resend` answered (or did not). Split out of the reducer
// (contact_engine_state.dart) for the 200-line rule. The request id is kept
// only when Core did not answer, so a retry of the same tap is replayed by
// Core rather than sent twice; any answer from Core ends it, because Core
// replays a stored outcome for a reused id. Mirrored by the web and React
// Native SDKs (lib/contact-engine-resend.ts).

const int _gatewayWaitMs = 5000;

EngineStep resendAnswered(EngineState state, EngineAnswer answer, int attempt) {
  if (isNoCoreAnswer(answer)) return _noCoreAnswer(state, answer, attempt);
  var next = withOffset(state, answer.clock).copyWith(
    pendingRequestId: null,
    pendingRequestIdAt: null,
    retryPending: false,
    inProgress: false,
  );
  final body = answer.body;
  if (endsSession(body)) {
    return EngineStep(next,
        effect: EngineEffect.endSession, requestId: RequestIdCommand.clear);
  }
  final status = answer.status!;
  if (status >= 200 && status < 300 && hasDeliveryObject(body)) {
    final named = stringOf(body, 'challengeId');
    if (named != null && named != state.challengeId) {
      return EngineStep(next, requestId: RequestIdCommand.clear);
    }
    return _resent(next, body!, answer.clock.receivedAtMs);
  }
  return resendRefusal(next, answer);
}

/// A new code is on its way for this challenge: the field is emptied and,
/// when it can be typed into, focused.
EngineStep _resent(EngineState state, Map<String, dynamic> body, int received) {
  var next = storeDelivery(state, deliveryFrom(body)!, received).copyWith(
    block: null,
    retryUntilMs: null,
    error: null,
    codeEpoch: state.codeEpoch + 1,
    sendInProgressCount: 0,
  );
  final expiresAt = stringOf(body, 'expiresAt');
  if (expiresAt != null) next = next.copyWith(expiresAt: expiresAt);
  if (body['codeLength'] is int) {
    next = next.copyWith(codeLength: body['codeLength'] as int);
  }
  final channel = stringOf(body, 'deliveryChannel');
  if (channel != null) next = next.copyWith(serverChannel: channel);
  next = applyUnlock(next, resent: true);
  final focus =
      engineView(next, nowMs: received).codeField == CodeFieldState.enabled;
  return withPollRule(
    next,
    clearCode: true,
    effect: focus ? EngineEffect.focusCode : EngineEffect.none,
    requestId: RequestIdCommand.clear,
  );
}

/// No answer from Core: retry once after a second with the SAME id; after
/// that, say so and let the next tap reuse the id, for 60 s at most
/// (keptRequestId in contact_engine_rules.dart).
EngineStep _noCoreAnswer(EngineState state, EngineAnswer answer, int attempt) {
  if (attempt == 1) {
    return EngineStep(
      state.copyWith(retryPending: true, inProgress: false),
      effect: EngineEffect.retrySameRequest,
      requestId: RequestIdCommand.keep,
    );
  }
  // The tap is over: its id is kept for the next tap, from now.
  final next = state.copyWith(
      retryPending: false,
      inProgress: false,
      pendingRequestIdAt: answer.clock.receivedAtMs);
  if (answer.isTransport) {
    return EngineStep(
      next.copyWith(error: const EngineError.engine('contact.error.network')),
      requestId: RequestIdCommand.keep,
    );
  }
  return EngineStep(
    next.copyWith(
      error: const EngineError.engine('contact.error.generic'),
      retryUntilMs: answer.clock.receivedAtMs + _gatewayWaitMs,
    ),
    requestId: RequestIdCommand.keep,
  );
}
