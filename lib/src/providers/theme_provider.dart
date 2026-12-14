import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// ─── KYC theme mode provider ──────────────────────────────────────────────────
//
// Scoped to each KYC ProviderScope override — users can toggle light/dark
// independently of the host app.
// Default: ThemeMode.system (follows device setting).

final verificationThemeModeProvider = StateProvider<ThemeMode>(
  (ref) => ThemeMode.system,
);

// ─── Liveness camera on ───────────────────────────────────────────────────────
//
// Set by the liveness screen from the moment its camera screen shows until the
// step is left (the selfie review after it included; the ready and permission
// primers before it excluded). The flow reads it to render in the light theme
// and hold the screen bright; see config/bright_screen.dart. Scoped per flow
// by verificationFlowOverrides.

final livenessCameraOnProvider = StateProvider<bool>((ref) => false);

// The liveness step is handing over on a loading screen ("Checking your
// selfie", then the submitted step's own). The header goes empty, as the
// submitted step's is, so the loading screen does not jump when the step
// changes (user report 2026-12-08). The screen publishes it; scoped per flow
// by verificationFlowOverrides.
final selfieHandingOverProvider = StateProvider<bool>((ref) => false);

