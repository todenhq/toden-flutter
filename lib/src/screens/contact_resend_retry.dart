import 'dart:async';

import '../config/contact_engine_rules.dart';

// ─── Phone code engine: the resend's one automatic retry ─────────────────────
//
// After Core did not answer a resend tap, the same request goes again once,
// [delay] later (design 1.2 "Checks and resends", point 2). A code check may
// be in flight then (the field stays live during a resend): the retry waits,
// looking again every [delay], and goes as soon as no check is out. Once it
// has waited kRetryBehindCheckMaxMs from the moment it was due and a check is
// still out, it is dropped instead, and the next tap reuses its request id
// under the 60 s rule (RetryDropped). Mirrored by the web and React Native
// drivers (lib/contact-engine-driver.ts).

class ResendRetry {
  ResendRetry({required this.delay, required this.checkInFlight});

  final Duration delay;

  /// A check (or a send) of the step is in flight.
  final bool Function() checkInFlight;

  Timer? _timer;

  /// Runs [send] when the retry is due and nothing is in flight, or [drop]
  /// when it has waited behind a check for too long. Replaces any retry
  /// already scheduled.
  void schedule({
    required void Function() send,
    required void Function() drop,
  }) {
    cancel();
    var waitedMs = 0;
    void due() {
      _timer = null;
      if (!checkInFlight()) return send();
      if (waitedMs >= kRetryBehindCheckMaxMs) return drop();
      waitedMs += delay.inMilliseconds;
      _timer = Timer(delay, due);
    }

    _timer = Timer(delay, due);
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }
}
