import 'dart:async';

import 'package:flutter/services.dart';

// ─── Capture tuning for flash liveness ────────────────────────────────────────
//
// Steadies the camera and the screen while a flash sequence runs, then puts
// both back. See CaptureTuning.swift for why each piece matters; in short, the
// camera's automatic white balance is designed to cancel exactly the colour
// cast the check measures, and the screen is the light source it measures by.
//
// Everything here is BEST-EFFORT. Tuning that fails leaves a weaker signal —
// more flashes scored inconclusive — never a failed verification. A user must
// not be blocked because their device wouldn't hold a white-balance lock.

const MethodChannel _channel = MethodChannel('kyc_sdk_flutter/capture_tuning');

/// How long the screen and sensor need after the change before samples mean
/// anything. Brightness ramps are not instant and a locked exposure takes a
/// moment to settle; sampling through either would fold our own adjustment into
/// the baseline.
const Duration kTuningSettleDelay = Duration(milliseconds: 350);

/// How long the flash waits for the screen or the camera to answer. An iPhone
/// (2026-12-21) sometimes never answered a camera lock, and a flash that
/// waited for it never started: the screen stayed dark for good. Past this the
/// flash goes ahead untuned, and the late answer is undone when it lands.
const Duration kTuningAnswerWait = Duration(milliseconds: 600);

/// Full brightness — the whole point is maximum emitted light.
const double kFlashBrightness = 1.0;

/// A tuning step under way: whether it has answered yet, so a late answer can
/// be undone exactly once.
class _Step {
  _Step(Future<void> Function() run) {
    done = _quietly(run).whenComplete(() => landed = true);
  }

  late final Future<void> done;
  bool landed = false;
}

/// Runs [run], swallowing any failure: tuning is best-effort.
Future<void> _quietly(Future<void> Function() run) async {
  try {
    await run();
  } catch (_) {}
}

/// Waits for [step] at most [kTuningAnswerWait].
Future<void> _within(Future<void> step) =>
    step.timeout(kTuningAnswerWait, onTimeout: () {});

_Step? _screen;
_Step? _exposure;

/// Locks the capture and raises the screen for a flash sequence.
///
/// Platform reach differs, deliberately:
///  • iOS — screen brightness AND white-balance/exposure lock, natively.
///  • Android — screen brightness (the activity window's own, see
///    ScreenBrightness.kt) and exposure lock via [lockExposure] (the camera
///    plugin's cross-platform API). Its white balance lives inside the camera
///    plugin's own Camera2 session, which a separate plugin cannot reach; that
///    is a follow-up, and flash still works there, with a weaker signal in
///    bright ambient light.
///
/// The screen is shared with the bright-screen liveness
/// (screen_brightness.dart); the native side counts holders, so restoring
/// after a flash never dims a screen the liveness step is still holding lit.
///
/// Waits at most [kTuningAnswerWait] for each answer, so a camera that never
/// answers cannot keep the flash from starting.
///
/// [lockExposure] is injected rather than imported so this stays free of the
/// camera provider (and testable without a camera).
Future<void> beginFlashTuning({
  Future<void> Function()? lockExposure,
  double brightness = kFlashBrightness,
}) async {
  final screen = _Step(() =>
      _channel.invokeMethod<void>('beginFlash', {'brightness': brightness}));
  _screen = screen;
  await _within(screen.done);
  if (lockExposure != null) {
    final exposure = _Step(lockExposure);
    _exposure = exposure;
    await _within(exposure.done);
  }
  await Future<void>.delayed(kTuningSettleDelay);
}

/// Restores brightness and returns the camera to automatic.
///
/// Idempotent and never throws: call it from a `finally`. Leaving a user's
/// screen pinned at full brightness is a real cost they didn't agree to, so
/// this must run even when the sequence was abandoned or threw.
///
/// Never waits past [kTuningAnswerWait] for an answer either. A raise or a lock
/// that had not answered when the flash went ahead is undone once it lands, so
/// it cannot outlive the flash, and only then: the native side counts holders,
/// and a second restore would dim a screen the liveness step still holds lit.
Future<void> endFlashTuning({Future<void> Function()? unlockExposure}) async {
  final screen = _screen;
  final exposure = _exposure;
  _screen = null;
  _exposure = null;
  if (screen == null || screen.landed) {
    await _within(_quietly(() => _channel.invokeMethod<void>('restore')));
  } else {
    unawaited(screen.done
        .then((_) => _quietly(() => _channel.invokeMethod<void>('restore'))));
  }
  if (unlockExposure != null) {
    await _within(_quietly(unlockExposure));
    if (exposure != null && !exposure.landed) {
      unawaited(exposure.done.then((_) => _quietly(unlockExposure)));
    }
  }
}
