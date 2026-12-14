import 'dart:async';

// ─── Challenge status poller ─────────────────────────────────────────────────
//
// While a code's delivery is `pending` or `unknown`, the phone step asks
// `GET /contact/challenges/:id` how it went: every 3 s after the previous
// answer (chained timers, never an interval, so ticks never overlap), at most
// 10 times per budget key. The tick says whether to go on. A restart for the
// same key (a replayed send, a restart after a status answer) keeps the
// count, so taps cannot buy more polls; one with its budget spent fetches
// nothing and reports exhausted at once. Only another key resets it: a new
// code, or a 409 `send_in_progress` (pollBudgetKey in contact_engine_rules).
//
// A run token makes stop and restart safe while a tick is still fetching:
// start() and stop() each bump it, and a tick that resolves under another
// token does nothing (no count, no schedule, no onExhausted). So there is only
// ever one chain. Mirrored by the web and React Native SDKs
// (lib/challenge-poller.ts); pinned by `poller` in the shared vectors.

/// How many skips in a row reschedule without counting. The next skip counts
/// as a used poll, so a request that never answers cannot keep the chain
/// alive for ever (round 5 decision 5). Same value on web and React Native.
const int kMaxConsecutivePollSkips = 5;

/// What one tick decided.
enum PollTick {
  /// Counted; poll again unless the limit is reached.
  keepPolling,

  /// Done: a terminal status, a refusal, or a new challenge.
  stop,

  /// Another contact request is in flight: not fetched, and not counted
  /// until [kMaxConsecutivePollSkips] skips have run in a row.
  skip,
}

/// The timers the poller schedules on; injected so tests drive a fake clock.
abstract class PollTimers {
  Object set(void Function() fire, Duration after);
  void clear(Object handle);
}

class _RealPollTimers implements PollTimers {
  const _RealPollTimers();

  @override
  Object set(void Function() fire, Duration after) => Timer(after, fire);

  @override
  void clear(Object handle) => (handle as Timer).cancel();
}

class ChallengePoller {
  ChallengePoller({
    required this.tick,
    required this.onExhausted,
    this.intervalMs = 3000,
    this.intervalFor,
    this.maxPolls = 10,
    PollTimers? timers,
  }) : _timers = timers ?? const _RealPollTimers();

  final Future<PollTick> Function() tick;
  final void Function() onExhausted;
  final int intervalMs;

  /// The wait before the next poll, given the polls already counted;
  /// [intervalMs] when null.
  final int Function(int polled)? intervalFor;
  final int maxPolls;
  final PollTimers _timers;

  int _run = 0;
  int _count = 0;
  int _skips = 0;
  String? _budget;
  bool _running = false;
  Object? _pending;

  bool get running => _running;

  /// (Re)starts for the budget key [budget] (pollBudgetKey): the first tick
  /// one interval from now (the answer that started it is fresh). The count
  /// resets only for a new key.
  void start(String budget) {
    _halt();
    _skips = 0;
    if (budget != _budget) _count = 0;
    _budget = budget;
    _running = true;
    if (_count < maxPolls) return _schedule(_run);
    final run = _run;
    _pending = _timers.set(() {
      _pending = null;
      if (run != _run) return;
      _running = false;
      onExhausted();
    }, Duration.zero);
  }

  void stop() {
    _halt();
    _running = false;
  }

  void _halt() {
    _run++;
    final pending = _pending;
    if (pending != null) _timers.clear(pending);
    _pending = null;
  }

  void _schedule(int run) {
    final wait = intervalFor?.call(_count) ?? intervalMs;
    _pending = _timers.set(() => _fire(run), Duration(milliseconds: wait));
  }

  Future<void> _fire(int run) async {
    _pending = null;
    if (run != _run) return;
    PollTick result;
    try {
      result = await tick();
    } catch (_) {
      result = PollTick.keepPolling;
    }
    if (run != _run) return;
    if (result == PollTick.skip && _skips < kMaxConsecutivePollSkips) {
      _skips++;
      return _schedule(run);
    }
    // Anything but a skip, and the skip past the limit, ends the run.
    _skips = 0;
    switch (result) {
      case PollTick.stop:
        _running = false;
      case PollTick.skip:
      case PollTick.keepPolling:
        _count++;
        if (_count < maxPolls) {
          _schedule(run);
        } else {
          _running = false;
          onExhausted();
        }
    }
  }
}
