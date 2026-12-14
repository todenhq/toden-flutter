import '../services/api_service.dart';
import 'contact_engine_answer.dart';
import 'contact_engine_model.dart';
import 'contact_engine_watch.dart';
import 'resend_countdown.dart';

// ─── Phone code engine: the shared rules ─────────────────────────────────────
//
// The rules every answer path of the reducer applies: storing a delivery
// (and the countdown's cap), the poll rule, the clock offset and the unlock of
// a used-up code. Split out of contact_engine_state.dart for the 200-line
// rule; mirrored by the web and React Native SDKs.

/// Start polling while the stored delivery is still open
/// (contact_engine_watch.dart deliveryOpen).
PollCommand pollRule(EngineState state) =>
    deliveryOpen(state) ? PollCommand.start : PollCommand.stop;

/// The poll rule, also re-arming a stopped poll when it starts.
EngineStep withPollRule(EngineState state,
    {bool clearCode = false,
    EngineEffect effect = EngineEffect.none,
    RequestIdCommand requestId = RequestIdCommand.none}) {
  final poll = pollRule(state);
  return EngineStep(
    poll == PollCommand.start ? state.copyWith(pollStopped: false) : state,
    poll: poll,
    clearCode: clearCode,
    effect: effect,
    requestId: requestId,
  );
}

/// The `Date` header moves the clock offset when it is readable.
EngineState withOffset(EngineState state, EngineClock clock) {
  final offset = offsetMsOf(clock.date, clock.receivedAtMs);
  return offset == null ? state : state.copyWith(offsetMs: offset);
}

/// Replaces the delivery. A newly named resend time caps the countdown at
/// 30 s from this answer; a repeat of the same time keeps the earlier cap, so
/// a poll does not push it out on every tick.
EngineState storeDelivery(
    EngineState state, EngineDelivery delivery, int receivedAtMs) {
  final at = delivery.resendAt;
  final same =
      at != null && state.delivery?.resendAt == at && state.capAtMs != null;
  return state.copyWith(
    delivery: delivery,
    capAtMs: at == null
        ? null
        : (same ? state.capAtMs : receivedAtMs + kResendCooldownCapMs),
    newCodeSeen: state.usedUp && delivery.status == DeliveryStatus.pending
        ? true
        : state.newCodeSeen,
  );
}

/// How long a request id kept after Core did not answer may be reused.
const int kKeptRequestIdMs = 60000;

/// How long the resend's automatic retry waits behind a check, from the
/// moment it was due, before it is dropped (RetryDropped).
const int kRetryBehindCheckMaxMs = 15000;

/// The status poll's budget key: one budget of 10 polls per code, and a
/// fresh one for each 409 `send_in_progress` on it (design 4.1).
String pollBudgetKey(EngineState state) =>
    '${state.challengeId}#${state.codeEpoch}#${state.sendInProgressCount}';

/// At most this many fresh poll budgets per code from 409 `send_in_progress`
/// (keys `...#1` to `...#3`, so at most 40 polls per code): Core's 409 names
/// no wait, so taps alone do not bound them (SEC-12).
const int kMaxSendInProgressBudgets = 3;

/// A check made for an older code than the one on screen: a resend landed
/// while it was out, so its answer is not about the current code.
bool isStaleCheck(EngineState state, int checkedEpoch) =>
    checkedEpoch < state.codeEpoch;

/// The id the next resend tap reuses, or null to mint one. Kept only for the
/// retry of a tap Core may not have seen: after 60 s, or once Core has since
/// answered for the challenge, a reused id would replay that old attempt as
/// if a new code had gone out.
String? keptRequestId(EngineState state, int nowMs) {
  final at = state.pendingRequestIdAt;
  if (at == null || nowMs - at >= kKeptRequestIdMs) return null;
  return state.pendingRequestId;
}

/// Core has answered for this challenge since the id was kept: drop it. An
/// id still in flight (its tap not yet resolved) stays.
EngineStep dropKeptRequestId(EngineState state) =>
    state.pendingRequestId == null || state.pendingRequestIdAt == null
        ? EngineStep(state)
        : EngineStep(
            state.copyWith(pendingRequestId: null, pendingRequestIdAt: null),
            requestId: RequestIdCommand.clear);

/// A used-up code unlocks only once an answer shows a NEWER code promoted
/// (`accepted` or `unknown`): Core resets the attempt budget then.
EngineState applyUnlock(EngineState state, {bool resent = false}) {
  final seen = resent || state.newCodeSeen;
  final status = state.delivery?.status;
  final promoted =
      status == DeliveryStatus.accepted || status == DeliveryStatus.unknown;
  if (state.usedUp && seen && promoted) {
    return state.copyWith(usedUp: false, newCodeSeen: false);
  }
  return state.copyWith(newCodeSeen: seen);
}

/// A status poll that shows Core texted a WhatsApp code by itself (its SMS
/// fallback): the poll names SMS, or one more code went out, since Core sends
/// every code after the first by SMS. Only WhatsApp to SMS: a sandbox answer
/// says `test`, never a reason to move the other way.
EngineState noteSmsFallback(
    EngineState state, Map<String, dynamic>? body, int? sentBefore) {
  if (state.serverChannel != 'whatsapp') return state;
  final sent = state.delivery?.sendCount;
  final moreSent = sent != null && sentBefore != null && sent > sentBefore;
  if (stringOf(body, 'deliveryChannel') != 'sms' && !moreSent) return state;
  return state.copyWith(serverChannel: 'sms', smsFallback: true);
}
