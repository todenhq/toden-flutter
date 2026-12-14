import 'dart:async';

// ─── Phone code engine: the step's two timers ────────────────────────────────
//
// Split from contact_engine_controller.dart for the 200-line rule. A 1 s
// ticker runs only while the resend control or a send limit's known wait is
// counting down; each tick re-reads the clock (never decrements a counter).
// One more timer fires once when the code expires, so its line shows with
// nothing else ticking (the step shows no expiry timer, only the resend
// countdown; owner, 2026-12-10).

class ContactEngineTimers {
  ContactEngineTimers(this._update);

  /// Re-reads the state and redraws.
  final void Function() _update;
  Timer? _ticker;
  Timer? _expiry;

  /// [waiting]: something on screen counts down. [untilExpiryMs]: how long
  /// until the code expires, or null when no expiry applies.
  void sync({required bool waiting, required int? untilExpiryMs}) {
    if (waiting && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _update());
    } else if (!waiting) {
      _ticker?.cancel();
      _ticker = null;
    }
    _expiry?.cancel();
    _expiry = null;
    if (untilExpiryMs == null || untilExpiryMs <= 0) return;
    _expiry = Timer(Duration(milliseconds: untilExpiryMs + 50), () {
      _expiry = null;
      _update();
    });
  }

  void cancel() {
    _ticker?.cancel();
    _ticker = null;
    _expiry?.cancel();
    _expiry = null;
  }
}
