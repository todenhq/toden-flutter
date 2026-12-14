import 'dart:async';

import '../config/contact_engine_rules.dart';

// ─── Phone code engine: a send queued behind a check ─────────────────────────
//
// A send the engine itself asks for (a resend 404 `feature_unavailable` or
// 410) while a code check is out waits for that check and then runs once
// (design 1.2 "Checks and resends", point 3). It waits at most [maxWait],
// counted from the moment it was queued: after that it is dropped without a
// word (round 4 decision 3, SEC-14), so a check that stalls cannot fire a
// paid send long after the tap. The screen already shows the ready state the
// answer left ("Send a new code", or 4.5.0's Resend link), for the person to
// tap once the check has answered. Mirrored by the web and React Native
// drivers (lib/contact-engine-driver.ts).

class QueuedEngineSend {
  QueuedEngineSend(
      {this.maxWait = const Duration(milliseconds: kRetryBehindCheckMaxMs)});

  final Duration maxWait;
  String? _challengeId;
  Timer? _limit;

  /// Queues a send for [challengeId], replacing any queued one.
  void queue(String? challengeId) {
    clear();
    _challengeId = challengeId;
    _limit = Timer(maxWait, clear);
  }

  /// The challenge the queued send was for (null when none is queued or it
  /// was dropped), emptying the queue.
  String? take() {
    final challengeId = _challengeId;
    clear();
    return challengeId;
  }

  void clear() {
    _limit?.cancel();
    _limit = null;
    _challengeId = null;
  }
}
