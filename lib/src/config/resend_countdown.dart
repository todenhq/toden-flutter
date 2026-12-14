// ─── Resend countdown ────────────────────────────────────────────────────────
//
// The phone code engine names when the next code may be sent
// (`resendAvailableAt`, Core's clock). Device clocks skew, so the countdown is
// a hint: it is read against the server's `Date` header when one arrived
// (offset = Date - local receipt), and it never runs past 30 s after the
// answer that named the time, because Core never names a time further out
// than its own clock plus its 30 s cooldown. A device that is behind then
// shows an honest 0:30 rather than locking Resend past the code's life.
//
// Pure, mirrored by the web and React Native SDKs (lib/resend-countdown.ts);
// pinned by `countdown` and `retryAfter` in test/contact_engine_vectors.json.

/// Core's resend cooldown, the upper bound on any countdown from receipt.
const int kResendCooldownCapMs = 30000;

/// The wait when a `Retry-After` header is missing or not a plain number.
const int kDefaultRetryAfterSeconds = 5;

const _months = {
  'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6, //
  'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12,
};

final RegExp _imfFixdate = RegExp(
  r'^(Mon|Tue|Wed|Thu|Fri|Sat|Sun), (\d{2}) '
  r'(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) (\d{4}) '
  r'(\d{2}):(\d{2}):(\d{2}) GMT$',
);

/// An HTTP `Date` value (IMF-fixdate only) in epoch milliseconds, else null.
/// The weekday is not cross-checked. One hand-written parser in all three
/// SDKs rather than each platform's own, which disagree on edge forms.
int? parseHttpDate(String? raw) {
  final m = raw == null ? null : _imfFixdate.firstMatch(raw.trim());
  if (m == null) return null;
  return DateTime.utc(
    int.parse(m.group(4)!),
    _months[m.group(3)!]!,
    int.parse(m.group(2)!),
    int.parse(m.group(5)!),
    int.parse(m.group(6)!),
    int.parse(m.group(7)!),
  ).millisecondsSinceEpoch;
}

/// How far the server's clock is ahead of the device's, from one answer's
/// `Date` header and the local time it arrived. Null when unreadable.
int? offsetMsOf(String? date, int receivedAtMs) {
  final server = parseHttpDate(date);
  return server == null ? null : server - receivedAtMs;
}

/// An ISO-8601 instant in epoch milliseconds, else null.
int? parseIsoMs(String? raw) =>
    raw == null ? null : DateTime.tryParse(raw)?.millisecondsSinceEpoch;

/// Milliseconds until [resendAt] on the server's clock, bounded by [capAtMs]
/// on the local one; never negative. An unparseable time is 0 (ready): the
/// server's own 429 polices it.
int remainingMs(String resendAt, int nowMs, int offsetMs, int capAtMs) {
  final at = parseIsoMs(resendAt);
  if (at == null) return 0;
  final remaining = _min(at - (nowMs + offsetMs), capAtMs - nowMs);
  return remaining < 0 ? 0 : remaining;
}

int _min(int a, int b) => a < b ? a : b;

/// Whole seconds left, rounded up so 0:00 is never shown while waiting.
int countdownSeconds(int remainingMs) => (remainingMs / 1000).ceil();

/// `m:ss` (minutes unpadded) for a wait, else null.
String? countdownLabel(int seconds) {
  if (seconds <= 0) return null;
  final minutes = seconds ~/ 60;
  final rest = (seconds % 60).toString().padLeft(2, '0');
  return '$minutes:$rest';
}

final RegExp _digits = RegExp(r'^\d+$');

/// A `Retry-After` value in seconds: a plain non-negative integer clamped to
/// 1..60; anything else (the HTTP-date form included) is the default 5.
/// Digits too many for an int (security review L4) never throw: they are a
/// very long wait, so 60, as `Number()` reads them on web and RN.
int retryAfterSeconds(String? raw) {
  final value = raw?.trim();
  if (value == null || !_digits.hasMatch(value)) {
    return kDefaultRetryAfterSeconds;
  }
  final seconds = int.tryParse(value);
  if (seconds == null) return 60;
  return seconds < 1 ? 1 : (seconds > 60 ? 60 : seconds);
}
