import 'contact_engine_answer.dart';
import 'contact_engine_model.dart';
import 'contact_engine_rules.dart';
import 'contact_rate_limit.dart';
import 'resend_countdown.dart';

// ─── Phone code engine: what the screen shows ────────────────────────────────
//
// engineView reads the reducer's state at a moment (`nowMs`, the local clock)
// and answers what the code panel renders: the delivery status line, the
// resend control, the primary action and whether the field takes typing. The
// fields are exactly the `expect` objects of test/contact_engine_vectors.json,
// mirrored by the web and React Native SDKs (lib/contact-engine-view.ts).

enum ResendState { none, legacy, hidden, busy, countdown, retryWait, ready }

enum ResendTap { none, legacySend, resend, resendSameId }

enum PrimaryAction { send, verify, sendNew, resendNew }

enum CodeFieldState { none, disabled, enabled }

/// The resend states in which a resend can still happen.
const Set<ResendState> kResendOffered = {
  ResendState.ready,
  ResendState.countdown,
  ResendState.retryWait,
  ResendState.busy,
};

class EngineView {
  final EngineMode mode;
  final String? challengeId;

  /// `sms`, `whatsapp`, or `requested` (show the channel the person picked).
  final String channel;

  /// Core sent this WhatsApp code again by SMS by itself: no "Text me
  /// instead", and one more line under the code.
  final bool smsFallback;

  /// "Text me instead" may show: not after Core texted the code by itself,
  /// and in engine mode only while Core still allows another code for this
  /// challenge (a switch is a resend).
  final bool textInsteadOpen;
  final DeliveryStatus? delivery;

  /// The status line: only what the person must know (a code Core texted
  /// instead, a failure, one that may still arrive, an expired code). Null on
  /// the happy path (owner, 2026-12-10).
  final String? statusKey;

  /// The code's expiry (Core's clock) has passed: the line says so and
  /// Resend is open.
  final bool expired;
  final ResendState resend;
  final int? resendSeconds;
  final String? resendNoteKey;
  final ResendTap resendTap;
  final String? errorKey;

  /// Seconds left of a send limit's known wait: Send and the WhatsApp choice
  /// wait for it. Null without one.
  final int? errorWaitSeconds;
  final PrimaryAction primary;
  final CodeFieldState codeField;
  final String? expiresAt;
  final int? codeLength;

  const EngineView({
    required this.mode,
    required this.challengeId,
    required this.channel,
    this.smsFallback = false,
    this.textInsteadOpen = true,
    required this.delivery,
    required this.statusKey,
    this.expired = false,
    required this.resend,
    required this.resendSeconds,
    required this.resendNoteKey,
    required this.resendTap,
    required this.errorKey,
    this.errorWaitSeconds,
    required this.primary,
    required this.codeField,
    required this.expiresAt,
    required this.codeLength,
  });

  bool get isEngine => mode == EngineMode.engine;

  /// The "Send by {channel} instead" link may send: it waits while Resend
  /// does (Core would only replay it sooner), so taps cannot buy sends or
  /// polls, and stays open when resend is hidden, as on web and RN.
  bool get otherChannelOpen =>
      resend != ResendState.busy &&
      resend != ResendState.countdown &&
      resend != ResendState.retryWait;

  /// The resend control is waiting (a countdown or a local wait).
  bool get resendWaiting =>
      resend == ResendState.countdown || resend == ResendState.retryWait;
}

/// How long until the code on screen expires, by Core's clock (the offset
/// the countdown uses), or null when no expiry applies (legacy mode, no
/// code, a code that is gone, or no `expiresAt`). The step shows no expiry
/// timer, only the resend countdown; at zero one line says it has expired.
int? msUntilExpiry(EngineState s, int nowMs) {
  if (!s.isEngine || s.challengeId == null || s.block == EngineBlock.gone) {
    return null;
  }
  final at = parseIsoMs(s.expiresAt);
  return at == null ? null : at - (nowMs + s.offsetMs);
}

