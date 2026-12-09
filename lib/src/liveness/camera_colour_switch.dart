import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'camera_colour.dart';

// ─── The platform's off switch for the camera colour check ───────────────────
//
// The colour check (camera_colour.dart) refuses a camera feed with no colour
// before the liveness and before a document photo. A false refusal would
// block honest applicants, so the platform can turn it off per organisation
// (2026-12-09). Core then serves `cameraColourCheck: false` on the workflow
// config (GET /workflows/:id `config`, POST /session/start `configSnapshot`)
// and on GET /config; while the check is on the key is absent (`true` also
// reads as on). Any one source that says false turns it off for the flow.
//
// It is a platform safety switch, not an integrator option: it is NOT a
// VerificationConfig field (a host could set that), only this per-flow
// provider, written by the served sources alone.

/// Whether one served `cameraColourCheck` value leaves the check on: only a
/// real `false` turns it off; absent, `true` or anything else leaves it on.
bool cameraColourCheckServed(Object? raw) => raw != false;

/// Whether the camera colour check runs on this flow. Starts from the
/// workflow resolution's served value (verificationFlowOverrides) and is only
/// ever turned off afterwards, by GET /config or the session start
/// ([turnOffCameraColourCheckWhenServed]), so a later answer can never switch
/// back on what an earlier one switched off. Scoped per flow.
final cameraColourCheckProvider = StateProvider<bool>((ref) => true);

/// Turns the check off for the flow when [raw] (a served `cameraColourCheck`)
/// says so. Never turns it back on.
void turnOffCameraColourCheckWhenServed(Ref ref, Object? raw) {
  if (cameraColourCheckServed(raw)) return;
  final notifier = ref.read(cameraColourCheckProvider.notifier);
  if (notifier.state) notifier.state = false;
}

/// Whether the colour holds the start (or a capture): never while the check
/// is off.
bool colourCheckHolds({required bool on, required ColourState state}) =>
    on && colourHoldsStart(state);

/// Whether the camera is said to show no colour: never while the check is off.
bool colourCheckSaysNoColour({required bool on, required ColourState state}) =>
    on && state.verdict == ColourVerdict.noColour;
