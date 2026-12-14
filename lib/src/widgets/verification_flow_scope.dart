import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/verification_config.dart';
import '../config/pinned_workflow.dart' show WorkflowMount;
import '../liveness/camera_colour_switch.dart' show cameraColourCheckProvider;
import '../providers/address_book_provider.dart';
import '../providers/business_documents_provider.dart';
import '../providers/camera_provider.dart';
import '../providers/verification_provider.dart';
import '../providers/verification_state.dart';
import '../providers/leave_question_provider.dart';
import '../providers/liveness_provider.dart';
import '../providers/theme_provider.dart';
import '../services/restored_media.dart';

// ─── The scope a flow mounts in ──────────────────────────────────────────────
//
// One override list, shared by every host that runs a step of the flow: the KYC
// flow itself and face re-authentication, which hosts the liveness step in its
// own scope.
//
// It lives in its OWN file rather than beside Verification because both hosts need
// it and the entry point needs to be able to mount either: with the list on
// Verification, the biometric host imported the KYC widget, so the KYC widget could
// not import the biometric host back without an import cycle (2026-09-16).

/// The theme mode a flow opens in, from the consumer's appearance.
ThemeMode initialThemeMode(VerificationAppearance? a) => switch (a?.theme) {
      VerificationThemeMode.light => ThemeMode.light,
      VerificationThemeMode.dark => ThemeMode.dark,
      VerificationThemeMode.system || null => ThemeMode.system,
    };

/// The ProviderScope overrides a flow mounts with, optionally carrying the
/// server config a workflow resolution already fetched and, on a workflow
/// mount, the props and version it resolved ([workflow]), so a resumed session
/// pinned to another version can switch to it. One list, so a notifier added
/// here reaches every host.
List<Override> verificationFlowOverrides(
  VerificationConfig config,
  ServerSdkConfig? preloaded, {
  WorkflowMount? workflow,
}) =>
    [
      // Config must be first — the notifiers read it during build. A workflow
      // mount's config yields to the pinned config a resumed session switches
      // to; a prop-configured mount has nothing to switch to and reads the
      // plain value, so a host rebuilding it with new props still updates it.
      // Either way a language picked in the header is laid over it.
      mountedConfigProvider.overrideWithValue(config),
      verificationConfigProvider.overrideWith((ref) => withPickedLanguage(
          ref,
          (workflow == null ? null : ref.watch(pinnedWorkflowConfigProvider)) ??
              ref.watch(mountedConfigProvider))),
      // Per flow, so one flow's language pick never reaches another.
      pickedFlowLanguageProvider.overrideWith((ref) => null),
      workflowMountProvider.overrideWithValue(workflow),
      // Per flow, so one flow's pinned config never reaches another.
      pinnedWorkflowConfigProvider.overrideWith((ref) => null),
      if (preloaded != null)
        preloadedServerConfigProvider.overrideWithValue(preloaded),
      // Per flow, from what the workflow resolution served; /config and the
      // session start can still turn it off (liveness/camera_colour_switch.dart).
      cameraColourCheckProvider.overrideWith((ref) => preloaded?.cameraColourCheck ?? true),
      // Scope all three KYC notifiers to this container so they read
      // verificationConfigProvider from the override above, not from the root
      // ProviderScope (which has no override and would throw).
      kYCNotifierProvider.overrideWith(VerificationNotifier.new),
      cameraNotifierProvider.overrideWith(CameraNotifier.new),
      livenessNotifierProvider.overrideWith(LivenessNotifier.new),
      // The saved address offer, which outlives the steps it sits over.
      addressBookProvider.overrideWith(AddressBookNotifier.new),
      verificationThemeModeProvider.overrideWith((ref) => initialThemeMode(config.appearance)),
      // Per flow, so one flow's selfie camera never lights another's screen.
      livenessCameraOnProvider.overrideWith((ref) => false),
      // And whether its hand-over's loading screen is up (no header then).
      selfieHandingOverProvider.overrideWith((ref) => false),
      // And what the contact step's Change does while a code is out.
      // Per flow, so one flow's "Leave verification?" never pauses another's.
      leaveQuestionOpenProvider.overrideWith((ref) => false),
      // Which business-document group is open; the back arrow walks them.
      businessDocumentGroupIndexProvider.overrideWith((ref) => 0),
      // And which supporting document is open.
      supportingDocumentIndexProvider.overrideWith((ref) => 0),
      // Per flow, so one flow's restored uploads and their previews never
      // reach another's.
      restoredMediaProvider.overrideWith((ref) => RestoredMedia()),
    ];