EngineView engineView(EngineState s, {required int nowMs}) {
  final untilExpiry = msUntilExpiry(s, nowMs);
  final expired = untilExpiry != null && untilExpiry <= 0;
  final hasChallenge = s.challengeId != null;
  final gone = s.block == EngineBlock.gone;
  final stored = s.delivery;
  final shown = !s.isEngine || stored == null || gone
      ? null
      : (stored.status == DeliveryStatus.pending && s.pollStopped
          ? DeliveryStatus.unknown
          : stored.status);

  var seconds = 0;
  ResendState resend;
  if (!hasChallenge) {
    resend = ResendState.none;
  } else if (!s.isEngine) {
    resend = ResendState.legacy;
  } else if (s.block != null || (stored?.noMoreCodes ?? false)) {
    resend = ResendState.hidden;
  } else if (s.inProgress || s.retryPending) {
    resend = ResendState.busy;
  } else {
    final at = stored?.resendAt;
    final countdown = at == null
        ? 0
        : remainingMs(
            at, nowMs, s.offsetMs, s.capAtMs ?? nowMs + kResendCooldownCapMs);
    final retryUntil = s.retryUntilMs;
    final retry =
        retryUntil == null || retryUntil <= nowMs ? 0 : retryUntil - nowMs;
    final wait = countdown >= retry ? countdown : retry;
    seconds = countdownSeconds(wait);
    resend = wait <= 0
        ? ResendState.ready
        : (countdown >= retry ? ResendState.countdown : ResendState.retryWait);
    // An expired code opens Resend at once: there is nothing left to wait for.
    if (expired && resend == ResendState.countdown) {
      resend = ResendState.ready;
      seconds = 0;
    }
  }

  final PrimaryAction primary;
  if (!hasChallenge) {
    primary = PrimaryAction.send;
  } else if (!s.isEngine) {
    primary = PrimaryAction.verify;
  } else if (s.needsFreshSend) {
    primary = PrimaryAction.sendNew;
  } else if (s.usedUp) {
    primary = kResendOffered.contains(resend)
        ? PrimaryAction.resendNew
        : PrimaryAction.sendNew;
  } else if (expired && resend == ResendState.hidden) {
    // Expired with no resend left: the primary sends a new code.
    primary = PrimaryAction.sendNew;
  } else if (stored?.status == DeliveryStatus.failed &&
      resend == ResendState.hidden) {
    primary = PrimaryAction.sendNew;
  } else {
    primary = PrimaryAction.verify;
  }

  final codeField = !hasChallenge
      ? CodeFieldState.none
      : (primary == PrimaryAction.sendNew || primary == PrimaryAction.resendNew
          ? CodeFieldState.disabled
          : CodeFieldState.enabled);
  final hidden = resend == ResendState.hidden;
  final waiting =
      resend == ResendState.countdown || resend == ResendState.retryWait;

  final shownError = errorNow(s.error, nowMs);
  return EngineView(
    mode: s.mode,
    challengeId: s.challengeId,
    channel: s.isEngine
        ? channelFromServer(s.serverChannel) ?? 'requested'
        : 'requested',
    smsFallback: s.isEngine && s.smsFallback,
    textInsteadOpen: !s.isEngine || (!s.smsFallback && !hidden),
    delivery: shown,
    statusKey: expired
        ? 'contact.delivery.expired'
        : (shown == null ? null : _statusKey(s, shown, hidden, primary)),
    expired: expired,
    resend: resend,
    resendSeconds: waiting ? seconds : null,
    resendNoteKey: codeField != CodeFieldState.enabled || expired
        ? null
        : switch (s.block) {
            EngineBlock.limit => 'contact.delivery.resendLimit',
            EngineBlock.paused => 'contact.delivery.resendPaused',
            _ => null,
          },
    resendTap: !hasChallenge
        ? ResendTap.none
        : !s.isEngine
            ? ResendTap.legacySend
            : resend != ResendState.ready
                ? ResendTap.none
                : (keptRequestId(s, nowMs) != null
                    ? ResendTap.resendSameId
                    : ResendTap.resend),
    errorKey: shownError.error?.key,
    errorWaitSeconds: shownError.waitSeconds,
    primary: primary,
    codeField: codeField,
    expiresAt: gone ? null : s.expiresAt,
    codeLength: s.codeLength,
  );
}

/// Core's `delivery.reason` values the SDK has its own words for; any other
/// reads as a plain failure.
const Map<String, String> kFailedDeliveryReasons = {
  'sms_fallback_refused': 'failedFallbackRefused',
};

/// The status line names the way on that is on screen: no resend, or a
/// "Send a new code" primary in place of Resend (M5R2-01). `unknown` never
/// says the code failed: during Core's grace period after a refused
/// fallback, and once the SDK stops asking, the code may still arrive and
/// still verifies (and a WhatsApp code is named). Only a used-up code, whose
/// field is locked, keeps "send a new code".
String? _statusKey(
    EngineState s, DeliveryStatus shown, bool hidden, PrimaryAction primary) {
  // Nothing on the happy path; a code Core texted instead of WhatsApp is said.
  if (shown != DeliveryStatus.failed && shown != DeliveryStatus.unknown) {
    return s.smsFallback ? 'contact.delivery.smsFallbackSent' : null;
  }
  final suffix = hidden
      ? 'NoResend'
      : (primary == PrimaryAction.resendNew ? 'SendNew' : '');
  if (shown == DeliveryStatus.failed) {
    final base = kFailedDeliveryReasons[s.delivery?.reason] ?? 'failed';
    return 'contact.delivery.$base$suffix';
  }
  if (suffix == 'SendNew') return 'contact.delivery.unknownSendNew';
  final onWhatsapp =
      channelFromServer(s.serverChannel) == 'whatsapp' && !s.smsFallback;
  return 'contact.delivery.unknown${onWhatsapp ? 'Whatsapp' : ''}$suffix';
}

/// The code screen's other-channel link in engine mode: none after Core's
/// own SMS fallback, and no "Text me instead" (`sms`) once Core allows no
/// further code, since the switch is a resend. "Send by WhatsApp instead" is
/// a new send and stays. Without an engine view, what was offered.
String? otherChannelShown(String? offered, EngineView? view) {
  if (view == null || !view.isEngine) return offered;
  if (view.smsFallback) return null;
  return offered == 'sms' && !view.textInsteadOpen ? null : offered;
}
