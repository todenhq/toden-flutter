import '../services/api_service.dart';
import 'contact_engine_answer.dart';
import 'contact_engine_bearer.dart';
import 'contact_engine_model.dart';
import 'contact_engine_resend.dart';
import 'contact_engine_send_refusal.dart';
import 'contact_engine_rules.dart';
import 'contact_engine_view.dart';

export 'contact_engine_model.dart';
export 'contact_engine_rules.dart';
export 'contact_engine_send_refusal.dart' show legacySendKey;

// ─── Phone code engine: the reducer ──────────────────────────────────────────
//
// Turns each answer from Core's phone code engine (4.9.0) into the step's
// next state and the outputs the screen acts on. Engine mode is decided per
// send answer: a `delivery` object, or a sessionless code's bearer
// (contact_engine_bearer.dart), is engine mode for that challenge; anything
// else is legacy, 4.5.0's behaviour exactly. Pure; the contract is
// test/contact_engine_vectors.json, mirrored by the web and React Native
// SDKs. Resend rules: contact_engine_resend.dart; delivery and poll rules:
// contact_engine_rules.dart; screen rules: contact_engine_view.dart.

/// What a status request carries, so an answer from before the last resend
/// tap or send is dropped.
int engineGeneration(EngineState state) => state.generation;

EngineStep engineStep(EngineState state, EngineEvent event,
        {bool previewMode = false, bool emailStep = false}) =>
    switch (event) {
      SendAnswered(:final answer) =>
        _sendAnswered(state, answer, previewMode, emailStep),
      ResendStarted(:final requestId) => EngineStep(state.copyWith(
          pendingRequestId: requestId,
          pendingRequestIdAt: null,
          error: null,
          generation: state.generation + 1)),
      ResendAnswered(:final answer, :final attempt) =>
        resendAnswered(state, answer, attempt),
      StatusAnswered(:final answer, :final generation) =>
        _statusAnswered(state, answer, generation),
      PollExhausted() => EngineStep(
          state.copyWith(pollStopped: true, inProgress: false),
          poll: PollCommand.stop),
      // Core answered a check since any lost resend: its id is not reused.
      // An answer about an older code changes nothing (U12).
      CodeUsedUp(:final checkedEpoch) => state.isEngine &&
              state.challengeId != null &&
              (checkedEpoch == null || !isStaleCheck(state, checkedEpoch))
          ? dropKeptRequestId(state.copyWith(usedUp: true, newCodeSeen: false))
          : EngineStep(state),
      // No alert and no wait: the check that held the retry owns the alert.
      RetryDropped(:final atMs) => EngineStep(
          state.copyWith(retryPending: false, pendingRequestIdAt: atMs),
          requestId: RequestIdCommand.keep),
    };

EngineStep _sendAnswered(EngineState start, EngineAnswer answer,
    bool previewMode, bool emailStep) {
  var state = start.copyWith(generation: start.generation + 1);
  if (endsSession(answer.body)) {
    return EngineStep(state, effect: EngineEffect.endSession);
  }
  if (!answer.isTransport) state = withOffset(state, answer.clock);
  state = state.copyWith(inProgress: false);
  final body = answer.body;
  final sessionless = !previewMode && isSessionlessSendAnswer(answer);
  final engine = sessionless || (!previewMode && isEngineSendAnswer(answer));
  final challengeId = stringOf(body, 'challengeId');
  final received = answer.clock.receivedAtMs;
  final same = state.isEngine && challengeId == state.challengeId;
  if ((engine && same && !sessionless) || isSessionlessRepeat(state, answer)) {
    return _replay(state, body!, received);
  }
  if (engine) return _adopt(state, body!, received, sessionless);
  final status = answer.status;
  if (status != null && status >= 200 && status < 300 && challengeId != null) {
    return EngineStep(
      EngineState(
        challengeId: challengeId,
        expiresAt: stringOf(body, 'expiresAt'),
        codeLength:
            body!['codeLength'] is int ? body['codeLength'] as int : null,
        offsetMs: state.offsetMs,
        codeEpoch: state.codeEpoch + 1,
        generation: state.generation,
      ),
      clearCode: true,
      poll: PollCommand.stop,
    );
  }
  return EngineStep(
      state.copyWith(error: sendRefusalError(answer, emailStep)));
}

EngineStep _adopt(EngineState state, Map<String, dynamic> body, int received,
    bool sessionless) {
  final fresh = EngineState(
    mode: EngineMode.engine,
    challengeId: stringOf(body, 'challengeId'),
    expiresAt: stringOf(body, 'expiresAt'),
    codeLength: body['codeLength'] is int ? body['codeLength'] as int : null,
    serverChannel: stringOf(body, 'deliveryChannel'),
    offsetMs: state.offsetMs,
    codeEpoch: state.codeEpoch + 1,
    generation: state.generation,
  );
  return withPollRule(
      sessionless
          ? awaitingFirstRead(fresh)
          : storeDelivery(fresh, deliveryFrom(body)!, received),
      clearCode: true);
}

/// Core answered a fresh send with the challenge already on screen (its
/// 5-minute replay window): nothing new was sent, so nothing is cleared, and
/// the alert says what to do instead.
EngineStep _replay(EngineState state, Map<String, dynamic> body, int received) {
  // A sessionless repeat carries no delivery: the one on screen stands.
  final delivery = deliveryFrom(body);
  var next =
      delivery == null ? state : storeDelivery(state, delivery, received);
  final expiresAt = stringOf(body, 'expiresAt');
  if (expiresAt != null) next = next.copyWith(expiresAt: expiresAt);
  next = applyUnlock(next);
  final view = engineView(next, nowMs: received);
  final key = view.codeField == CodeFieldState.enabled &&
          next.delivery?.status != DeliveryStatus.failed
      ? 'contact.error.codeAlreadySent'
      : (kResendOffered.contains(view.resend)
          ? 'contact.error.resendInstead'
          : 'contact.error.sendNotYet');
  return withPollRule(next.copyWith(error: EngineError.engine(key)));
}

EngineStep _statusAnswered(
    EngineState state, EngineAnswer answer, int generation) {
  if (generation != state.generation) return EngineStep(state);
  if (answer.isTransport) return EngineStep(state.copyWith(inProgress: false));
  final body = answer.body;
  if (answer.status != 200) {
    return EngineStep(state.copyWith(pollStopped: true, inProgress: false),
        poll: PollCommand.stop);
  }
  if (stringOf(body, 'challengeId') != state.challengeId) {
    return EngineStep(state);
  }
  var next = withOffset(state, answer.clock).copyWith(inProgress: false);
  final delivery = deliveryFrom(body);
  if (delivery != null) {
    final sentBefore = next.delivery?.sendCount;
    next = noteSmsFallback(
        storeDelivery(next, delivery, answer.clock.receivedAtMs),
        body,
        sentBefore);
  }
  final expiresAt = stringOf(body, 'expiresAt');
  if (expiresAt != null) next = next.copyWith(expiresAt: expiresAt);
  next = applyUnlock(next);
  final open = pollRule(next) == PollCommand.start;
  // Core has told us where this challenge stands, lost resend included.
  final dropped = dropKeptRequestId(next);
  return EngineStep(dropped.state,
      requestId: dropped.requestId,
      poll: body!['verified'] != true && open
          ? PollCommand.keep
          : PollCommand.stop);
}
