import 'contact_engine_model.dart';
import 'resend_countdown.dart';

// ─── Why Core would not send a code, in words the person can act on ─────────
//
// Core refuses a send with 429 (`send_rate_limited`, or
// `session_verification_limit` for a caller that asks for it) and a `reason`;
// with a known wait it adds `retryAfterSeconds` to the body and a
// `Retry-After` header. "Too many codes requested" blamed the person for
// limits they did not hit (owner, 2026-12-10), so each reason gets its own
// words, in this order: a session limit, a limit of the organisation or the
// network, a known wait (a live countdown), the number's own limit, and
// anything else. The words that name "this number" are for the phone step
// only. Pure; mirrors the web and React Native SDKs'
// lib/contact-rate-limit.ts, pinned by `rateLimits` and `waitPhrases` in
// test/contact_engine_vectors.json.

const String kSessionCodeLimitKey = 'contact.error.sessionCodeLimit';
const String kLimitedTryLaterKey = 'contact.error.limitedTryLater';
const String kDestinationLimitKey = 'contact.error.destinationLimit';
const String kRateLimitedKey = 'contact.error.rateLimited';

const Set<String> _sessionReasons = {
  'session_number_limit',
  'session_dispatch_limit',
  'session_reverification_limit',
};
const Set<String> _tryLaterReasons = {
  'org_limit',
  'ip_limit',
  'range_limit',
  'budget_exhausted',
  'managed_org_limit',
};
const Set<String> _rateLimitCodes = {
  'send_rate_limited',
  'session_verification_limit',
};

/// The longest wait the SDK counts down; a longer or unreadable one reads as
/// no known wait.
const int kMaxRateLimitWaitSeconds = 3600;

/// Whether a refusal is one of Core's send limits (429).
bool isRateLimitCode(String? code) => _rateLimitCodes.contains(code);

final RegExp _digits = RegExp(r'^\d+$');

int? _waitIn(Object? value) {
  final n = value is String && _digits.hasMatch(value.trim())
      ? int.tryParse(value.trim())
      : value;
  return n is int && n >= 1 && n <= kMaxRateLimitWaitSeconds ? n : null;
}

/// The known wait in seconds: the body's `retryAfterSeconds` first, then
/// `Retry-After`.
int? rateLimitWaitSeconds(Map<String, dynamic>? body, String? retryAfter) =>
    _waitIn(body?['retryAfterSeconds']) ?? _waitIn(retryAfter);

/// The words for a send limit, and the seconds to count down (null: none).
typedef RateLimitCopy = ({String key, int? waitSeconds});

/// The words for a send limit, and the countdown when Core named a wait for
/// this number. [phone]: the phone step (the words may name "this number").
RateLimitCopy rateLimitCopy(String? reason, int? waitSeconds,
    {required bool phone}) {
  // Core could not read its limits: an outage, not the person's doing, and
  // no wait to count.
  if (reason == 'limits_unavailable') {
    return (key: 'contact.error.generic', waitSeconds: null);
  }
  if (_sessionReasons.contains(reason)) {
    return (key: kSessionCodeLimitKey, waitSeconds: null);
  }
  if (_tryLaterReasons.contains(reason)) {
    return (key: kLimitedTryLaterKey, waitSeconds: null);
  }
  if (waitSeconds != null) {
    return phone
        ? (key: waitPhrase(waitSeconds).key, waitSeconds: waitSeconds)
        : (key: kLimitedTryLaterKey, waitSeconds: null);
  }
  if (reason == 'destination_limit') {
    return (
      key: phone ? kDestinationLimitKey : kLimitedTryLaterKey,
      waitSeconds: null
    );
  }
  return (key: kRateLimitedKey, waitSeconds: null);
}

/// "30 seconds" or "2 minutes": seconds under a minute, else whole minutes
/// rounded up.
({String key, int count}) waitPhrase(int seconds) {
  if (seconds < 60) {
    return (
      key: seconds == 1
          ? 'contact.error.waitSecond'
          : 'contact.error.waitSeconds',
      count: seconds
    );
  }
  final minutes = (seconds / 60).ceil();
  return (
    key:
        minutes == 1 ? 'contact.error.waitMinute' : 'contact.error.waitMinutes',
    count: minutes
  );
}

/// The error as it reads at [nowMs]: a known wait counts down in its words,
/// and the error is gone once it is over.
({EngineError? error, int? waitSeconds, int? count}) errorNow(
    EngineError? error, int nowMs) {
  final until = error?.waitUntilMs;
  if (error == null || until == null) {
    return (error: error, waitSeconds: null, count: null);
  }
  final left = countdownSeconds(until - nowMs < 0 ? 0 : until - nowMs);
  if (left <= 0) return (error: null, waitSeconds: null, count: null);
  final phrase = waitPhrase(left);
  return (
    error: EngineError.waiting(phrase.key, until),
    waitSeconds: left,
    count: phrase.count
  );
}
