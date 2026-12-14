import 'package:flutter/material.dart';

import '../config/appearance_scheme.dart';
import '../config/verification_config.dart';
import '../config/theme.dart';
import '../config/workflow_merge.dart';
import '../config/pinned_workflow.dart' show WorkflowMount;
import '../liveness/voice_playback.dart' show preloadVoiceClips;
import '../config/chosen_only_ids.dart';
import '../providers/verification_state.dart';
import '../services/api_service.dart';
import '../utils/resolve_url.dart';
import 'verification_flow_scope.dart';
import 'ui_pulse_loader.dart';
import '../i18n/text_scope.dart' show flowLanguageOf, inFlowDirection, textFnFor;
import '../i18n/translate.dart' show TextFn;
import '../i18n/language_pack.dart' show preloadFlowLanguage;

// ─── Workflow gate ────────────────────────────────────────────────────────────
//
// Resolve-before-mount: when a config carries a `workflowId`, the SDK resolves
// the published flow (GET /api/v1/workflows/:id) BEFORE the flow mounts, merges
// it over the consumer's props (flow wins), and hands back an effective config
// plus a preloaded server config (idTypes + branding) so /config is skipped.
// This mirrors the web SDK's WorkflowGate and keeps `VerificationConfig.country`
// non-null by mount time (the flow supplies it when the consumer omits it).

/// The merged effective config + the preloaded server config to inject.
class WorkflowGateResult {
  final VerificationConfig config;
  final ServerSdkConfig serverConfig;

  /// The consumer's props and the version just fetched, kept so a resumed
  /// session pinned to another version can re-merge its own config
  /// (config/pinned_workflow.dart). Null on a result built without them.
  final WorkflowMount? mount;

  const WorkflowGateResult({required this.config, required this.serverConfig, this.mount});
}

/// Resolves the workflow and returns the merged result. Throws [VerificationError] on
/// failure (mapped so 401 → `invalid_api_key`, everything else →
/// `invalid_workflow`). Core used by both entry points below.
Future<WorkflowGateResult> resolveWorkflowResult(VerificationConfig config) async {
  final api = VerificationApiService(
    baseUrl: resolveBaseUrl(config.apiKey, devUrl: config.devUrl),
    apiKey: config.apiKey,
  );
  try {
    final res = await api.workflow(config.workflowId!);
    // KYB: the mapped applicant workflow's capture template overlays the
    // merged config (and its id is recorded for stamping), and the app's own
    // `country` is applied last. See workflowConfigFor, which a resumed
    // session's pinned config goes through too.
    final merged = workflowConfigFor(config, res.config, res.applicantWorkflow);
    // The workflow's Toden voice starts loading now, before the flow mounts,
    // so its clips are in by the liveness step's first prompt.
    preloadVoiceClips(merged.voiceGuidance,
        baseUrl: api.baseUrl, country: merged.country, userId: merged.userId, flowLanguage: flowLanguageOf(merged));
    // The flow's language pack, so its first screen does not open in English
    // (i18n/language_pack.dart). Bounded: a slow network gets English.
    await preloadFlowLanguage(merged);
    return WorkflowGateResult(
      config: merged,
      mount: WorkflowMount(props: config, version: res.flowVersion),
      // Every capability fact the /config path carries rides here too: a
      // workflow mount never calls /config, so what is left out of this list
      // is silently OFF for every workflow embed (the search step, the framed
      // Google map, Street View and the geo default all were).
      serverConfig: ServerSdkConfig(
        status: ServerConfigStatus.ready,
        // Never a retired type, nor a chosen-only one the workflow does not
        // list (config/chosen_only_ids.dart).
        idTypes: servedIdTypes(res.idTypes, merged),
        environment: res.environment,
        branding: res.branding,
        geoCountry: res.geoCountry,
        addressSearch: res.addressSearch,
        addressSearchMode: res.addressSearchMode,
        mapsFrameUrl: res.mapsFrameUrl,
        playIntegrityCloudProjectNumber: res.playIntegrityCloudProjectNumber,
        addressBook: res.addressBook,
        // The platform's switch, never merged into the config a host shapes.
        cameraColourCheck: res.cameraColourCheck,
        // Whether Core offers the tester's Test result card (config/test_result.dart).
        testResultPicker: res.testResultPicker,
      ),
    );
  } on VerificationApiException catch (e) {
    throw VerificationError(
      code: e.statusCode == 401 ? 'invalid_api_key' : 'invalid_workflow',
      message: e.message ?? _kGateFailedContactSupport,
    );
  } catch (_) {
    throw const VerificationError(
      code: 'invalid_workflow',
      message: _kGateFailed,
    );
  }
}

