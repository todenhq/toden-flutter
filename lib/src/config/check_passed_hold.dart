import 'dart:async';

import 'package:flutter/foundation.dart';

// ─── A passed check holds its tick before the flow moves on ─────────────────
//
// "Checking your {document}" and "Checking your selfie" used to cut straight
// to the next step the moment the server said yes, so the person never saw
// that the check had passed. Now the loader turns into the tick a taken selfie
// shows (widgets/check_passed_mark.dart), the tick stays for the hold below,
// and only then does the flow move on. The hold is the same under reduced
// motion (the tick fades in rather than popping), so the person still sees
// it. A failed check never comes here: it keeps the review, as before.
// Mirrors the web SDK's hooks/useCheckPassedHold.ts and React Native's
// lib/check-passed-hold.ts.

/// How long the tick stays: a pause long enough for the person to take in
/// that the check passed before the flow moves on (user, 2026-12-11: 800ms
/// went by before anyone could read it).
const Duration kCheckPassedHold = Duration(milliseconds: 1600);

/// The tick and its hold for one checking screen. The screen reads [passed]
/// to draw the tick, [over] once the hold has run, and cancels it on dispose.
class CheckPassedHold {
  CheckPassedHold({this.duration = kCheckPassedHold});

  final Duration duration;
  Timer? _timer;
  bool _passed = false;
  bool _over = false;

  /// True while the tick is on screen.
  bool get passed => _passed;

  /// True once the hold has run and the flow has been told to move on.
  bool get over => _over;

  /// Shows the tick, then runs [next] after the hold. A hold already running
  /// is left alone, so a screen may call this on every build.
  void start(VoidCallback next) {
    if (_timer != null) return;
    _passed = true;
    _over = false;
    _timer = Timer(duration, () {
      _timer = null;
      _passed = false;
      _over = true;
      next();
    });
  }

  /// A step that goes away in the middle of the hold does not move on.
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  /// Back to before any check passed (a retake).
  void reset() {
    cancel();
    _passed = false;
    _over = false;
  }
}
