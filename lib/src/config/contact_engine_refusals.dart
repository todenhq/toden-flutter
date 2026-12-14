import '../services/api_service.dart';
import 'contact_engine_answer.dart';
import 'contact_engine_state.dart';
import 'contact_rate_limit.dart';
import 'resend_countdown.dart';

// ─── Phone code engine: resend refusals ──────────────────────────────────────
//
// Core's refusals of `POST /contact/resend`, each turned into the step's next
// state. Every row keeps the person a next action: verify a code that may
// still arrive, wait for the control, "Send a new code", or Back. The table
// is the shared contract (rows R3 to R23c in test/contact_engine_vectors.json),
// mirrored by the web and React Native SDKs (lib/contact-engine-refusals.ts).
// [state] already carries the resets every Core answer makes.

/// Local waits where Core sends no `Retry-After`.
const int kRateLimitedWaitMs = 30000;
const int kCatchAllWaitMs = 5000;

EngineStep resendRefusal(EngineState state, EngineAnswer answer) {
  final body = answer.body;
  final received = answer.clock.receivedAtMs;
  int waitFor(String? header) => received + retryAfterSeconds(header) * 1000;
  const clear = RequestIdCommand.clear;

  EngineStep gone(String key, {EngineEffect effect = EngineEffect.none}) =>
      EngineStep(
        state.copyWith(
          block: EngineBlock.gone,
          needsFreshSend: true,
          error: EngineError.engine(key),
        ),
        poll: PollCommand.stop,
        effect: effect,
        requestId: clear,
      );
  EngineStep keep(EngineState next) => EngineStep(next, requestId: clear);

  switch (errorCodeOf(body)) {
    case 'feature_unavailable':
      // The engine was switched off mid-challenge, or Core refused a
      // sessionless code's bearer: today's resend, in the same tap, and its
      // answer decides the mode.
      return EngineStep(
        state.copyWith(
          mode: EngineMode.legacy,
          sessionless: false,
          delivery: null,
          serverChannel: null,
          smsFallback: false,
          block: null,
          usedUp: false,
          newCodeSeen: false,
        ),
        effect: EngineEffect.fallbackSend,
        poll: PollCommand.stop,
        requestId: clear,
      );
    case 'challenge_not_found':
      return gone('contact.error.codeInvalid');
    case 'challenge_verified':
      return gone('contact.error.codeAlreadyUsed');
    case 'challenge_expired':
      return gone('contact.error.codeExpired', effect: EngineEffect.freshSend);
    case 'resend_too_soon':
      final at = stringOf(body, 'resendAvailableAt');
      var next = state;
      final delivery = state.delivery;
      if (at != null && parseIsoMs(at) != null && delivery != null) {
        next = storeDelivery(next, delivery.withResendAt(at), received);
      }
      // Always wait at least Retry-After locally: a device clock that is
      // ahead would otherwise flip straight back to a silent ready.
      return keep(
          next.copyWith(retryUntilMs: waitFor(answer.clock.retryAfter)));
    case 'resend_limit_reached':
      return keep(state.copyWith(block: EngineBlock.limit));
    case 'resend_paused':
      return keep(state.copyWith(block: EngineBlock.paused));
    case 'send_rate_limited' || 'session_verification_limit':
      final reason = stringOf(body, 'reason');
      // The organisation's daily budget does not come back today.
      if (reason == 'budget_exhausted') {
        return keep(state.copyWith(block: EngineBlock.paused));
      }
      // The limits could not be read: an outage, not the person's doing.
      if (reason == 'limits_unavailable') {
        return keep(state.copyWith(
          error: const EngineError.engine('contact.error.generic'),
          retryUntilMs: received + kRateLimitedWaitMs,
        ));
      }
      // Words for why (contact_rate_limit.dart). Resend counts Core's own
      // wait down when it named one, so the words name no time: one timer.
      final wait = rateLimitCopy(
              reason, rateLimitWaitSeconds(body, answer.clock.retryAfter),
              phone: true)
          .waitSeconds;
      return keep(state.copyWith(
        error: EngineError.engine(rateLimitCopy(reason, null, phone: true).key),
        retryUntilMs:
            received + (wait == null ? kRateLimitedWaitMs : wait * 1000),
      ));
    case 'send_in_progress':
      final pending = state.copyWith(
        delivery: state.delivery?.withStatus(DeliveryStatus.pending),
        newCodeSeen: state.usedUp ? true : state.newCodeSeen,
      );
      // The cap (SEC-12): no fresh budget past the last one for this code.
      // No poll starts, so nothing would clear a busy state: the line reads
      // unknown and Resend follows its cooldown again (R12j).
      if (state.sendInProgressCount >= kMaxSendInProgressBudgets) {
        return EngineStep(pending.copyWith(pollStopped: true),
            poll: PollCommand.stop, requestId: clear);
      }
      return EngineStep(
        pending.copyWith(
          inProgress: true,
          pollStopped: false,
          // A fresh poll budget, so a send still running at Core is followed.
          sendInProgressCount: state.sendInProgressCount + 1,
        ),
        poll: PollCommand.start,
        requestId: clear,
      );
    case 'invalid_destination'
        when kEngineDestinationReasons.containsKey(stringOf(body, 'reason')):
      return keep(state.copyWith(
        block: EngineBlock.destination,
        error: EngineError.engine(
          kEngineDestinationReasons[stringOf(body, 'reason')]!,
          stringOf(body, 'message'),
        ),
      ));
    case 'send_failed':
      final delivery = deliveryFrom(body);
      final next =
          (delivery == null ? state : storeDelivery(state, delivery, received))
              .copyWith(
                  error: const EngineError.engine('contact.error.sendFailed'));
      return delivery == null
          ? keep(next)
          : withPollRule(next, requestId: clear);
    case 'engine_unavailable':
      return keep(state.copyWith(
        retryUntilMs: waitFor(answer.clock.retryAfter),
        error: EngineError.engine(
            'contact.error.engineUnavailable', stringOf(body, 'message')),
      ));
    default:
      return keep(state.copyWith(
        error: const EngineError.engine('contact.error.generic'),
        retryUntilMs: received + kCatchAllWaitMs,
      ));
  }
}
