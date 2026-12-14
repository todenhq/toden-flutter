import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/challenge_poller.dart';

// ─── Challenge status poller: a run of skips is bounded ──────────────────────
//
// A tick that skips (another request of the step is in flight) reschedules
// without counting, but only kMaxConsecutivePollSkips times in a row: the next
// skip counts as a used poll, so a request that never answers cannot keep the
// chain alive forever (round 5 decision 5, M5-SEC5-03). Any tick that is not a
// skip, and a restart, begins a new run. Same constant on web and React Native.

class _Timers implements PollTimers {
  int now = 0;
  int _seq = 0;
  final Map<int, (int, void Function())> _due = {};

  @override
  Object set(void Function() fire, Duration after) {
    final id = _seq++;
    _due[id] = (now + after.inMilliseconds, fire);
    return id;
  }

  @override
  void clear(Object handle) => _due.remove(handle);

  Future<void> runUntil(int until) async {
    while (true) {
      MapEntry<int, (int, void Function())>? next;
      for (final e in _due.entries) {
        if (e.value.$1 > until) continue;
        if (next == null || e.value.$1 < next.value.$1) next = e;
      }
      if (next == null) break;
      _due.remove(next.key);
      now = next.value.$1;
      next.value.$2();
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }
    now = until;
  }
}

void main() {
  test('the limit is 5 skips in a row', () {
    expect(kMaxConsecutivePollSkips, 5);
  });

  Future<(int, int?)> run(List<PollTick> script, {int maxPolls = 10}) async {
    final timers = _Timers();
    var calls = 0;
    int? exhaustedAt;
    ChallengePoller(
      timers: timers,
      maxPolls: maxPolls,
      onExhausted: () => exhaustedAt = timers.now,
      tick: () async => calls < script.length
          ? script[calls++]
          : (calls++, PollTick.stop).$2,
    ).start('code_1');
    await timers.runUntil(600000);
    return (calls, exhaustedAt);
  }

  test('five skips in a row count nothing, the sixth is a used poll', () async {
    // maxPolls 1: the first counted poll ends the chain, so the tick that
    // exhausts it is the sixth.
    final (calls, exhaustedAt) =
        await run(List.filled(20, PollTick.skip), maxPolls: 1);
    expect(calls, 6);
    expect(exhaustedAt, 6 * 3000);
  });

  test('a poll that skips behind a request that never answers is exhausted',
      () async {
    final (calls, exhaustedAt) = await run(List.filled(100, PollTick.skip));
    expect(exhaustedAt, 60 * 3000);
    expect(calls, 60);
  });

  test('five skips and a fetch start a new run, so the fetch is counted once',
      () async {
    final script = [
      ...List.filled(5, PollTick.skip),
      PollTick.keepPolling,
      ...List.filled(5, PollTick.skip),
      PollTick.stop,
    ];
    final (calls, exhaustedAt) = await run(script, maxPolls: 2);
    expect(calls, 12);
    expect(exhaustedAt, isNull);
  });

  test('a restart begins a new run of skips', () async {
    final timers = _Timers();
    var calls = 0;
    var exhausted = false;
    final poller = ChallengePoller(
      timers: timers,
      maxPolls: 1,
      onExhausted: () => exhausted = true,
      tick: () async {
        calls++;
        return PollTick.skip;
      },
    )..start('code_1');
    await timers.runUntil(5 * 3000);
    expect(calls, 5);
    poller.start('code_1');
    await timers.runUntil(5 * 3000 + 5 * 3000);
    expect(calls, 10);
    expect(exhausted, isFalse);
    await timers.runUntil(5 * 3000 + 6 * 3000);
    expect(exhausted, isTrue);
  });
}