// The gate's own messages, in English: the integrator's onError hears these.
// Shown to the person, they read in the flow's language ([workflowGateMessage]).
const String _kGateFailedContactSupport =
    'This verification workflow could not be loaded. Please contact support.';
const String _kGateFailed = 'This verification workflow could not be loaded.';
const Map<String, String> _kGateMessageKeys = {
  _kGateFailedContactSupport: 'general.workflowGate.failedContactSupport',
  _kGateFailed: 'general.workflowGate.failed',
};

/// A gate error as the person reads it: the SDK's own messages in the flow's
/// language, a message from the server as it came.
String workflowGateMessage(VerificationError error, TextFn t) {
  final key = _kGateMessageKeys[error.message];
  return key == null ? error.message : t(key);
}

/// Shows a modal loading barrier while resolving, then returns the merged
/// result — or null when resolution failed (the error is reported to [onError]
/// and a blocking error dialog is shown). Used by `Verification.show`.
Future<WorkflowGateResult?> resolveWorkflowBeforeMount(
  BuildContext context,
  VerificationConfig config,
  void Function(VerificationError)? onError,
) async {
  // The flow is not mounted yet, so the dialogs take its language and
  // direction from the config in hand.
  final outcome = await showDialog<_GateOutcome>(
    context: context,
    barrierDismissible: false,
    builder: (_) => inFlowDirection(config, _WorkflowResolveDialog(config: config)),
  );
  if (outcome == null) return null;
  if (outcome.error != null) {
    onError?.call(outcome.error!);
    if (context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (_) => inFlowDirection(
          config,
          _WorkflowErrorDialog(error: outcome.error!, t: textFnFor(config)),
        ),
      );
    }
    return null;
  }
  return outcome.result;
}

/// The loader shown while the workflow resolves.
///
/// It is painted BEFORE the workflow's own appearance is known — that appearance
/// is precisely what this request is fetching — so it themes itself from the
/// CALLER's configured appearance, the closest thing to the flow's real theme
/// that exists yet. Without it the loader always rendered the built-in light
/// scheme, so a dark or brand-coloured flow visibly repainted the instant it
/// opened. A mount that configures no appearance still gets the built-in theme,
/// which is what it will open in anyway.
class WorkflowResolveLoader extends StatelessWidget {
  final VerificationConfig config;

  const WorkflowResolveLoader({super.key, required this.config});

  @override
  Widget build(BuildContext context) {
    final scheme = schemeForAppearance(
      config.appearance,
      initialThemeMode(config.appearance),
      platformBrightness: MediaQuery.platformBrightnessOf(context),
    );
    // UiPulseLoader reads context.myazaColors, so it has to sit BELOW this
    // Theme for the extension to reach it.
    return Theme(
      data: Theme.of(context).copyWith(extensions: [scheme]),
      child: const Center(
        child: Padding(
          padding: EdgeInsets.all(UiSpacing.xl),
          child: UiPulseLoader(),
        ),
      ),
    );
  }
}

// ─── Internals ────────────────────────────────────────────────────────────────

class _GateOutcome {
  final WorkflowGateResult? result;
  final VerificationError? error;
  const _GateOutcome({this.result, this.error});
}

class _WorkflowResolveDialog extends StatefulWidget {
  final VerificationConfig config;
  const _WorkflowResolveDialog({required this.config});

  @override
  State<_WorkflowResolveDialog> createState() => _WorkflowResolveDialogState();
}

class _WorkflowResolveDialogState extends State<_WorkflowResolveDialog> {
  @override
  void initState() {
    super.initState();
    _resolve();
  }

  Future<void> _resolve() async {
    try {
      final result = await resolveWorkflowResult(widget.config);
      if (mounted) Navigator.of(context).pop(_GateOutcome(result: result));
    } on VerificationError catch (e) {
      if (mounted) Navigator.of(context).pop(_GateOutcome(error: e));
    }
  }

  @override
  Widget build(BuildContext context) => WorkflowResolveLoader(config: widget.config);
}

class _WorkflowErrorDialog extends StatelessWidget {
  final VerificationError error;
  final TextFn t;
  const _WorkflowErrorDialog({required this.error, required this.t});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t('general.workflowGate.title')),
      content: Text(workflowGateMessage(error, t)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t('common.close')),
        ),
      ],
    );
  }
}
