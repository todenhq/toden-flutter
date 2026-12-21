import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/liveness/capture_tuning.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('kyc_sdk_flutter/capture_tuning');
  final calls = <MethodCall>[];

  void mockChannel({bool throws = false}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (throws) throw PlatformException(code: 'unsupported');
      return null;
    });
  }

  setUp(calls.clear);
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('raises the screen to full brightness before sampling', () async {
    mockChannel();
    await beginFlashTuning();
    expect(calls.single.method, 'beginFlash');
    expect(calls.single.arguments['brightness'], kFlashBrightness);
  });

  test('locks exposure alongside the native white-balance lock', () async {
    mockChannel();
    var locked = false;
    await beginFlashTuning(lockExposure: () async => locked = true);
    expect(locked, isTrue);
  });

  test('restores brightness and unlocks exposure', () async {
    mockChannel();
    var unlocked = false;
    await endFlashTuning(unlockExposure: () async => unlocked = true);
    expect(calls.single.method, 'restore');
    expect(unlocked, isTrue);
  });

  // Tuning is an enhancement, not a gate. A device that won't hold a lock
  // should produce a weaker signal (more flashes scored inconclusive), never a
  // failed verification — so nothing here may throw into the capture flow.
  test('a platform failure never propagates', () async {
    mockChannel(throws: true);
    await expectLater(beginFlashTuning(), completes);
    await expectLater(endFlashTuning(), completes);
  });

  test('an exposure-lock failure never propagates', () async {
    mockChannel();
    await expectLater(
      beginFlashTuning(lockExposure: () async => throw Exception('busy')),
      completes,
    );
    await expectLater(
      endFlashTuning(unlockExposure: () async => throw Exception('busy')),
      completes,
    );
  });

  test('restore still runs when the platform call fails', () async {
    mockChannel(throws: true);
    var unlocked = false;
    await endFlashTuning(unlockExposure: () async => unlocked = true);
    // The user's screen brightness is theirs; a failed native restore must not
    // skip the rest of the cleanup.
    expect(unlocked, isTrue);
  });

  // An iPhone (2026-12-21) sometimes never answered a camera lock, and the
  // flash, which waited for it, never started: the screen stayed dark.
  group('an answer that never comes', () {
    /// A channel whose `beginFlash` answers only when [gate] completes.
    void mockSlowChannel(Completer<void> gate) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'beginFlash') await gate.future;
        return null;
      });
    }

    test(
        'a camera lock that never answers does not keep the flash from starting',
        () async {
      mockChannel();
      final never = Completer<void>();
      final started = DateTime.now();
      await beginFlashTuning(lockExposure: () => never.future);
      expect(DateTime.now().difference(started),
          lessThan(const Duration(seconds: 2)));
      await endFlashTuning();
    });

    test(
        'a screen raise that never answers does not keep the flash from starting',
        () async {
      final never = Completer<void>();
      mockSlowChannel(never);
      final started = DateTime.now();
      await beginFlashTuning();
      expect(DateTime.now().difference(started),
          lessThan(const Duration(seconds: 2)));
      await endFlashTuning();
    });

    test('a late screen raise is restored once, after it lands, and not before',
        () async {
      final gate = Completer<void>();
      mockSlowChannel(gate);
      await beginFlashTuning();
      await endFlashTuning();
      expect(calls.where((c) => c.method == 'restore'), isEmpty);
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(calls.where((c) => c.method == 'restore').length, 1);
    });

    test('a late camera lock is undone when it lands', () async {
      mockChannel();
      final gate = Completer<void>();
      var unlocks = 0;
      await beginFlashTuning(lockExposure: () => gate.future);
      await endFlashTuning(unlockExposure: () async => unlocks += 1);
      expect(unlocks, 1);
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(unlocks, 2);
    });
  });
}
