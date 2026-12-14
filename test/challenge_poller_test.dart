import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/challenge_poller.dart';

import 'contact_engine_fixtures.dart';

// ─── Challenge status poller ─────────────────────────────────────────────────
//
// The `poller.scenarios` vectors on a fake clock: chained ticks every 3 s, at
// most 10 counted, `skip` neither fetched nor counted, and the run token: a
// tick still fetching when the poller stops or restarts schedules nothing.

class _FakeTimers implements PollTimers {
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

  /// Runs every timer due up to [until], in time order, flushing microtasks.
  Future<void> runUntil(int until) async {
    while (true) {
      final next = _due.entries
          .where((e) => e.value.$1 <= until)
          .fold<MapEntry<int, (int, void Function())>?>(
              null,
              (best, e) =>
                  best == null || e.value.$1 < best.value.$1 ? e : best);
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

PollTick _tick(String raw) => switch (raw) {
      'continue' => PollTick.keepPolling,
      'stop' => PollTick.stop,
      _ => PollTick.skip,
    };

void main() {
  final poller = engineVectors['poller'] as Map<String, dynamic>;
  final interval = poller['intervalMs'] as int;
  final maxPolls = poller['maxPolls'] as int;

  test('the bounds are the shared ones', () {
    expect(
        ChallengePoller(tick: () async => PollTick.stop, onExhausted: () {})
            .intervalMs,
        interval);
    expect(
        ChallengePoller(tick: () async => PollTick.stop, onExhausted: () {})
            .maxPolls,
        maxPolls);
  });

  for (final scenario
      in (poller['scenarios'] as List).cast<Map<String, dynamic>>()) {
    test(scenario['name'], () async {
      final timers = _FakeTimers();
      final duration = scenario['fetchDurationMs'] as int? ?? 0;
      var ticks = (scenario['ticks'] as List).cast<String>().toList();
      final fetchedAt = <int>[];
      final exhaustedAt = <int>[];
      late ChallengePoller subject;
      subject = ChallengePoller(
        timers: timers,
        intervalMs: interval,
        maxPolls: maxPolls,
        onExhausted: () => exhaustedAt.add(timers.now),
        tick: () {
          final result = _tick(ticks.removeAt(0));
          if (result != PollTick.skip) fetchedAt.add(timers.now);
          if (duration == 0) return Future.value(result);
          final done = Completer<PollTick>();
          timers.set(
              () => done.complete(result), Duration(milliseconds: duration));
          return done.future;
        },
      );
      // One budget per code: a restart for the same code keeps the count.
      subject.start('code_1');
      for (final (key, act) in [
        ('unmountAtMs', subject.stop),
        ('stopAtMs', subject.stop),
        (
          'restartAtMs',
          () {
            ticks =
                (scenario['ticksAfterRestart'] as List).cast<String>().toList();
            subject.start(
                scenario['restartFor'] == 'newCode' ? 'code_2' : 'code_1');
          }
        ),
      ]) {
        final at = scenario[key] as int?;
        if (at == null) continue;
        await timers.runUntil(at);
        act();
      }
      await timers.runUntil(120000);
      expect(fetchedAt, scenario['fetchAtMs']);
      expect(exhaustedAt.isNotEmpty, scenario['exhausted']);
      if (scenario['exhaustedAtMs'] != null) {
        expect(exhaustedAt, scenario['exhaustedAtMs']);
      }
      expect(subject.running, isFalse);
    });
  }

  test('stop clears the pending timer', () async {
    final timers = _FakeTimers();
    var calls = 0;
    final subject = ChallengePoller(
      timers: timers,
      onExhausted: () {},
      tick: () async {
        calls++;
        return PollTick.keepPolling;
      },
    )..start('code_1');
    subject.stop();
    await timers.runUntil(60000);
    expect(calls, 0);
  });
}
