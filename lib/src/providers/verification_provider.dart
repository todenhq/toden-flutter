import '../config/business_session.dart';
import '../config/capture_cameras.dart' show resetCaptureCameras;
import '../config/bank_account.dart';
import 'bank_account_submission.dart';
import 'dart:convert';
import '../config/scope.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

import '../config/address_book.dart';
import '../config/address_collection.dart';
import '../config/business.dart';
import '../config/business_application.dart';
import '../config/business_document_groups.dart';
import '../config/business_region.dart' show kRegionNotListed;
import '../config/business_register_gap.dart'
    show businessCheckContinues, isManualEntry, manualEntryStatus;
import '../config/document_capture_preview.dart';
import '../config/document_country_switch.dart' show DocumentCountryHint, idTypesOfferedIn;
import '../config/document_people.dart';
import '../config/document_people_sources.dart';
import '../config/country_id_types.dart';
import '../config/chosen_only_ids.dart';
import '../config/id_types.dart';
import '../config/verification_config.dart';
import '../presence/presence_auto_report.dart';
import '../config/selfie_upload_wait.dart';
import '../config/repeat_refusal.dart';
import '../config/session_cancelled.dart';
import '../config/session_declined.dart';
import '../i18n/shown_language.dart';
import '../i18n/text_scope.dart' show textFnFor;
import '../i18n/translate.dart' show TextFn;
import '../config/silent_capture.dart';
import '../config/supporting_documents.dart';
import 'session_progress.dart';
import 'session_restore.dart';
import '../config/key_people_prefill.dart';
import '../services/api_service.dart';
import '../services/mount_user_token.dart';
import '../services/restored_media.dart';
import '../services/device_metadata_service.dart';
import '../services/device_intel_platform.dart';
import '../services/device_signals.dart';
import '../liveness/signed_capture.dart';
import '../liveness/selfie_review.dart' show SelfieScene;
import '../services/fingerprint_payload.dart';
import '../services/fingerprint_service.dart';
import '../services/nfc_reader.dart';
import '../services/mrz_parser.dart';
import '../services/retry.dart';
import '../services/silent_capture_session.dart';
import '../services/validators.dart';
import '../utils/address_current_location.dart';
import '../utils/resolve_url.dart';
import '../utils/step_log.dart';
import '../utils/journey_client.dart';
import '../config/test_result.dart';
import 'verification_state.dart';
import 'address_book_provider.dart';
import 'address_step_order.dart';
import 'resubmit_kept_id.dart';
import 'step_order.dart';
import 'step_resubmit.dart' show carriesIdEvidence;
import '../config/multi_id.dart';
import '../config/submit_recovery.dart' show RefusedIdCheck;
import '../config/resumed_application.dart';
import '../config/pinned_workflow.dart';
import '../liveness/camera_colour_switch.dart'
    show turnOffCameraColourCheckWhenServed;

part 'verification_provider.g.dart';

// ─── Config provider ─────────────────────────────────────────────────────────
// Override this in ProviderScope when launching the KYC flow:
//   ProviderScope(
//     overrides: [verificationConfigProvider.overrideWithValue(config)],
//     child: ...,
//   )

@Riverpod(keepAlive: true)
VerificationConfig verificationConfig(Ref ref) {
  throw StateError(
    'kycConfigProvider must be overridden in ProviderScope before use.',
  );
}

/// Server config preloaded by the launcher when a workflow was resolved before
/// mount (its `idTypes`/`branding` come from the workflow resolution, so the
/// flow skips the `/api/v1/config` fetch). Null (the default) means "fetch
/// `/config` on mount". Overridden with a value in the ProviderScope by the
/// workflow gate. A plain provider (not codegen) so no build_runner step is
/// needed to add it.
final preloadedServerConfigProvider =
    Provider<ServerSdkConfig?>((ref) => null);

/// A workflow mount's props and fetched version (config/pinned_workflow.dart).
/// Null (the default) on a prop-configured mount, which has no other version
/// to switch to. Overridden in the ProviderScope by verificationFlowOverrides.
final workflowMountProvider = Provider<WorkflowMount?>((ref) => null);

/// The pinned config a resumed session switched the flow to, or null while the
/// flow runs the config it mounted with. On a workflow mount
/// [verificationConfigProvider] reads it first, so the notifier (which reads
/// the config on every use) and every screen see the switch at once, while the
/// notifier itself, its session id and its progress stay as they are. Scoped
/// per flow by verificationFlowOverrides.
final pinnedWorkflowConfigProvider = StateProvider<VerificationConfig?>((ref) => null);

/// The config a flow mounted with, before the person picks a language. A value
/// override (verificationFlowOverrides), so a host rebuilding a
/// prop-configured flow with new props still updates it.
final mountedConfigProvider = Provider<VerificationConfig>((ref) {
  throw StateError('mountedConfigProvider must be overridden in the flow scope.');
});

/// The language the person picked in the flow's header
/// (widgets/language_picker.dart), or null while the flow runs the language it
/// mounted with. [verificationConfigProvider] lays it over the config as its
/// `language`, so every screen, the notifier's own messages and the layout
/// direction follow it at once. Scoped per flow by verificationFlowOverrides.
final pickedFlowLanguageProvider = StateProvider<String?>((ref) => null);

/// [config] in the language picked in the flow's header, if one was.
VerificationConfig withPickedLanguage(Ref ref, VerificationConfig config) {
  final picked = ref.watch(pickedFlowLanguageProvider);
  return picked == null ? config : config.copyWith(language: picked);
}

/// The API client, as a provider so tests can stub the network. Null (the
/// default) means "build one from the mounted config"; a plain provider (not
/// codegen) so no build_runner step is needed to add it.
final verificationApiServiceProvider = Provider<VerificationApiService?>((ref) => null);

// ─── Shared UUID generator ────────────────────────────────────────────────────

const _uuid = Uuid();

// ─── KYC flow notifier ────────────────────────────────────────────────────────

@Riverpod(keepAlive: true)
/// Merge the consumer's `userData` prop with anything typed in-flow.
///
/// The prop wins per field; typed values fill what it omits. Empty strings count as
/// ABSENT — submitting `firstName: ''` would ask the server to compare the document
/// against nothing, and null is the honest representation of "not provided".
/// Returns null when there is nothing to compare at all, which is what leaves
/// `dataMatch` null server-side.
///
/// WHY THIS EXISTS: the submit used to read `state.userData` alone. `setUserData` is
/// called from the ID-input screen and nowhere else, and that screen appears only for
/// number-only ids (BVN/NIN) — so for every DOCUMENT id (passport, PVC, driver's
/// licence, Ghana Card) the integrator's `userData` was silently dropped and the name
/// comparison could never run. Mirrors the React SDK's precedence.
VerifyUserData? resolveVerifyUserData(UserData? fromProp, UserData? fromState) {
  String? pick(String? prop, String? typed) {
    final value = (prop != null && prop.isNotEmpty) ? prop : typed;
    return (value != null && value.isNotEmpty) ? value : null;
  }

  final firstName = pick(fromProp?.firstName, fromState?.firstName);
  final lastName = pick(fromProp?.lastName, fromState?.lastName);
  final dateOfBirth = pick(fromProp?.dateOfBirth, fromState?.dateOfBirth);
  // Nothing in the flow collects an email, so only the consumer's prop carries one.
  final email = pick(fromProp?.email?.trim(), null);

  if (firstName == null && lastName == null && dateOfBirth == null && email == null) return null;
  return VerifyUserData(
    firstName: firstName,
    lastName: lastName,
    dateOfBirth: dateOfBirth,
    email: email,
  );
}

class VerificationNotifier extends _$VerificationNotifier {
  @override
  VerificationState build() {
    _disposed = false;
    // Step journey log — a fresh provider lifecycle is a fresh session. The
    // self-listener catches EVERY currentStep write, whatever method made it;
    // StepLog.record collapses consecutive duplicates. Rides the submission
    // as metadata.device.stepLog for the dashboard timeline.
    StepLog.reset();
    // Each capture's camera belongs to this session (config/capture_cameras.dart).
    resetCaptureCameras();
    // The step the flow opens on: consent, or the first real step when the
    // workflow switched the consent screen off (`consentStep: false`). Read
    // WITH the preloaded server config when a workflow was resolved before
    // mount: which steps exist depends on it (see openingStep).
    final preloaded = ref.read(preloadedServerConfigProvider);
    final opening = openingStep(_config, serverConfig: preloaded);
    // A redo that keeps the original ID opens with it already chosen, which can
    // move the opening step (see seedKeptIdType).
    final start = seedKeptIdType(
      _config,
      preloaded != null
          ? VerificationState(currentStep: opening, serverConfig: preloaded)
          : VerificationState(currentStep: opening),
    );
    StepLog.record(start.currentStep);
    _silent.reset();
    // A second run of the SDK in one app process is a new attempt, possibly by
    // a different person somewhere else, so the shared location fix starts
    // empty rather than answering with the last applicant's coordinates.
    resetCurrentFix();
    listenSelf((previous, next) {
      if (previous?.currentStep != next.currentStep) {
        StepLog.record(
          next.currentStep,
          slot: next.multiIdSlots.isNotEmpty ? next.multiIdSlots.length + 1 : null,
          idType: next.selectedIdType?.key,
        );
      }
      _scheduleProgressSave(next);
    });
    // The drop-off journey: which SDK and device (no identifiers), and an
    // immediate save when something gets in the way (utils/step_log.dart).
    unawaited(recordJourneyClient());
    StepLog.onSaveNeeded = _saveProgressNow;
    // A workflow mount never calls /config: its preloaded config named the
    // project, so Android signing starts preparing Play Integrity here.
    if (preloaded != null) {
      unawaited(warmPlayIntegrity(
        platform: DeviceSignals.instance.platform,
        cloudProjectNumber: preloaded.playIntegrityCloudProjectNumber,
      ));
    }

    // The attempt session: minted at launch (a fresh provider lifecycle IS a
    // fresh attempt). Best-effort by contract — sessions power resumability,
    // the dashboard's live attempt view, and the registry check at selection;
    // verifying is never conditional on one existing. Called directly rather
    // than through a scheduled Future: a zero-duration timer reads as pending
    // work to widget tests, and there is nothing here that needs deferring.
    unawaited(_startAttemptSession());
    // A debounce timer must not outlive its provider — in production that is a
    // leak, in a widget test it is a teardown failure.
    ref.onDispose(() {
      _progressTimer?.cancel();
      _disposed = true;
      if (StepLog.onSaveNeeded == _saveProgressNow) StepLog.onSaveNeeded = null;
    });

    // When the launcher resolved a workflow before mount, its idTypes/branding
    // are already known — use them directly and skip the /config fetch.
    if (preloaded != null) {
      return start;
    }
    // Otherwise kick off the /api/v1/config fetch asynchronously. The state
    // starts in ServerConfigStatus.loading and the screens render placeholders
    // until this resolves. Errors fall through to status: error and the SDK
    // falls back to the consumer's `idTypes` prop (server still 403s anything
    // actually disabled, so this is at worst as restrictive as the server).
    Future.microtask(_loadServerConfig);
    return start;
  }

  Future<void> _loadServerConfig() async {
    try {
      final response = await api.config();
      final ready = ServerSdkConfig(
        status: ServerConfigStatus.ready,
        // Never a retired type; on a workflow mount never a chosen-only one
        // the workflow does not list (config/chosen_only_ids.dart).
        idTypes: servedIdTypes(response.idTypes, _config),
        environment: response.environment,
        branding: response.branding,
        geoCountry: response.geoCountry,
        addressSearch: response.addressSearch,
        addressSearchMode: response.addressSearchMode,
        mapsFrameUrl: response.mapsFrameUrl,
        playIntegrityCloudProjectNumber: response.playIntegrityCloudProjectNumber,
        addressBook: response.addressBook,
        cameraColourCheck: response.cameraColourCheck,
        testResultPicker: response.testResultPicker,
      );
      // The platform's camera colour switch: a false here turns the check off
      // for the flow (liveness/camera_colour_switch.dart).
      turnOffCameraColourCheckWhenServed(ref, response.cameraColourCheck);
      // The facts that just landed can add a step AHEAD of the one the flow
      // opened on (the address search step, on a consent-less address flow).
      // Someone still standing on the placeholder's opening step, having
      // done nothing, is moved to the real one; anyone who has moved is left
      // alone. Same nudge as the RN store's loadServerConfig.
      final before = openingStep(_config, serverConfig: state.serverConfig);
      final after = openingStep(_config, serverConfig: ready);
      state = state.copyWith(
        serverConfig: ready,
        currentStep: state.currentStep == before && after != before ? after : null,
      );
      // A kept ID resolved before the rows arrived takes the row's scan sides
      // and chip flag now (see withKeptIdType).
      state = withKeptIdType(_config, state);
      // Android signing: prepare Play Integrity now, so it is ready by submit.
      unawaited(warmPlayIntegrity(
        platform: DeviceSignals.instance.platform,
        cloudProjectNumber: ready.playIntegrityCloudProjectNumber,
      ));
    } catch (err) {
      final described = _describeConfigError(err);
      state = state.copyWith(
        serverConfig: ServerSdkConfig(
          status: ServerConfigStatus.error,
          error: described.message,
          statusCode: described.statusCode,
          fatal: described.fatal,
        ),
      );
    }
  }

  // Maps a config-load failure to a user-facing message. Auth failures
  // (401/403) are "fatal": the API key is wrong or not permitted, so the flow
  // can't run and the modal blocks on a clear error rather than silently
  // degrading. Other failures (network blips, 5xx) are non-fatal — the flow
  // falls back to the prop ID-type list and any real problem resurfaces at the
  // verify step.
  ({String message, int? statusCode, bool fatal}) _describeConfigError(
    Object err,
  ) {
    if (err is VerificationApiException) {
      if (err.statusCode == 401) {
        return (
          message: _text('general.error.config.invalidApiKey'),
          statusCode: 401,
          fatal: true,
        );
      }
      if (err.statusCode == 403) {
        return (
          message: err.message ?? _text('general.error.config.forbidden'),
          statusCode: 403,
          fatal: true,
        );
      }
      if (err.statusCode >= 500) {
        return (
          message: _text('general.error.config.server'),
          statusCode: err.statusCode,
          fatal: false,
        );
      }
      return (
        message: err.message ?? err.error,
        statusCode: err.statusCode,
        fatal: false,
      );
    }
    return (message: err.toString(), statusCode: null, fatal: false);
  }

  // ── Config + service helpers ───────────────────────────────────────────────

  VerificationConfig get _config => ref.read(verificationConfigProvider);

  /// The flow's texts, for the messages this notifier puts on screen.
  TextFn get _text => textFnFor(_config);

  VerificationApiService get api {
    final provided = ref.read(verificationApiServiceProvider);
    if (provided != null) {
      // A host-provided service names this run's session on its uploads too.
      provided.uploadSession = _uploadSessionId;
      provided.text = _text;
      provided.onCameraUpload = _recordCameraUpload;
      return provided;
    }
    return VerificationApiService(
      baseUrl: resolveBaseUrl(_config.apiKey, devUrl: _config.devUrl),
      apiKey: _config.apiKey,
      deviceId: uploadDeviceIdSource(
        deviceIntelligence: _config.deviceIntelligence,
      ),
      uploadSession: _uploadSessionId,
      text: _text,
      onCameraUpload: _recordCameraUpload,
    );
  }

  /// The attempt session an upload names (as the web SDK sends it): read at
  /// upload time, and null rather than a throw when the state is not built
  /// yet or the notifier has gone.
  String? _uploadSessionId() {
    if (_disposed) return null;
    try {
      return state.sessionId;
    } catch (_) {
      return null;
    }
  }

  // ── Step navigation ────────────────────────────────────────────────────────
  //
  // Navigation is driven by `buildStepOrder` (step_order.dart) — the single
  // ordered list for the current config + state. next/previous move within it,
  // so inserting an optional step (country-select, proof-of-address, …) needs
  // no changes here. The list is recomputed each time, so a step that depends
  // on later state (document-capture vs id-input, per-ID liveness) resolves
  // once that state is known.

  /// Advances to the next step in the computed order (no-op at the terminal
  /// step or if the current step isn't in the order).
  /// The steps that make up ONE ID's evidence. Leaving this set is what ends a
  /// multi-ID check — the leg has several exits depending on the ID.
  static const Set<VerificationStep> _idEvidenceSteps = {
    VerificationStep.idInput,
    VerificationStep.documentCapture,
    VerificationStep.nfc,
  };

  /// The last step change was Back onto the ID list, so a list of one steps on
  /// back past itself instead of picking that ID again (IdTypeScreen). Any
  /// other step change drops it.
  bool get arrivedBackOnIdList => _arrivedBackOnIdList;
  bool _arrivedBackOnIdList = false;

  void nextStep() {
    if (_holdsForTestResult(nextStep)) return;
    _arrivedBackOnIdList = false;
    final order = buildStepOrder(_config, state);
    final idx = order.indexOf(state.currentStep);
    if (idx < 0 || idx + 1 >= order.length) return;
    final next = order[idx + 1];

    // Multi-ID: the run walks the capture leg once PER ID. Intercepted at this
    // one seam rather than in each screen because it is one rule — "the
    // applicant finished this check" — and the leg has several exits (a
    // number-only ID leaves from idInput, a document ID from documentCapture
    // or the chip read after it).
    final plan = multiIdPlan();
    if (plan != null &&
        _idEvidenceSteps.contains(state.currentStep) &&
        !_idEvidenceSteps.contains(next)) {
      commitMultiIdSlot(plan.last ? next : VerificationStep.idType);
      _passSoleIdList();
      return;
    }
    _moveToStep(next);
    _passSoleIdList();
  }

  /// The one ID the ID list would offer, or null when it offers a choice (or
  /// is not ready, or picks the country on the same screen, which is still a
  /// choice). The same narrowing as IdTypeScreen, so the two cannot disagree.
  IdTypeConfig? soleIdTypeOption() {
    if (state.serverConfig.status != ServerConfigStatus.ready) return null;
    if (countryOnIdTypeStep(_config, state)) return null;
    var options = idTypesOfferedIn(_config, state, effectiveCountry(_config, state));
    final plan = multiIdPlan();
    if (plan != null) options = options.where((t) => plan.safeOptions.contains(t.key)).toList();
    return options.length == 1 ? options.first : null;
  }

  /// Landed on the ID list going forward with ONE ID to offer: it is no
  /// choice, so the ID is picked and the flow moves straight on to its number
  /// or capture in the same state change, so the list is never built (user,
  /// 2026-12-02: it flashed for a frame when the screen picked it). Mirrors the
  /// web and React Native SDKs, whose list picks it before it is painted.
  void _passSoleIdList() {
    if (state.currentStep != VerificationStep.idType) return;
    final sole = soleIdTypeOption();
    if (sole == null) return;
    setIdType(sole);
    final order = buildStepOrder(_config, state);
    final at = order.indexOf(VerificationStep.idType);
    if (at >= 0 && at + 1 < order.length) _moveToStep(order[at + 1]);
  }

  /// The chip payload as the wire wants it. One builder, so a check's chip and
  /// a single-ID run's are byte-identical to the server.
  static VerifyNfc _nfcPayload(NfcChipData chip) => VerifyNfc(
        dg1: chip.dg1Base64,
        sod: chip.sodBase64,
        dg2: chip.dg2Base64,
        dg7: chip.dg7Base64,
        dg11: chip.dg11Base64,
        dg12: chip.dg12Base64,
        dg15: chip.dg15Base64,
        aaSignature: chip.aaSignatureBase64,
        aaChallengeId: chip.aaChallengeId,
        chipAuth: chip.chipAuth,
        paceOutcome: chip.paceOutcome,
        paceDetail: chip.paceDetail,
      );

  /// The active multi-ID plan for the current state, or null on an ordinary run.
  ///
  /// Mirrors the web SDK's `multiIdPlan`: the server validates the pick
  /// sequence this produces, so the options offered here and the options the
  /// server accepts have to be the same set.
  MultiIdPlan? multiIdPlan() {
    final cfg = _config.multiId;
    if (cfg == null || _config.subjectType == 'business') return null;

    final country = effectiveCountry(_config, state);
    final entry = multiIdCountryEntry(_config.countries, country);
    // A country that switched multi-ID off runs an ordinary single-ID check.
    if (entry?.multiId == false) return null;

    // The country's pinned list, else everything the server granted there.
    // Same resolver the ID picker uses, so the options offered there and the
    // slot options here cannot disagree.
    final offered = pinnedIdTypesFor(_config, country) ??
        state.serverConfig.idTypes
            .where((row) => row.country == country)
            .map((row) => row.idType)
            .toList(growable: false);

    final options = multiIdSlotOptions(cfg.count, entry?.multiIdSlots, offered);
    final picked =
        state.multiIdSlots.map((s) => s.idType).toList(growable: false);
    final index = state.multiIdSlotIndex.clamp(0, cfg.count);
    return MultiIdPlan(
      count: cfg.count,
      minPassed: cfg.minPassed,
      index: index,
      // A slot reopened by Go back is the last to commit when the IDs after
      // it are held, committed, behind it.
      last: index + state.multiIdHeldSlots.length >= cfg.count - 1,
      picked: picked,
      safeOptions:
          index < cfg.count ? multiIdSafeOptions(options, index, picked) : const [],
    );
  }

  /// Commits the current check's evidence and moves on.
  ///
  /// The SELFIE and its video are run-level and deliberately untouched: one
  /// selfie covers every ID in the run.
  /// The check being walked, as a slot: what a commit stores, and what a
  /// draft keeps.
  MultiIdSlot _workingSlot(IdTypeConfig idType) {
    final media = state.mediaIds;
    return MultiIdSlot(
      idType: idType.key,
      idNumber: state.idNumber,
      documentFront: media.documentFront,
      documentBack: media.documentBack,
      documentFrontVideo: media.documentFrontVideo,
      documentBackVideo: media.documentBackVideo,
      chipData: state.nfcChipData,
      // The review travels with its ID; clearing the picked ID drops the
      // working copy, so the next ID opens on its own camera.
      preview: state.documentPreview,
    );
  }

  /// Multi-ID: what a later check held when the applicant stepped back out of
  /// it, by its place in the run, so walking forward to it again finds the
  /// same ID with its number and photos still there (user, 2026-12-02: the
  /// BVN was empty again after Back to consent and forward). Put back only
  /// when that check picks the same ID; dropped when it is committed or the
  /// country changes. In memory only.
  final Map<int, MultiIdSlot> _multiIdDrafts = {};

  void commitMultiIdSlot(VerificationStep nextStep) {
    final idType = state.selectedIdType;
    if (idType == null) return;
    final media = state.mediaIds;
    final slot = _workingSlot(idType);
    _multiIdDrafts.remove(state.multiIdSlotIndex);
    state = state.copyWith(
      // A reopened ID goes back in front of the IDs held behind it.
      multiIdSlots: [...state.multiIdSlots, slot, ...state.multiIdHeldSlots],
      multiIdHeldSlots: const [],
      multiIdSlotIndex: state.multiIdSlotIndex + 1 + state.multiIdHeldSlots.length,
      clearSelectedIdType: true,
      // The document goes with its slot: carrying this check's photo or its
      // recording into the next one would file them against the wrong ID.
      // The run-level uploads stay (the entrance photo was dropped here, so
      // Back into an ID from after the address step lost it).
      mediaIds: media.withDocument(),
      documentScanPhase: 'front',
      docReviewPhase: 'camera',
      // The chip belongs to the check just committed; the next reads its own.
      clearNfcChipData: true,
      currentStep: nextStep,
    );
  }

  /// Steps BACK into the previous check, restoring what it captured.
  /// Stepping back past a reopened ID walks the IDs after it again, so the
  /// held ones are dropped.
  void uncommitMultiIdSlot() {
    if (state.multiIdSlots.isEmpty) return;
    // The check being left keeps what it held, for when it is reached again.
    final leaving = state.selectedIdType;
    if (leaving != null) _multiIdDrafts[state.multiIdSlotIndex] = _workingSlot(leaving);
    _reopenMultiIdSlot(state.multiIdSlots.length - 1, held: const []);
  }

  /// Pulls the committed check at [index] back into the working capture with
  /// what it captured. The checks before it stay committed; [held] are kept,
  /// committed, behind it until it is committed again.
  void _reopenMultiIdSlot(int index, {required List<MultiIdSlot> held}) {
    final last = state.multiIdSlots[index];
    final row = state.serverConfig.idTypes
        .cast<SdkConfigIdType?>()
        .firstWhere((r) => r?.idType == last.idType, orElse: () => null);
    final def = resolveIdTypeDefinition(
      effectiveCountry(_config, state),
      last.idType,
      label: row?.label,
      requiresDocumentCapture: row?.requiresDocumentCapture,
      scanSides: row?.scanSides,
      supportsNfc: row?.supportsNfc,
    );
    state = state.copyWith(
      multiIdSlots: state.multiIdSlots.sublist(0, index),
      multiIdHeldSlots: held,
      multiIdSlotIndex: index.clamp(0, 3),
      selectedIdType: def,
      idNumber: last.idNumber,
      // Exactly this ID's documents, a side it has none of cleared: the
      // working capture may still hold the next ID's (Back from its capture
      // to its picker keeps them), and laying these over it left that ID's
      // back on a front-only ID, submitted with it once confirmed again.
      mediaIds: state.mediaIds.withDocument(
        front: last.documentFront,
        back: last.documentBack,
        frontVideo: last.documentFrontVideo,
        backVideo: last.documentBackVideo,
      ),
      // Same for the chip: one this ID never read is cleared, not kept.
      nfcChipData: last.chipData,
      clearNfcChipData: last.chipData == null,
      // The code held is of the ID being left, not this one.
      clearMrzScan: true,
      // Its review comes back with it, so the capture reopens on the photos
      // it took rather than on the camera.
      documentPreview: last.preview,
      clearDocumentPreview: last.preview == null,
      docReviewPhase: last.preview != null ? 'review' : 'camera',
      currentStep: def.requiresDocumentCapture
          ? VerificationStep.documentCapture
          : VerificationStep.idInput,
    );
  }

  /// Goes back one step in the computed order (no-op at the first step).
  void previousStep() {
    // Multi-ID: stepping back from the picker means re-doing the PREVIOUS
    // check, not leaving the flow. The check is uncommitted so its ID number
    // and captures come back — changing an earlier ID must not mean
    // re-photographing a document that is still perfectly good.
    if (state.currentStep == VerificationStep.idType && state.multiIdSlots.isNotEmpty) {
      uncommitMultiIdSlot();
      return;
    }
    final order = buildStepOrder(_config, state);
    final idx = order.indexOf(state.currentStep);
    if (idx <= 0) return;
    final prev = order[idx - 1];
    // Multi-ID: a later check left with ONE possible ID skipped its picker on
    // the way in (IdTypeScreen picks it), so Back from its number or capture
    // steps into the check before it, as Back from the picker does, rather
    // than onto a picker with a list of one (2026-12-02, BVN as the second
    // ID). Mirrors the web SDK's lib/capture-back.ts backFromCheckAction.
    if (prev == VerificationStep.idType &&
        _idEvidenceSteps.contains(state.currentStep) &&
        state.multiIdSlots.isNotEmpty) {
      final plan = multiIdPlan();
      if (plan != null && plan.index > 0 && plan.safeOptions.length <= 1) {
        uncommitMultiIdSlot();
        return;
      }
    }
    // Multi-ID: every ID was committed on the way out of its capture, which
    // cleared it, so the capture screen behind this step has no ID to show.
    // Back reopens the last ID with what it captured instead.
    if (_idEvidenceSteps.contains(prev) &&
        state.selectedIdType == null &&
        state.multiIdSlots.isNotEmpty) {
      _reopenLastIdBefore(state.currentStep);
      return;
    }
    // A finished liveness step is landed on like any other: it opens on its
    // "already taken" screen (LivenessScreen), never on the camera again.
    // Back onto an ID list of one goes on past it, to the step before it, in
    // the same state change, so the list is never built on the way back
    // either.
    if (prev == VerificationStep.idType && idx >= 2 && soleIdTypeOption() != null) {
      _moveToStep(order[idx - 2]);
      return;
    }
    _arrivedBackOnIdList = prev == VerificationStep.idType;
    _moveToStep(prev);
  }

  /// Back from [from] into the last committed ID: its check is uncommitted,
  /// then the order as that ID shapes it (number screen, photo, chip read)
  /// picks the screen right behind [from]. Mirrors the web SDK's
  /// lib/capture-back.ts and the React Native SDK's store/multi-id-back.ts.
  void _reopenLastIdBefore(VerificationStep from) {
    // The selfie camera raises the immersive flag; the capture must not
    // inherit it.
    state = state.copyWith(immersiveCapture: false);
    uncommitMultiIdSlot();
    final order = buildStepOrder(_config, state);
    final at = order.indexOf(from);
    if (at > 0 && _idEvidenceSteps.contains(order[at - 1])) _moveToStep(order[at - 1]);
  }

  // ── Setters ────────────────────────────────────────────────────────────────

  /// Picks the country in a multi-region flow. Clears the selected ID (the new
  /// country has its own ID list) and any captured document phase.
  ///
  /// The exception: the country a document from elsewhere names, picked after
  /// "Choose another country" ([VerificationState.documentCountryHint]). The
  /// ID and its review are kept, so the capture reopens on the photos already
  /// taken and checked; Core reuses the reading it made of them.
  ///
  /// A multi-ID run part-walked in the old country restarts: its committed and
  /// held IDs belong to that country, and the new one may not run multi-ID at
  /// all.
  void setCountry(String country) {
    if (country == state.selectedCountry) return;
    final restartsRun = _hasMultiIdProgress;
    if (restartsRun) _multiIdDrafts.clear();
    final hint = state.documentCountryHint;
    if (hint != null && hint.country == country.toUpperCase()) {
      // The same document, so its holder's nationality stays with it.
      state = state.copyWith(
        selectedCountry: country,
        countryAutoPicked: false,
        selectedIdType: hint.idType,
        documentPreview: hint.preview,
        clearDocumentCountryHint: true,
        multiIdSlots: restartsRun ? const [] : null,
        multiIdHeldSlots: restartsRun ? const [] : null,
        multiIdSlotIndex: restartsRun ? 0 : null,
      );
      return;
    }
    state = state.copyWith(
      selectedCountry: country,
      countryAutoPicked: false,
      clearSelectedIdType: true,
      clearDocumentCountryHint: true,
      // The nationality was read off the document dropped here.
      clearHolderNationality: true,
      multiIdSlots: restartsRun ? const [] : null,
      multiIdHeldSlots: const [],
      multiIdSlotIndex: restartsRun ? 0 : null,
      documentScanPhase: 'front',
      docReviewPhase: 'camera',
    );
  }

  /// Any part of a multi-ID run walked: a committed ID, one held behind a
  /// reopened check, or a check index past the first.
  bool get _hasMultiIdProgress =>
      state.multiIdSlots.isNotEmpty ||
      state.multiIdHeldSlots.isNotEmpty ||
      state.multiIdSlotIndex > 0;

  /// "Switch to {country}" on a document from another country
  /// (config/document_country_switch.dart): the country becomes the one the
  /// document names and [idType] that country's entry for the same ID. The
  /// photos, their uploads and the capture's progress are all kept, unlike
  /// [setCountry]: they are of this document, which is now the right one.
  ///
  /// Never on a part-walked multi-ID run, whose committed IDs belong to the
  /// old country.
  void switchDocumentCountry(String country, IdTypeConfig idType) {
    if (_hasMultiIdProgress) return;
    state = state.copyWith(
      selectedCountry: country.toUpperCase(),
      countryAutoPicked: false,
      selectedIdType: idType,
      clearDocumentCountryHint: true,
    );
  }

  /// The holder's nationality from the latest capture check, null when it
  /// named none ([VerificationState.holderNationality]). Set after every
  /// check, so a retaken document never keeps another's.
  void setHolderNationality(String? code) {
    if (code == state.holderNationality) return;
    state = code == null
        ? state.copyWith(clearHolderNationality: true)
        : state.copyWith(holderNationality: code);
  }

  /// Remembers what "Choose another country" leaves, so picking the country
  /// the document names keeps it ([setCountry]).
  void offerDocumentCountry(DocumentCountryHint hint) {
    state = state.copyWith(documentCountryHint: hint);
  }

  /// Declare a GUESSED country (the address scope's IP default, a geocode
  /// from the applicant's fix): the same reset as [setCountry], flagged so
  /// later evidence may correct it. Mirrors the web SDK's SET_COUNTRY_AUTO.
  void setCountryAuto(String country) {
    setCountry(country);
    if (!state.countryAutoPicked) {
      state = state.copyWith(countryAutoPicked: true);
    }
  }

  void setIdType(IdTypeConfig idType) {
    // Another ID's photos, recordings, chip read and number are not this
    // one's. A new capture drops them before it uploads, but a number-only ID
    // uploads nothing, so picked in place of a photographed one it was
    // committed (and submitted) with that document; and a document ID picked
    // after a number-only one carried its number. The same ID picked again
    // keeps them. A different ID for a reopened check can change what the
    // checks after it may be, so they are walked again.
    final changed = state.selectedIdType?.key != idType.key;
    state = state.copyWith(
      selectedIdType: idType,
      mediaIds: changed ? state.mediaIds.withDocument() : null,
      clearNfcChipData: changed,
      clearMrzScan: changed,
      clearIdNumber: changed,
      multiIdHeldSlots: changed ? const [] : null,
      // The nationality was read off the other ID's document.
      clearHolderNationality: changed,
      // A kept review is of the ID it was taken for; another ID is captured
      // afresh.
      clearDocumentPreview: state.documentPreview?.idType != idType.key,
      // Clear any previously captured document state when switching ID type
      documentScanPhase: 'front',
      docReviewPhase: 'camera',
    );
    // A later check walked before, the same ID picked again: what it held
    // comes back (its number, its photos, its review).
    final draft = changed ? _multiIdDrafts[state.multiIdSlotIndex] : null;
    if (draft != null && draft.idType == idType.key) {
      state = state.copyWith(
        idNumber: draft.idNumber,
        mediaIds: state.mediaIds.withDocument(
          front: draft.documentFront,
          back: draft.documentBack,
          frontVideo: draft.documentFrontVideo,
          backVideo: draft.documentBackVideo,
        ),
        nfcChipData: draft.chipData,
        documentPreview: draft.preview,
        docReviewPhase: draft.preview != null ? 'review' : 'camera',
      );
    }
  }

  /// Called by DocumentCaptureScreen as it leaves with a finished capture: on
  /// a multi-ID flow its review is kept so Back into this ID reopens on it
  /// (see [DocumentCapturePreview]). A single-ID run keeps nothing, as before.
  void keepDocumentPreview(DocumentCapturePreview preview) {
    if (multiIdPlan() == null) return;
    state = state.copyWith(documentPreview: preview);
  }

  /// Called by DocumentCaptureScreen to keep the parent step header in sync.
  void setDocReviewPhase(String phase) {
    state = state.copyWith(docReviewPhase: phase);
  }

  /// Publish what the contact step is doing so the sheet header can caption it.
  /// Pass an empty [destination] while the user is still entering one.
  void setContactHeader({
    required String channel,
    String via = '',
    String destination = '',
  }) {
    if (state.contactChannel == channel &&
        state.contactVia == via &&
        state.contactDestination == destination) {
      return;
    }
    state = state.copyWith(
      contactChannel: channel,
      contactVia: via,
      contactDestination: destination,
    );
  }

  /// Move to [next], clearing anything scoped to the step being left.
  ///
  /// `immersiveCapture` is raised by the document-capture screen while a
  /// full-bleed camera is on screen, and it lives HERE rather than on that
  /// screen — so it outlives it. Leaving the step without lowering it left a
  /// raised flag that the shell hid (it also gates on the step) until the
  /// applicant came back, at which point the chrome-free layout applied to a
  /// screen with no camera: no header, content under the status bar.
  void _moveToStep(VerificationStep requested) {
    // A picked saved address replaces the capture steps: anything landing on
    // one lands on the address book step instead (config/address_book.dart).
    final next = reusedAddressStep(requested, state.addressBookReuse != null);
    state = state.copyWith(
      currentStep: next,
      // Only a move WITHIN document capture keeps it. The liveness camera
      // raises it too now, and going back from there to the document step
      // must not hand that step a raised flag.
      immersiveCapture: next == VerificationStep.documentCapture &&
              state.currentStep == VerificationStep.documentCapture
          ? state.immersiveCapture
          : false,
    );
  }

  /// Raised while a full-bleed camera is on screen so the sheet drops its
  /// chrome; lowered the moment it leaves.
  void setImmersiveCapture(bool immersive) {
    if (state.immersiveCapture == immersive) return;
    state = state.copyWith(immersiveCapture: immersive);
  }

  void setIdNumber(String idNumber) {
    state = state.copyWith(idNumber: idNumber.trim());
  }

  /// Stores the mediaId returned by /api/v1/upload for the given [type].
  /// [type] must be one of: 'documentFront', 'documentBack', 'selfie',
  /// 'documentFrontVideo', 'documentBackVideo', 'livenessVideo',
  /// 'livenessDepth'.
  void setMediaId(String type, String mediaId) {
    final current = state.mediaIds;
    final updated = switch (type) {
      'documentFront'      => current.copyWith(documentFront: mediaId),
      'documentBack'       => current.copyWith(documentBack: mediaId),
      'selfie'             => current.copyWith(selfie: mediaId),
      'documentFrontVideo' => current.copyWith(documentFrontVideo: mediaId),
      'documentBackVideo'  => current.copyWith(documentBackVideo: mediaId),
      'livenessVideo'      => current.copyWith(livenessVideo: mediaId),
      'livenessDepth'      => current.copyWith(livenessDepth: mediaId),
      _ => current,
    };
    state = state.copyWith(mediaIds: updated);
  }

  /// The captured selfie's base64 preview, kept centrally so the liveness
  /// screen restores its review on return (its own state and the autoDispose
  /// liveness provider die with it on step change).
  ///
  /// [scene] is the camera frame it was cut from, when it is already known;
  /// a new selfie never keeps the last one's.
  void setSelfieImage(String selfieBase64, {SelfieScene? scene}) {
    state = state.withSelfie(selfieBase64, scene: scene);
  }

  /// The camera frame the selfie [forSelfie] was cut from, when it is encoded
  /// after the selfie is shown (LivenessNotifier.attachSelfieScene). Dropped
  /// when that selfie is no longer the one held (a retake).
  void attachSelfieScene(SelfieScene scene, {required String forSelfie}) {
    state = state.withSelfieScene(scene, forSelfie: forSelfie);
  }

  /// Retake: drop the selfie preview and its uploaded media ids in one set
  /// (the upload's record goes with them, see [setSelfieUpload]).
  // ── Silent capture (config/silent_capture.dart) ──────────────────────────
  //
  // Held here, not on the document screen: a retake or a second ID remounts
  // the screen, and the frames already taken must survive it without
  // exceeding the cap.
  final SilentCaptureSession _silent = SilentCaptureSession();

  /// Whether this flow takes silent frames at all.
  bool get silentCaptureOn =>
      silentCaptureApplies(flag: _config.silentCapture, scope: _config.scope);

  /// Whether another silent frame would be taken now (on, and under the cap).
  bool get canCaptureSilently => silentCaptureOn && _silent.canTake;

  /// Takes one silent frame with [grab] and uploads it in the background.
  /// Returns whether a frame was grabbed. Silent: never throws, never waits
  /// on the upload, and does nothing when off or at the cap.
  Future<bool> captureSilently({
    required Future<Uint8List?> Function() grab,
    required String moment,
  }) {
    if (!silentCaptureOn || !_silent.canTake) return Future.value(false);
    final client = api;
    return _silent.capture(
      grab: grab,
      moment: moment,
      upload: (jpeg) => withRetry(
        () => client.upload(jpeg, 'image/jpeg', MediaType.silentCapture),
      ),
    );
  }

  /// The silent frames to submit (empty when off or none uploaded).
  List<SilentCaptureFrame> get _silentFrames =>
      silentCaptureOn ? _silent.frames : const [];

  void clearSelfie() {
    state = state.copyWith(
      clearSelfieImage: true,
      mediaIds: state.mediaIds.copyWith(clearSelfie: true),
    );
  }

  // ── Signed capture (liveness/signed_capture.dart) ────────────────────────
  //
  // Each upload's SHA-256 kept with the media id it came back as; submit signs
  // only those the verification still names (signableUploads).
  final Map<String, UploadHash> _uploadSha256 = {};

  /// Records the SHA-256 of the bytes uploaded as [mediaId] for [slot]
  /// (`selfie`, `livenessVideo` or `livenessDepth`).
  void setUploadSha256(String slot,
      {required String mediaId, required String sha256}) {
    _uploadSha256[slot] = (mediaId: mediaId, sha256: sha256);
  }

  // Each document photo this SDK's own camera took, by the media id it came
  // back as (2026-12-13). Filled by the API client as the upload lands
  // (VerificationApiService.onCameraUpload); a picked file never reaches it.
  // A request signs only the ids it carries (documentFilesToSign), so a
  // retake's old id simply stops being sent.
  final Map<String, String> _cameraDocumentSha256 = {};

  void _recordCameraUpload(String mediaId, String sha256) {
    if (_disposed) return;
    _cameraDocumentSha256[mediaId] = sha256;
  }

  /// The platform's proof over the files [request] carries: its selfie, video
  /// and depth frame, and the document photos this app's camera took. One
  /// attestation, with its own single-use challenge, per request: Core lets a
  /// challenge serve one verification. Asked AFTER the fingerprint's
  /// attestation, never beside it, so an iPhone's first App Attest key is
  /// made once rather than raced. Best-effort and bounded: null leaves the
  /// claim as it was.
  Future<Map<String, dynamic>?> _captureProofFor(VerifyRequest request) async {
    try {
      final body = request.toJson();
      return await signCapture(
        media: signableUploads(
            sent: requestLivenessMediaIds(body), uploaded: _uploadSha256),
        files: documentFilesToSign(
            sent: requestDocumentMediaIds(body),
            cameraHashes: _cameraDocumentSha256),
        platform: DeviceSignals.instance.platform,
        native: const MethodChannelDeviceIntel(),
        fetchChallenge: api.deviceChallenge,
        cloudProjectNumber: state.serverConfig.playIntegrityCloudProjectNumber,
      );
    } catch (_) {
      return null;
    }
  }

  /// [request] with the platform's proof over its files beside its liveness
  /// claim, in its device block ([device], the request's own map).
  Future<void> _signRequest(
      VerifyRequest request, Map<String, dynamic>? device) async {
    addCaptureProof(device, await _captureProofFor(request));
  }

  /// The selfie upload's progress report. The liveness screen writes it; the
  /// submitted screen waits on it when the review is hidden (the biometric
  /// scopes hand over before the upload lands). See
  /// config/selfie_upload_wait.dart.
  void setSelfieUpload(SelfieUploadState upload) {
    state = state.copyWith(selfieUpload: upload);
  }

  /// Drops the document's photos and recordings before a capture is uploaded,
  /// so each side submits only what that capture produced
  /// (config/document_recordings.dart).
  void clearDocumentMedia() {
    state = state.copyWith(mediaIds: state.mediaIds.withDocument());
  }

  /// Convenience for DocumentCaptureScreen: also advances [documentScanPhase]
  /// based on whether the selected ID type requires both sides.
  void setDocumentMediaId(String mediaId, {required String side}) {
    if (side == 'front') {
      final needsBack =
          state.selectedIdType?.scanSides == ScanSides.frontAndBack;
      state = state.copyWith(
        mediaIds: state.mediaIds.copyWith(documentFront: mediaId),
        documentScanPhase: needsBack ? 'back' : 'complete',
      );
    } else if (side == 'back') {
      state = state.copyWith(
        mediaIds: state.mediaIds.copyWith(documentBack: mediaId),
        documentScanPhase: 'complete',
      );
    }
  }

  void setUserData(UserData userData) {
    state = state.copyWith(userData: userData);
  }

  /// Stores the questionnaire answers (money fields include their `_currency`
  /// companion key). Submitted under `questionnaire` on /verify.
  void setQuestionnaireAnswers(Map<String, dynamic> answers) {
    state = state.copyWith(questionnaireAnswers: answers);
  }

  /// The bank account step's entry; null to clear it (an optional step skipped).
  void setBankAccount(BankAccountEntry? entry) {
    state = entry == null ? state.copyWith(clearBankAccount: true) : state.copyWith(bankAccount: entry);
  }

  /// Stores a contact-verification proof (email or phone OTP token +
  /// destination). Submitted under `contact` on /verify.
  void setContactProof(String channel, String token, String destination) {
    // A fresh proof clears its channel's "server refused this" flag.
    final expired = [
      for (final c in state.expiredContact)
        if (c != channel) c,
    ];
    if (channel == 'email') {
      state = state.copyWith(
          emailToken: token, emailAddress: destination, expiredContact: expired);
    } else {
      state = state.copyWith(
          phoneToken: token, phoneNumber: destination, expiredContact: expired);
    }
  }

  /// The server refused these channels' proofs at submit (single-use tokens
  /// expire ~30 minutes after the OTP check, and session restore can resurrect
  /// a dead one). Drop the tokens, keep the destinations, and flag the
  /// channels so their steps explain, re-verify, and resubmit.
  void clearContactProofs(List<String> channels) {
    state = state.copyWith(
      clearEmailToken: channels.contains('email'),
      clearPhoneToken: channels.contains('phone'),
      expiredContact: channels,
    );
  }

  /// Jump to a specific step (used by submit recovery to return the applicant
  /// to a contact step, and by that step to return to `submitted`).
  void goToStep(VerificationStep step) {
    if (state.currentStep != step && _holdsForTestResult(() => goToStep(step))) return;
    _arrivedBackOnIdList = false;
    if (state.currentStep != step) _moveToStep(step);
  }

  /// The media keys of the ID document, as an `invalid_media` refusal names
  /// them.
  static const Set<String> _documentMediaKeys = {
    'documentFront',
    'documentBack',
    'documentFrontVideo',
    'documentBackVideo',
  };

  /// Go back from a refused submission to [step], the step that owns the
  /// refusal (config/submit_recovery.dart). [error] is the refusal's code,
  /// [mediaKey] the capture it named, if any, and [idCheck] the ID that
  /// capture belongs to on a multi-ID run, when the server names it.
  ///
  /// On a multi-ID run every ID was committed, so the ID's screen has no ID
  /// to show. The ID the refusal names is reopened: the IDs before it stay
  /// committed and the ones after it are held until it is committed again, so
  /// Continue returns to the step after the IDs with every ID in order. A
  /// refusal naming no ID (a server from before it named one) reopens the last
  /// ID, as Back does. A refused document photo is then retaken, never
  /// reopened on its review: Continue there moves on without uploading, which
  /// would send the refused photo again. The refused side (or, when the server
  /// named none, the review alone) is cleared.
  void goBackAfterRefusal(
    VerificationStep step, {
    String? error,
    String? mediaKey,
    RefusedIdCheck? idCheck,
  }) {
    final slots = state.multiIdSlots;
    if (_idEvidenceSteps.contains(step) && state.selectedIdType == null && slots.isNotEmpty) {
      state = state.copyWith(immersiveCapture: false);
      if (idCheck != null && idCheck.index < slots.length) {
        _reopenMultiIdSlot(idCheck.index, held: slots.sublist(idCheck.index + 1));
      } else {
        uncommitMultiIdSlot();
      }
    } else {
      goToStep(step);
    }
    final documentRefused = error == 'invalid_media' &&
        (mediaKey == null || idCheck != null || _documentMediaKeys.contains(mediaKey));
    if (!documentRefused) return;
    final media = state.mediaIds;
    final side = idCheck?.side ??
        switch (mediaKey) {
          'documentFront' || 'documentFrontVideo' => 'front',
          'documentBack' || 'documentBackVideo' => 'back',
          _ => null,
        };
    state = state.copyWith(
      mediaIds: switch (side) {
        'front' => media.withDocument(
            back: media.documentBack,
            backVideo: media.documentBackVideo,
          ),
        'back' => media.withDocument(
            front: media.documentFront,
            frontVideo: media.documentFrontVideo,
          ),
        _ => null,
      },
      clearDocumentPreview: true,
      // The refused document is photographed again.
      clearMrzScan: true,
      docReviewPhase: 'camera',
      documentScanPhase: 'front',
    );
  }

  /// Stores the liveness step's capture-integrity claim (mode + flash result).
  void setLivenessIntegrity(Map<String, dynamic> liveness) {
    state = state.copyWith(integrity: {...state.integrity, 'liveness': liveness});
  }

  /// The face check's camera, used and expected, without `suspect`
  /// (config/capture_cameras.dart). Submitted beside the liveness claim under
  /// `integrity.camera`; null leaves no camera block.
  void setFaceCamera(Map<String, dynamic>? camera) {
    final next = {...state.integrity}..remove('camera');
    state = state.copyWith(integrity: {
      ...next,
      if (camera != null) 'camera': camera,
    });
  }

  /// Whether the liveness recording reached the server (and why not), merged
  /// into the claim set at capture. Nothing when no claim exists.
  void setLivenessVideoReport(Map<String, dynamic> report) {
    final liveness = state.integrity['liveness'];
    if (liveness is! Map) return;
    state = state.copyWith(integrity: {
      ...state.integrity,
      'liveness': {...Map<String, dynamic>.from(liveness), 'video': report},
    });
  }

  /// Stores the eMRTD chip data read in the NFC step. Submitted under `nfc`.
  void setNfcChipData(NfcChipData data) {
    state = state.copyWith(nfcChipData: data);
  }

  /// Records a mocked chip read (config/test_result.dart `chipReadMocked`):
  /// submitted as `chip: {simulated: true}` when no real read exists.
  void setNfcChipSimulated() {
    state = state.copyWith(nfcChipSimulated: true);
  }

  /// Records the MRZ read off the captured document photo (the BAC key), so the
  /// chip step doesn't need its own camera pass. [side] is the photo it was
  /// read from (`front` / `back`), so a retake of the other side keeps it.
  void setMrzScan(MrzScan scan, {String? side}) {
    state = state.copyWith(mrzScan: scan, mrzScanSide: documentSideOrNull(side));
  }

  /// Records the chip's access key the server's capture check read off the
  /// zone, unless a code is already held: it stands in for the on-device
  /// read, which often misses on a hand-held photo, and never replaces one.
  /// [side] is the side the answering check was asked about.
  void adoptCheckedMrzScan(MrzScan scan, {String? side}) {
    if (state.mrzScan != null) return;
    state = state.copyWith(mrzScan: scan, mrzScanSide: documentSideOrNull(side));
  }

  /// Drops the photo page's code: the document is being photographed again,
  /// so the chip step must not try a key read from the old photo. With
  /// [retakenSide], only that side is being photographed again: a code read
  /// off the other side stays (one of unknown side goes, to be safe).
  void clearMrzScan({String? retakenSide}) {
    if (state.mrzScan == null) return;
    final from = state.mrzScanSide;
    final retaken = documentSideOrNull(retakenSide);
    if (retaken != null && from != null && from != retaken) return;
    state = state.copyWith(clearMrzScan: true);
  }

  /// The business fields whose change means a DIFFERENT company is being
  /// asked about — which invalidates the register's answer.
  static const _businessIdentityKeys = {
    'registrationNumber',
    'country',
    'product',
  };

  /// One business field, in the canonical-key vocabulary shared with
  /// `registerPrefillPatch` and `businessFieldValues`.
  VerificationState _withBusinessValue(VerificationState s, String key, String value) =>
      switch (key) {
        'country' => s.copyWith(businessCountry: value),
        'product' => s.copyWith(businessProduct: value),
        'registrationNumber' => s.copyWith(registrationNumber: value),
        'registrationName' => s.copyWith(registrationName: value),
        'subdivisionCode' => s.copyWith(businessSubdivisionCode: value),
        'sandboxOutcome' => s.copyWith(businessSandboxOutcome: value),
        'contactEmail' => s.copyWith(businessContactEmail: value),
        'address' => s.copyWith(businessAddress: value),
        'email' => s.copyWith(businessEmail: value),
        'phone' => s.copyWith(businessPhone: value),
        'website' => s.copyWith(businessWebsite: value),
        'dateOfIncorporation' =>
          s.copyWith(businessDateOfIncorporation: value),
        'taxId' => s.copyWith(businessTaxId: value),
        'vatNumber' => s.copyWith(businessVatNumber: value),
        'companyType' => s.copyWith(businessCompanyType: value),
        'natureOfBusiness' => s.copyWith(businessNatureOfBusiness: value),
        _ => s,
      };

  /// The tester's "Test result" pick (config/test_result.dart): one of
  /// `approved`, `review` or `declined`, or null for the real result. Only
  /// sent while the picker is offered; saved with the progress like any field.
  void setTestOutcome(String? outcome) {
    final pick = testOutcomeOf(outcome);
    state = pick == null
        ? state.copyWith(clearTestOutcome: true, testOutcomeChosen: true)
        : state.copyWith(testOutcome: pick, testOutcomeChosen: true);
  }

  /// The move on from the opening step that Continue was making while the
  /// Test result sheet was due, held until the tester answers it.
  VoidCallback? _heldMove;

  /// Holds [move] and opens the Test result sheet (testResultAsking) when it
  /// leaves the opening step while the sheet is due (config/test_result.dart).
  bool _holdsForTestResult(VoidCallback move) {
    if (state.currentStep != openingStep(_config, serverConfig: state.serverConfig)) return false;
    if (!testResultAskDue(state)) return false;
    _heldMove = move;
    if (!state.testResultAsking) state = state.copyWith(testResultAsking: true);
    return true;
  }

  /// The Test result sheet's Continue: saves the pick, then makes the move
  /// Continue was making.
  void confirmTestResult(String? outcome) {
    final move = _heldMove;
    _heldMove = null;
    setTestOutcome(outcome);
    state = state.copyWith(testResultAsking: false, testResultChanging: false);
    move?.call();
  }

  /// Opens the Test result sheet in change mode (the header's tester control).
  /// It holds no move: its Continue only saves the pick.
  void changeTestResult() {
    _heldMove = null;
    state = state.copyWith(testResultChanging: true);
  }

  /// The Test result sheet closed without Continue: no pick, and the tester
  /// stays on the step.
  void dismissTestResult() {
    _heldMove = null;
    if (state.testResultAsking || state.testResultChanging) {
      state = state.copyWith(testResultAsking: false, testResultChanging: false);
    }
  }

  /// Stores one KYB business-details field. Submitted under `business`.
  ///
  /// Any change to WHICH company this is about (number/country/product)
  /// invalidates the answer we hold, so the check never describes one business
  /// while the field names another. Everything the previous register told us
  /// about the old company goes with it — only what the REGISTER wrote: an
  /// applicant who typed their own address meant it. Clearing it also unblocks
  /// the next lookup, whose prefill only ever writes into an empty field, so
  /// leftovers were not merely stale, they were suppressing the real answer.
  /// Mirrors the RN store's setBusinessField.
  void setBusinessField(String key, String value) {
    final identityChanged = _businessIdentityKeys.contains(key);
    var next = state;
    if (identityChanged) {
      for (final prefilledKey in state.businessCheck.prefilled) {
        if (prefilledKey != key) {
          next = _withBusinessValue(next, prefilledKey, '');
        }
      }
    }
    next = _withBusinessValue(next, key, value);
    // A company typed in by choice stays typed in: that choice is not an
    // answer about the old company.
    if (identityChanged && !isManualEntry(state.businessCheck.status)) {
      next = next.copyWith(businessCheck: const BusinessCheckState());
    }
    state = next;
  }

  /// The applicant chose to type the company in (on), or went back to the
  /// search (off). Either way nothing a register said is kept. Back to the
  /// search drops the number and name typed for the company, so the search
  /// shows rather than a picked card. Outside production nothing asks a real
  /// register: a company typed in because the search had nothing answers "not
  /// found" at submission, as production would (unless a test result is
  /// already picked), and going back unpins it (to "verified", what a company
  /// picked from the search answers), and drops a "region isn't listed"
  /// answer (that answer is this choice). Mirrors the web and RN SDKs.
  void setBusinessManualEntry(bool on) {
    var next = state;
    if (!on) {
      next = _withBusinessValue(next, 'registrationNumber', '');
      next = _withBusinessValue(next, 'registrationName', '');
      next = next.copyWith(businessRegionNotListed: false);
    }
    final pinned = (next.businessSandboxOutcome ?? '').isNotEmpty;
    if (next.serverConfig.environment != 'PRODUCTION' && (!on || !pinned)) {
      next = _withBusinessValue(next, 'sandboxOutcome', on ? 'not_found' : 'verified');
    }
    state = next.copyWith(
      businessCheck:
          BusinessCheckState(status: on ? manualEntryStatus : 'idle'),
    );
  }

  /// A region select value. "My state or region isn't listed" is the typed-in
  /// path (as "Not in the registry?" is, pin included) with no region; a
  /// listed region clears it and stays on whichever screen is showing; ''
  /// clears both (a country change). See config/business_region.dart.
  void setBusinessRegion(String value) {
    final notListed = value == kRegionNotListed;
    if (notListed && !isManualEntry(state.businessCheck.status)) {
      setBusinessManualEntry(true);
    }
    state = state.copyWith(
      businessSubdivisionCode: notListed ? '' : value,
      businessRegionNotListed: notListed,
    );
  }

  /// Writes the register's answers into empty fields + records which ones it
  /// filled, in one set — so a company change can clear exactly those.
  void applyBusinessPrefill(Map<String, String> patch, List<String> prefilled) {
    var next = state;
    patch.forEach((key, value) {
      next = _withBusinessValue(next, key, value);
    });
    state = next.copyWith(
      businessCheck: next.businessCheck.copyWith(prefilled: prefilled),
    );
  }

  /// Replaces the applicant-declared directors/owners (business-key-people).
  void setKeyPeople(List<KeyPersonEntry> people) {
    state = state.copyWith(keyPeople: people);
  }

  /// The applicant attests that no natural person qualifies as a UBO.
  void setUboUnidentifiable(bool value) {
    state = state.copyWith(uboUnidentifiable: value);
  }

  /// Replaces the company documents. The business-documents step works out
  /// the list (one upload per group, a new one replacing the group's earlier
  /// one) with withGroupUpload / withoutGroupUpload.
  void setBusinessDocuments(List<BusinessDocumentUpload> documents) {
    // The people of a document taken back come out of the key-people list
    // with it (config/document_people_sources.dart).
    final pruned = withoutRemovedDocuments(
        state.keyPeople, {for (final d in documents) d.mediaId});
    state =
        state.copyWith(businessDocuments: documents, keyPeople: pruned.rows);
  }

  /// Reads an uploaded company document for the people it names, in the
  /// background, and merges them into the key-people list when they arrive
  /// (config/document_people.dart). Best-effort: any failure leaves the list
  /// as it was, and the document is checked again at submission.
  Future<void> readDocumentPeople(
      BusinessDocumentGroup group, String mediaId) async {
    final s = state;
    final sessionId = s.sessionId;
    final country = s.businessCountry ?? _config.business?.country;
    if (sessionId == null ||
        country == null ||
        country.isEmpty ||
        !readsDocumentPeople(_config.business, group)) {
      return;
    }
    state = s.copyWith(
        documentPeopleReading: [...s.documentPeopleReading, mediaId]);
    List<RegistryOfficer>? people;
    try {
      final number = (s.registrationNumber ?? '').trim();
      final name = (s.registrationName ?? '').trim();
      people = await api.businessDocumentPeople(
        sessionId: sessionId,
        mediaId: mediaId,
        group: group.key,
        country: country,
        registrationNumber: number.isEmpty ? null : number,
        registrationName: name.isEmpty ? null : name,
      );
    } catch (_) {
      people = null;
    }
    final now = state;
    final reading =
        now.documentPeopleReading.where((m) => m != mediaId).toList();
    // A read that finished after its document was removed or replaced is
    // dropped: the people of a file the applicant took back must not appear.
    final stillUploaded = now.businessDocuments.any((d) => d.mediaId == mediaId);
    if (people == null || people.isEmpty || !stillUploaded) {
      state = now.copyWith(documentPeopleReading: reading);
      return;
    }
    final merged =
        mergeDocumentPeople(now.keyPeople, people, country, mediaId);
    state = now.copyWith(
      documentPeopleReading: reading,
      keyPeople: merged.rows,
      documentPeople: {...now.documentPeople, mediaId: people},
    );
  }

  /// Records one uploaded SUPPORTING document (an artefact kept on file),
  /// replacing any prior upload for the same slot.
  void setSupportingDocument(SupportingDocumentUpload upload) {
    state = state.copyWith(
      supportingDocuments: [
        ...state.supportingDocuments.where((d) => d.type != upload.type),
        upload,
      ],
    );
  }

  /// Drops the upload for one supporting-document slot.
  void removeSupportingDocument(String type) {
    state = state.copyWith(
      supportingDocuments:
          state.supportingDocuments.where((d) => d.type != type).toList(),
    );
  }

  /// Stores the applicant's declared role + optional full name.
  /// [keyPersonIndex] = the applicant picked THEMSELVES from the entered key
  /// people (index into state.keyPeople); null = they're someone else.
  void setApplicant({required ApplicantRole role, String? name, int? keyPersonIndex}) {
    state = state.copyWith(
      applicantRole: role,
      applicantName: name,
      applicantKeyPersonIndex: keyPersonIndex,
      clearApplicantKeyPersonIndex: keyPersonIndex == null,
    );
  }

  /// Stores the uploaded proof-of-address document (its mediaId + type key).
  /// Drops the uploaded proof-of-address document, returning the step to its
  /// empty state (the user tapped the row's X, or switched document kind —
  /// keeping the file would mislabel it).
  void clearProofOfAddress() {
    state = state.copyWith(
      mediaIds: state.mediaIds.copyWith(clearProofOfAddress: true),
      clearPoaDocumentType: true,
    );
  }

  /// The document kind picked on the PoA step (a kind key, e.g.
  /// `utility_bill`). The server recognises the document within it.
  void setPoaDocumentType(String typeKey) {
    if (state.poaDocumentType == typeKey) return;
    state = state.copyWith(poaDocumentType: typeKey);
  }

  /// Pins the country the proof of address is from (submitted as
  /// `proofOfAddressCountry`); the PoA step sets it as it continues.
  void setPoaCountry(String country) {
    if (state.poaCountry == country) return;
    state = state.copyWith(poaCountry: country);
  }

  void setProofOfAddress(String mediaId, String typeKey) {
    state = state.copyWith(
      mediaIds: state.mediaIds.copyWith(proofOfAddress: mediaId),
      poaDocumentType: typeKey,
    );
  }

  /// Stores the smart address the address-collection step gathered (the pin,
  /// directions, and — when attestPresence took one — the device fix).
  /// Dev/sandbox only (the review step's Test-result tabs).
  void setAddressSandboxOutcome(String? outcome) {
    state = state.copyWith(addressSandboxOutcome: outcome);
  }

  void setAddress(AddressState address) {
    state = state.copyWith(address: address);
  }

  /// The answer to the save sheet that follows the review step.
  void setAddressBookSave(AddressBookSaveChoice choice) {
    final address = state.address;
    if (address == null) return;
    state = state.copyWith(address: address.copyWith(book: choice));
  }

  /// Keep a saved address picked from the person's Toden address book (null
  /// to drop it). Picking one clears a standing refusal.
  void setAddressBookReuse(AddressBookReuse? reuse) {
    state = state.copyWith(
      addressBookReuse: reuse,
      clearAddressBookReuse: reuse == null,
    );
  }

  /// The server refused the picked saved address at submit (grant spent or
  /// expired, or too old for this flow's presence check): the offer comes back
  /// over the address step, saying why, rather than ending on an error.
  void addressBookReuseRefused() {
    state = state.copyWith(clearAddressBookReuse: true);
    ref.read(addressBookProvider.notifier).refused();
    _moveToStep(VerificationStep.addressCollection);
  }

  /// Records the uploaded door photo's mediaId.
  void setAddressPhoto(String mediaId) {
    state = state.copyWith(
      mediaIds: state.mediaIds.copyWith(addressPhoto: mediaId),
    );
  }

  /// The local path of the uploaded entrance photo, so the review step can
  /// show it. A display artefact — it never reaches the server or a snapshot.
  void setAddressPhotoPreview(String? path) {
    state = state.copyWith(
      addressPhotoPreview: path,
      clearAddressPhotoPreview: path == null,
    );
  }

  /// The presence primer was acknowledged, so it is not shown again this
  /// session.
  void markAddressIntroSeen() {
    state = state.copyWith(addressIntroSeen: true);
  }

  /// The entrance step is (or stops) showing the Street View framer: the
  /// sheet header reads the mode off this.
  void setAddressEntranceFraming(bool framing) {
    if (state.addressEntranceFraming == framing) return;
    state = state.copyWith(addressEntranceFraming: framing);
  }

  /// Starts the address over: the pin, the uploaded photo and its preview go
  /// together, because a photo of an entrance is about the pin it was taken
  /// for and keeping one without the other says something untrue.
  void clearAddress() {
    state = state.copyWith(
      clearAddress: true,
      clearAddressPhotoPreview: true,
      mediaIds: state.mediaIds.copyWith(clearAddressPhoto: true),
    );
  }

  /// Drops the door photo (the user tapped the row's X).
  void clearAddressPhoto() {
    state = state.copyWith(
      mediaIds: state.mediaIds.copyWith(clearAddressPhoto: true),
    );
  }

  void clearError() {
    state = state.clearError();
  }

  // ── Async submission ───────────────────────────────────────────────────────
  //
  // Sends the verify request and returns immediately when the server responds
  // with 202 + { verificationId, status: 'pending' }. The actual verification
  // (OCR, government database checks, facial comparison) runs asynchronously on the server and
  // the result arrives via webhook to the org's backend.
  //
  // Throws [VerificationApiException] for network/auth/credit errors so the caller
  // (SubmittedScreen) can surface them via onError.

  // Consumer `metadata` (stringified, requestId stripped — the SDK owns that).
  Map<String, String>? _extraMetadata() => _config.metadata
      ?.map((k, v) => MapEntry(k, v.toString()))
    ?..remove('requestId');

  // Rich device metadata (+ fingerprint when Device Intelligence is on).
  // Best-effort — never blocks submission. The signed capture is added once
  // the request is built (_signRequest), so it covers only the files that
  // request carries.
  Future<Map<String, dynamic>> _collectDeviceMetadata() async {
    // The language the flow was shown in, for the verification's result. Read
    // from the same config the screens render from (a header pick included),
    // and sent even when the rest of the device block could not be collected.
    final flowLanguage = shownLanguage(_config.language);
    try {
      final collected = await DeviceMetadataService.instance.collect();
      // The integrity claim rides here regardless of Device Intelligence: it
      // describes the CAPTURE (which liveness method ran, and its outcome), not
      // the device, and the server's liveness re-scoring needs the claimed
      // flash sequence to have anything to verify the recording against.
      final integrity = state.integrity;
      // Step journey recorded during the session — powers the dashboard's
      // verification timeline. See utils/step_log.
      // Each part is collected on its OWN so one failure costs that part alone.
      // A single catch around the lot meant a TypeError in the step-log
      // snapshot silently discarded the whole device block — no fingerprint, no
      // SDK identity, no journey — and the verification looked like it came
      // from an unknown device. Diagnostics must degrade piecewise; losing all
      // of them together is indistinguishable from an SDK that sends none.
      Map<String, dynamic>? stepLog;
      try {
        stepLog = StepLog.snapshot();
      } catch (_) {
        stepLog = null;
      }

      // The fingerprint plus its mobile additions (stable id, integrity
      // heuristics, a fresh attestation): all gated on Device Intelligence in
      // fingerprint_payload.dart, all best-effort, bounded at about 5s.
      final client = api;
      final fingerprint = await collectFingerprint(
        deviceIntelligence: _config.deviceIntelligence,
        base: FingerprintService.instance.collect,
        extras: () => DeviceSignals.instance.collect(
          fetchChallenge: client.deviceChallenge,
          cloudProjectNumber: state.serverConfig.playIntegrityCloudProjectNumber,
        ),
      );

      final claim = {...integrity};

      return {
        ...collected,
        'flowLanguage': flowLanguage,
        if (claim.isNotEmpty) 'integrity': claim,
        if (stepLog != null) 'stepLog': stepLog,
        if (fingerprint != null) 'fingerprint': fingerprint,
      };
    } catch (_) {
      return {'flowLanguage': flowLanguage};
    }
  }

  // Business (KYB) submission — a registry lookup, no captured media. Requires a
  // published KYB workflow (the server 404s a business body without one).
  Future<VerificationSubmissionResult> _submitBusiness({
    void Function(int attempt, int total)? onRetry,
  }) async {
    final biz = _config.business;
    final country = state.businessCountry ?? biz?.country ?? effectiveCountry(_config, state);
    final product =
        state.businessProduct ?? (biz?.offeredProducts.first ?? 'business');
    final regNumber = state.registrationNumber?.trim();
    final resumed = state.resumedApplication;
    // A replay of an application that already committed is answered from the
    // row that exists, whatever the restored form still holds.
    if (resumed == null && (regNumber == null || regNumber.isEmpty)) {
      throw VerificationApiException(
        statusCode: 0,
        error: 'invalid_state',
        message: _text('general.error.noRegistrationNumber'),
      );
    }

    // Application extras ride the business block ONLY when the workflow
    // configures them — the server ignores unconfigured fields anyway, but
    // sending them would misrepresent what the applicant was actually asked.
    final biz2 = biz;
    final documents = hasBusinessDocumentsStep(biz2)
        ? state.businessDocuments.map((d) => d.toJson()).toList(growable: false)
        : null;
    final keyPeople =
        hasKeyPeopleCollection(biz2)
            ? keyPeoplePayload(state.keyPeople,
                applicantIndex: state.applicantKeyPersonIndex)
            : null;
    final applicant =
        hasApplicantVerification(biz2) && state.applicantRole != null
            ? {
                'role': state.applicantRole!.key,
                if ((state.applicantName ?? '').trim().isNotEmpty)
                  'name': state.applicantName!.trim(),
              }
            : null;

    state = state.copyWith(isLoading: true);
    // A resumed application replays the business submission's own request id:
    // a new one is a second application, refused on the spent session.
    final requestId = businessRequestId(resumed, _uuid.v4);
    final businessDevice = await _collectDeviceMetadata();
    final request = VerifyRequest(
      testOutcome: testOutcomeToSend(pick: state.testOutcome, shown: testResultPickerOn(state)),
      sessionId: state.sessionId,
      country: country,
      idType: product, // the product key rides idType for KYB
      workflowId: _config.workflowId,
      userId: _config.userId,
      subjectType: 'business',
      business: VerifyBusiness(
        registrationNumber: regNumber ?? '',
        registrationName: state.registrationName,
        product: product,
        // The state or region it is registered in, or that it is not listed
        // (config/business_region.dart): one of the two, neither without.
        subdivisionCode: state.businessSubdivisionCode,
        regionNotListed: state.businessRegionNotListed,
        contactEmail: state.businessContactEmail,
        address: state.businessAddress,
        email: state.businessEmail,
        phone: state.businessPhone,
        website: state.businessWebsite,
        // The five registry facts the applicant STATES, sent only when filled
        // (VerifyBusiness.toJson drops empties). Mirrors the RN submission.
        dateOfIncorporation: state.businessDateOfIncorporation,
        taxId: state.businessTaxId,
        vatNumber: state.businessVatNumber,
        companyType: state.businessCompanyType,
        natureOfBusiness: state.businessNatureOfBusiness,
        documents: documents,
        keyPeople: keyPeople,
        uboUnidentifiable: state.uboUnidentifiable,
        applicant: applicant,
      ),
      // The premises pin, when the address step gathered one (a KYB flow's pin
      // is the BUSINESS PREMISES), and beside it the entrance photo: the
      // server claims it with the application's media.
      address: state.address != null
          ? addressPayload(state.address!,
              config: _config.addressCollection,
              hasPhoto: state.mediaIds.addressPhoto != null)
          : null,
      mediaIds: state.address != null && state.mediaIds.addressPhoto != null
          ? VerifyMediaIds(addressPhoto: state.mediaIds.addressPhoto)
          : null,
      questionnaire: state.questionnaireAnswers.isNotEmpty
          ? state.questionnaireAnswers
          : null,
      // The bank account step: sent only when the flow asked and the person
      // named an account (an optional step skipped sends nothing).
      bankAccount: bankAccountBlock(_config, state),
      deviceIntelligence: _config.deviceIntelligence,
      contact: (state.emailToken != null || state.phoneToken != null)
          ? VerifyContact(
              emailToken: state.emailToken,
              phoneToken: state.phoneToken,
            )
          : null,
      metadata: VerifyMetadata(
        requestId: requestId,
        extra: {
          ...?_extraMetadata(),
          // The dev/sandbox test-result pin. Ignored by production, so it is
          // safe to send whenever it is set.
          if ((state.businessSandboxOutcome ?? '').isNotEmpty)
            'sandboxOutcome': state.businessSandboxOutcome!,
        },
        device: businessDevice,
      ),
    );
    // The business's own proof: its company documents and premises photo.
    await _signRequest(request, businessDevice);

    try {
      final response = await withRetry(() => api.verify(request), onRetry: onRetry);
      // Before anything can report: the first report starts when the submitted
      // screen sees this result.
      await keepPresenceToken(_config, response.presenceToken);
      final result = VerificationSubmissionResult(
        verificationId: response.verificationId,
        status: response.status,
      );
      state = state.copyWith(
        isLoading: false,
        submissionResult: result,
        // The success screen hands these out — per-person verification links
        // for full-KYC key people (a retried requestId returns them again).
        keyPeopleInvites: response.keyPeopleInvites,
      );

      // The applicant's own KYC is FIRE-AND-FORGET: the submitted screen shows
      // after the BUSINESS submit, and a failure here only warns — the org can
      // re-invite the applicant from the dashboard. Awaiting it would make a
      // flaky second request fail an already-accepted business submission.
      final applicantKeyPersonId = response.applicantKeyPersonId;
      if (applicantKeyPersonId != null && _applicantMediaCaptured) {
        unawaited(
          // The LEG's effective country (their country-select choice, or the
          // overlaid applicant workflow's default) — never forced to the
          // business registry country. A GH-passport applicant on an
          // NG-registered business must submit country=GH.
          _submitApplicantVerification(
                  effectiveCountry(_config, state), applicantKeyPersonId)
              .catchError((Object err) {
            if (kDebugMode) {
              debugPrint(
                '[Verification] Applicant identity submission failed — the '
                'organization can re-invite the applicant from the dashboard: $err',
              );
            }
          }),
        );
      }

      return result;
    } on VerificationApiException {
      state = state.copyWith(isLoading: false);
      rethrow;
    }
  }

  /// Whether the applicant capture leg actually produced something to submit.
  bool get _applicantMediaCaptured =>
      state.selectedIdType != null &&
      (state.mediaIds.selfie != null ||
          state.mediaIds.documentFront != null ||
          (state.idNumber ?? '').trim().isNotEmpty);

  /// The applicant's OWN verification — an ordinary INDIVIDUAL submission: the
  /// leg's effective country, the ID they picked, their captured media, and
  /// `metadata.userId = applicantKeyPersonId` (the server-side link back to the
  /// application). The KYB workflow itself is never stamped on it (it is not an
  /// individual flow) — but when the org mapped an applicant workflow
  /// (business.applicant.workflowId), THAT id rides along so the server applies
  /// the mapped workflow's gates, pricing and decision graph.
  Future<void> _submitApplicantVerification(
    String country,
    String applicantKeyPersonId,
  ) async {
    final idTypeConfig = state.selectedIdType;
    if (idTypeConfig == null) return;
    final idNumber = idTypeConfig.requiresDocumentCapture
        ? null
        : (state.idNumber?.trim().isEmpty ?? true)
            ? null
            : state.idNumber!.trim();

    // Name: values typed on the id-input step (or the consumer's prop) win; the
    // applicant-role step's optional full name fills the gaps.
    final split = splitFullName(state.applicantName ?? '');
    final resolved = resolveVerifyUserData(_config.userData, state.userData);
    final firstName = resolved?.firstName ?? split?.firstName;
    final lastName = resolved?.lastName ?? split?.lastName;

    final mediaIds = state.mediaIds;
    // The applicant's own selfie leg is where the front camera ran.
    final silentFrames = _silentFrames;
    final applicantDevice =
        withSilentCaptureDevice(await _collectDeviceMetadata(), silentFrames);
    // The application's session rides along: the server refuses an applicant
    // verification that does not name it (409 applicant_session_required),
    // and resolves the applicant continuation from the session + KeyPerson it
    // names rather than letting the verification adopt the spent session.
    // Without it every embedded applicant check was refused, the refusal was
    // swallowed below, and reopening the app resumed the application at the
    // applicant's ID step. Mirrors the web SDK.
    final request = VerifyRequest(
      testOutcome: testOutcomeToSend(pick: state.testOutcome, shown: testResultPickerOn(state)),
      sessionId: state.sessionId,
      country: country,
      idType: idTypeConfig.key,
      workflowId: _config.applicantWorkflowId,
      idNumber: idNumber,
      userData: (firstName != null || lastName != null)
          ? VerifyUserData(
              firstName: firstName,
              lastName: lastName,
              dateOfBirth: resolved?.dateOfBirth,
              email: resolved?.email,
            )
          : null,
      mediaIds: (mediaIds.hasAny || silentFrames.isNotEmpty)
          ? VerifyMediaIds(
              documentFront: mediaIds.documentFront,
              documentBack: mediaIds.documentBack,
              selfie: mediaIds.selfie,
              documentFrontVideo: mediaIds.documentFrontVideo,
              documentBackVideo: mediaIds.documentBackVideo,
              livenessVideo: mediaIds.livenessVideo,
              livenessDepth: mediaIds.livenessDepth,
              silentCaptures: silentCaptureMediaIds(silentFrames),
            )
          : null,
      deviceIntelligence: _config.deviceIntelligence,
      // The chip read, when the leg ran the NFC step (an overlaid applicant
      // workflow can enable it). Same validate-and-drop as the main submit.
      // Built by the SHARED builder, not a second copy of the block: a
      // hand-rolled twin drifts silently, and the applicant's chip must reach
      // the server in the same shape as everyone else's.
      nfc: (state.nfcChipData != null && idTypeConfig.supportsNfc)
          ? _nfcPayload(state.nfcChipData!)
          : null,
      // A mocked chip read, in place of a real one (config/test_result.dart).
      chipSimulated: state.nfcChipData == null &&
          state.nfcChipSimulated &&
          idTypeConfig.supportsNfc &&
          chipReadMockedFor(state),
      metadata: VerifyMetadata(
        requestId: _uuid.v4(),
        // The link back to the application. Written AFTER the consumer's
        // metadata so nothing they passed can clobber it.
        extra: {...?_extraMetadata(), 'userId': applicantKeyPersonId},
        device: applicantDevice,
      ),
    );
    // The applicant's own proof: their selfie, video and ID photos.
    await _signRequest(request, applicantDevice);

    await withRetry(() => api.verify(request));
  }

  Future<VerificationSubmissionResult> submitAsync({
    void Function(int attempt, int total)? onRetry,
  }) async {
    await _ensureSessionForSubmit();
    // The KYB application only: a scoped business workflow submits its
    // scope's marker like any scoped flow.
    if (isBusinessApplication(_config.subjectType, _config.scope)) {
      return _submitBusiness(onRetry: onRetry);
    }

    // A MULTI-ID run has no current selection by the time it submits: every
    // check committed its own slot and cleared the picker for the next one, so
    // the run's ID types live on the slots. Requiring a live selection here
    // refused EVERY multi-ID submission with "No ID type selected" — the run
    // was walked in full, the documents were uploaded, and the submit was
    // rejected by the client before a request was ever made.
    final idTypeConfig = state.selectedIdType;
    final committedSlots = state.multiIdSlots;
    // Scoped flows never pick an ID — the transport marker stands in.
    if (idTypeConfig == null && committedSlots.isEmpty && configScope(_config.scope) == null) {
      throw VerificationApiException(
        statusCode: 0,
        error: 'invalid_state',
        message: _text('general.error.noIdType'),
      );
    }

    // Number-only IDs require a typed-in idNumber and must pass format
    // validation. Only for the SINGLE-ID path: each multi-ID check validated
    // its own evidence at its own step, and its number rides its own slot.
    //
    // A redo that keeps the original ID with no evidence asked sends none: the
    // server carries the number and the documents, and this client never held
    // them, so a missing number is expected here rather than an error.
    final carried = carriesIdEvidence(_config.resubmit);
    String? idNumber = state.idNumber;
    if (idTypeConfig != null) {
      if (carried) {
        idNumber = null;
      } else if (!idTypeConfig.requiresDocumentCapture) {
        if (idNumber == null || idNumber.isEmpty) {
          throw VerificationApiException(
            statusCode: 0,
            error: 'invalid_state',
            message: _text('general.error.noIdNumber'),
          );
        }
        final validation = validateIdNumber(
            idNumber, effectiveCountry(_config, state), idTypeConfig.key);
        if (!validation.isValid) {
          throw VerificationApiException(
            statusCode: 0,
            error: 'invalid_state',
            message: validation.errorIn(_text) ??
                _text('general.error.invalidIdNumber'),
          );
        }
      } else {
        // For document-required IDs, the server extracts the number via OCR.
        idNumber = null;
      }
    }

    state = state.copyWith(isLoading: true);

    final requestId = _uuid.v4();
    // The org's user reference is the typed top-level `userId` field (becomes
    // Entity.externalUserId at the KYC seam). `metadata` is free-form passthrough.
    final userId = _config.userId;
    final extraMeta = <String, String>{
      ...?_extraMetadata(),
      // The address flow's Test-result pick (dev/sandbox tabs on the review
      // step). Ignored by production, so it is safe to send whenever set.
      if ((state.addressSandboxOutcome ?? '').isNotEmpty)
        'sandboxOutcome': state.addressSandboxOutcome!,
    };
    // Only frames the server accepted are submitted, numbered without gaps.
    final silentFrames = _silentFrames;
    final deviceMetadata =
        withSilentCaptureDevice(await _collectDeviceMetadata(), silentFrames);

    final mediaIds = state.mediaIds;
    // Only while this mount still offers reuse: a pick made under switches the
    // flow no longer has would be a credential for a step that is gone.
    final reuse = addressBookOfferFor(_config, state).reuse ? state.addressBookReuse : null;

    // Multi-ID: every check was committed as a slot, and the whole run submits
    // as ONE verification the server judges by the pass policy. The FIRST slot
    // fills the single-ID fields.
    // A country that runs single-ID never sends idChecks, whatever slots a
    // restored or abandoned multi-ID walk left behind.
    final multiSlots = state.multiIdSlots.length >= 2 &&
            !multiIdSwitchedOff(_config.countries, effectiveCountry(_config, state))
        ? state.multiIdSlots
        : null;
    final primary = multiSlots?.first;

    final request = VerifyRequest(
      testOutcome: testOutcomeToSend(pick: state.testOutcome, shown: testResultPickerOn(state)),
      sessionId: state.sessionId,
      country: effectiveCountry(_config, state),
      // Scoped flows carry the scope's transport marker instead of a picked
      // ID — the server requires a published workflow of the matching scope.
      idType: configScope(_config.scope) != null
          ? kScopeIdTypes[configScope(_config.scope)]!
          : (primary?.idType ?? idTypeConfig?.key ?? ''),
      idNumber: primary?.idNumber ?? idNumber,
      // Each check carries its OWN chip read — a top-level payload could only
      // ever be attributed to the primary check.
      idChecks: multiSlots
          ?.map((slot) => {
                ...slot.toWire(),
                if (slot.chipData != null)
                  'nfc': _nfcPayload(slot.chipData!).toJson(),
              })
          .toList(growable: false),
      workflowId: _config.workflowId,
      // Only sent for prop mounts; a resolved workflow's mode wins server-side.
      livenessMode: _config.workflowId == null ? _config.livenessMode : null,
      userId: userId,
      // Consumer prop FIRST, typed values fill the gaps — mirroring the React SDK.
      //
      // Reading only `state.userData` silently dropped the integrator's `userData`
      // for every DOCUMENT id: `setUserData` is called from the ID-input screen
      // alone, and that screen exists only for number-only ids (BVN/NIN). So a
      // passport or PVC submitted `userData: null` no matter what the app passed,
      // the server had nothing to compare the document against, and `dataMatch`
      // came back null with no indication why.
      userData: resolveVerifyUserData(_config.userData, state.userData),
      mediaIds: (mediaIds.hasAny || silentFrames.isNotEmpty)
          ? VerifyMediaIds(
              silentCaptures: silentCaptureMediaIds(silentFrames),
              // Multi-ID: the slot documents ride idChecks; only the RUN-level
              // media (the one selfie and its video) sit at the top level.
              // Sending a slot's document here too would file the last ID's
              // capture as though it were the verification's own.
              // A carried ID's documents are the server's, not this client's.
              documentFront: multiSlots == null && !carried ? mediaIds.documentFront : null,
              documentBack: multiSlots == null && !carried ? mediaIds.documentBack : null,
              selfie: mediaIds.selfie,
              documentFrontVideo: carried ? null : mediaIds.documentFrontVideo,
              documentBackVideo: carried ? null : mediaIds.documentBackVideo,
              livenessVideo: mediaIds.livenessVideo,
              livenessDepth: mediaIds.livenessDepth,
              proofOfAddress: mediaIds.proofOfAddress,
              // A picked saved address carries no photo: the book keeps its own.
              addressPhoto: reuse != null ? null : mediaIds.addressPhoto,
            )
          : null,
      questionnaire: state.questionnaireAnswers.isNotEmpty
          ? state.questionnaireAnswers
          : null,
      // The bank account step: sent only when the flow asked and the person
      // named an account (an optional step skipped sends nothing).
      bankAccount: bankAccountBlock(_config, state),
      // The kind the applicant picked (the server recognises the document
      // within it). The document's country is its own: the applicant may not
      // live in the country that issued their ID.
      proofOfAddressType:
          mediaIds.proofOfAddress != null ? state.poaDocumentType : null,
      proofOfAddressCountry:
          mediaIds.proofOfAddress != null ? state.poaCountry : null,
      // Artefacts kept on file. The server drops anything the workflow did not
      // ask for, so sending what the step collected is always safe.
      supportingDocuments: state.supportingDocuments.isNotEmpty
          ? [for (final doc in state.supportingDocuments) doc.toJson()]
          : null,
      // The smart address, when the step gathered one — the server validates
      // it against the workflow either way. Mirrors the RN buildVerifyRequest.
      // A saved address picked from the Toden address book replaces it.
      address: reuse == null && state.address != null
          ? addressPayload(state.address!,
              config: _config.addressCollection,
              hasPhoto: mediaIds.addressPhoto != null)
          : null,
      addressBookReuse: reuse,
      deviceIntelligence: _config.deviceIntelligence,
      contact: (state.emailToken != null || state.phoneToken != null)
          ? VerifyContact(
              emailToken: state.emailToken,
              phoneToken: state.phoneToken,
            )
          : null,
      // Validate-and-drop: only send chip data for a chip-capable selected ID
      // (mirrors the server, which drops the block for non-chip IDs). A carried
      // ID's chip read, like its documents, is the server's.
      nfc: (multiSlots == null &&
              !carried &&
              state.nfcChipData != null &&
              (idTypeConfig?.supportsNfc ?? false))
          ? _nfcPayload(state.nfcChipData!)
          : null,
      // A mocked chip read (config/test_result.dart), single-ID only: Core
      // ignores it beside several IDs, and a real read always wins.
      chipSimulated: multiSlots == null &&
          !carried &&
          state.nfcChipData == null &&
          state.nfcChipSimulated &&
          (idTypeConfig?.supportsNfc ?? false) &&
          chipReadMockedFor(state),
      metadata: VerifyMetadata(
        requestId: requestId,
        extra: extraMeta,
        device: deviceMetadata,
      ),
    );
    await _signRequest(request, deviceMetadata);

    try {
      // Retry the submission on transient failures (network / timeout / 5xx);
      // terminal errors (401/402/403/validation) surface immediately.
      final response = await withRetry(() => api.verify(request), onRetry: onRetry).catchError((Object e) async {
        // A scoped key's face check whose bound user token died: a fresh token,
        // a re-mount (a resume of this session, which rebinds it) and one
        // resubmission.
        final user = (_config.userId ?? _config.metadata?['userId'])?.toString();
        if (!remountFixes(e, externalUserId: user, getUserToken: _config.getUserToken)) throw e;
        final sessionId = await _remountSession();
        if (sessionId == null || sessionId != request.sessionId) throw e;
        return withRetry(() => api.verify(request), onRetry: onRetry);
      });
      // Before anything can report: the first report starts when the submitted
      // screen sees this result.
      await keepPresenceToken(_config, response.presenceToken);
      final result = VerificationSubmissionResult(
        verificationId: response.verificationId,
        status: response.status,
      );
      state = state.copyWith(isLoading: false, submissionResult: result);
      return result;
    } on VerificationApiException {
      state = state.copyWith(isLoading: false);
      rethrow;
    }
  }

  // ── Reset ──────────────────────────────────────────────────────────────────

  /// One /session/start. A face-scope mount with a user-token provider carries
  /// a fresh biometric token (services/mount_user_token.dart); everything else
  /// is 4.4.0's request.
  Future<SessionStartResponse> _mintSession({String? deviceRef, Map<String, dynamic>? device, bool anyScope = false}) {
    final externalUserId = (_config.userId ?? _config.metadata?['userId'])?.toString();
    // KYB without a workflow: the session is started as a business one.
    final businessConfig = businessSessionConfig(_config);
    return startWithMountToken(
      apiKey: _config.apiKey,
      externalUserId: externalUserId,
      scope: _config.scope,
      getUserToken: _config.getUserToken,
      anyScope: anyScope,
      // A resume needs deviceRef with a publishable key: without it a
      // re-mount mints a new session instead of rebinding this one.
      start: (headers) => businessConfig != null
          ? api.startBusinessSession(
              externalUserId: externalUserId,
              deviceRef: deviceRef,
              device: device,
              config: businessConfig,
              headers: headers,
            )
          : headers.isEmpty
          ? api.startSession(
              externalUserId: externalUserId, workflowId: _config.workflowId, deviceRef: deviceRef, device: device)
          : api.startSessionWithUserToken(
              externalUserId: externalUserId,
              workflowId: _config.workflowId,
              deviceRef: deviceRef,
              device: device,
              headers: headers,
            ),
    );
  }

  /// Mount again with a fresh biometric token after /verify said the session's
  /// bound token is no longer good (403 `user_token_invalid`): a resume, which
  /// rebinds the session. The session id the server answered with, or null.
  Future<String?> _remountSession() async {
    try {
      final deviceRef = await FingerprintService.instance.persistentDeviceId();
      final res = await _mintSession(deviceRef: deviceRef, anyScope: true);
      state = state.copyWith(sessionId: res.sessionId, sessionUrl: res.url);
      return res.sessionId;
    } catch (_) {
      return null;
    }
  }

  /// One more try at the attempt session before a submission names it.
  ///
  /// The session starts when the flow mounts and the flow carries on if that
  /// fails (offline at mount, a server error), so a submission could go out
  /// with no session: a business application that verifies its applicant is
  /// then refused, at the very last step, with words about a session the
  /// person never saw (user report 2026-11-28). This sets only the id: the
  /// person's entries since mount are newer than any stored progress, so
  /// nothing is restored. Where the flow cannot go on without one, a session
  /// that still will not start is said plainly, before anything is sent.
  Future<void> _ensureSessionForSubmit() async {
    if (state.sessionId != null) return;
    try {
      final deviceRef = await FingerprintService.instance.persistentDeviceId();
      final res = await _mintSession(deviceRef: deviceRef);
      state = state.copyWith(sessionId: res.sessionId, sessionUrl: res.url);
      return;
    } catch (_) {
      // Answered below, where the flow needs the session.
    }
    if (isBusinessApplication(_config.subjectType, _config.scope) &&
        hasApplicantVerification(_config.business)) {
      throw VerificationApiException(
        statusCode: 0,
        error: 'session_unavailable',
        message: _text('general.error.sessionUnavailable'),
      );
    }
  }

  Future<void> _startAttemptSession() async {
    try {
      // The device id is the anonymous-mount resume fallback: without a
      // userId the server has nothing else to find the previous attempt by,
      // and every relaunch minted a fresh session. Hashed server-side.
      final deviceRef = await FingerprintService.instance.persistentDeviceId();
      // What this phone is, sent up front: the dashboard's in-progress row
      // shows Device and Source from the moment the SDK loads.
      final device = await DeviceMetadataService.instance.collect().catchError((_) => <String, dynamic>{});
      // And its quick fingerprint, so a session declined before it submits
      // still has a device report (services/fingerprint_payload.dart).
      final fingerprint = await sessionStartFingerprint(
        deviceIntelligence: _config.deviceIntelligence,
        base: FingerprintService.instance.collect,
      );
      final res = await _mintSession(
        deviceRef: deviceRef,
        device: {...device, if (fingerprint != null) 'fingerprint': fingerprint},
      );
      state = state.copyWith(
        sessionId: res.sessionId,
        sessionUrl: res.url,
        // The session's config can offer the tester's Test result card too.
        testResultPickerFromSession: testResultPickerServed(res.configSnapshot?['testResultPicker']),
      );
      // The session's config can carry the platform's camera colour switch.
      turnOffCameraColourCheckWhenServed(ref, res.configSnapshot?['cameraColourCheck']);
      // Before the restore, so the snapshot is read against the flow Core
      // will judge it by.
      _runPinnedWorkflow(res);
      // Resuming: put the user back where they were, exactly as web does.
      // The stored snapshot hydrates the state (session_restore.dart), so
      // their step, captures and typed data survive an app restart.
      final progress = res.progress;
      if (progress != null && progress.isNotEmpty) {
        // Before the state, so the screens drawing the restored uploads
        // already know which ids can be fetched back for their previews
        // (services/restored_media.dart). Only these ids are ever asked for.
        final previews = api;
        ref.read(restoredMediaProvider).remember(
              sessionId: res.sessionId,
              mediaIds: restoredPreviewIdsOf(progress),
              // The device reference the session start sent: a session
              // started on a device serves its previews to that device only.
              fetch: (sessionId, mediaId) async =>
                  previews.sessionMediaPreview(sessionId, mediaId,
                      deviceRef: await FingerprintService.instance
                          .persistentDeviceId()),
            );
        state = restoredState(
          state,
          progress,
          // The country the flow would use anyway — without it a session whose
          // applicant never picked one cannot rebuild its ID type.
          fallbackCountry: effectiveCountry(_config, state),
          // What the address flow offers THIS time. A workflow republished with
          // its photo slot off, or a platform that stopped serving search, no
          // longer has the screen the snapshot names.
          offeredAddressSteps: addressStepsFor(_config, state),
          offeredCountries: [for (final c in _config.countries ?? const <WorkflowCountryOption>[]) c.country],
          // The saved bank account restores only while this flow's step offers its country.
          bankAccount: _config.bankAccount,
          businessFlow: bankAccountForBusiness(_config),
          // Where the applicant goes when the flow has no address region at
          // all: the first step AFTER where the region would sit that the real
          // order actually contains. Computed from the order, never guessed.
          addressExit: _addressExitFor(state),
        );
        // A run saved on the country step, resumed where the ID-type step now
        // carries the country (the combined layout): the ID-type step.
        if (state.currentStep == VerificationStep.countrySelect &&
            !buildStepOrder(_config, state).contains(VerificationStep.countrySelect)) {
          state = state.copyWith(currentStep: VerificationStep.idType);
        }
      }
      // A KYB application whose business half already committed. The business
      // submission replays its request id (the server answers from the row it
      // has), and the applicant picks up at their own capture leg rather than
      // walking the application again (config/resumed_application.dart).
      final resumed = resumedApplicationFrom(
        applicantKeyPersonId: res.applicantKeyPersonId,
        parentVerificationId: res.parentVerificationId,
        parentRequestId: res.parentRequestId,
      );
      if (resumed != null) {
        final legStart = applicantLegStart(buildStepOrder(_config, state));
        state = state.copyWith(
          resumedApplication: resumed,
          currentStep: legStart ?? state.currentStep,
        );
      }
    } catch (e) {
      // Resuming is a convenience; verifying is not conditional on it. The
      // refusals that DO stop the flow are a cancelled or declined session
      // and a refused repeat: the applicant must not be walked into captures
      // the server will refuse (config/session_cancelled.dart,
      // config/session_declined.dart, config/repeat_refusal.dart).
      if (sessionStartStopsFlow(e)) endOnSessionRefusal(e);
    }
  }

  /// A resumed session pinned to another published version than the one the
  /// mount fetched runs its pinned config (config/pinned_workflow.dart).
  /// Someone still on the opening step moves to the pinned flow's opening
  /// step, as when the server config lands; the session id and everything
  /// typed so far stay.
  void _runPinnedWorkflow(SessionStartResponse res) {
    final pinned = pinnedWorkflowConfig(ref.read(workflowMountProvider), res);
    if (pinned == null) return;
    final before = openingStep(_config, serverConfig: state.serverConfig);
    ref.read(pinnedWorkflowConfigProvider.notifier).state = pinned;
    final after = openingStep(_config, serverConfig: state.serverConfig);
    state = state.copyWith(currentStep: state.currentStep == before && after != before ? after : null);
    // A sent-back session's kept ID is carried by the pinned config.
    state = withKeptIdType(_config, state);
  }

  /// The server refused this session as cancelled. Replaces the whole flow
  /// with the cancelled screen (the widget reports `session_cancelled` to
  /// onError once) and stops further progress saves. Idempotent: the first
  /// message wins, so a later refusal cannot reword the screen under the
  /// applicant.
  void markSessionCancelled([String? message]) {
    // A late refusal (a progress save answering after the flow closed) has
    // nobody left to show a screen to.
    // A run already ended on a refused repeat keeps that screen.
    if (_disposed ||
        state.sessionCancelledMessage != null ||
        state.repeatRefusal != null) {
      return;
    }
    _progressTimer?.cancel();
    state = state.copyWith(
        sessionCancelledMessage: sessionCancelledText(message, t: _text));
  }

  /// The server declined this session (config/session_declined.dart).
  /// Replaces the whole flow with the declined screen (the widget reports
  /// `session_declined` to onError once) and stops further progress saves.
  /// Idempotent like [markSessionCancelled]: the first words win.
  void markSessionDeclined(SessionDeclined declined) {
    if (_disposed || state.sessionDeclined != null || state.repeatRefusal != null) return;
    _progressTimer?.cancel();
    state = state.copyWith(sessionDeclined: declined);
  }

  /// The server refused a repeat for someone already verified on this
  /// workflow, or still being checked (config/repeat_refusal.dart). Replaces
  /// the whole flow with that screen (the widget reports `already_verified` /
  /// `verification_pending` to onError once) and stops further progress
  /// saves. The first end wins: a run already cancelled or declined is not
  /// reworded, and a later refusal of any kind cannot reword this one.
  void markRepeatRefused(RepeatRefusal refusal) {
    if (_disposed ||
        state.repeatRefusal != null ||
        state.sessionCancelledMessage != null ||
        state.sessionDeclined != null) {
      return;
    }
    _progressTimer?.cancel();
    state = state.copyWith(repeatRefusal: refusal);
  }

  /// Ends the flow on a refusal no retry can fix: a cancelled or a declined
  /// session, or a refused repeat. Returns whether [error] was one, so a
  /// caller stops there instead of showing its own error. [channel] names the contact step the refusal
  /// came from; otherwise the step the applicant is on decides it.
  bool endOnSessionRefusal(Object? error, {String? channel}) {
    final cancelled = sessionCancelledMessageFor(error, t: _text);
    if (cancelled != null) {
      markSessionCancelled(cancelled);
      return true;
    }
    final repeat = repeatRefusalFrom(error);
    if (repeat != null) {
      markRepeatRefused(repeat);
      return true;
    }
    final declined = sessionDeclinedFor(
      error,
      channel: channel ?? contactChannelOf(state.currentStep),
      t: textFnFor(_config),
    );
    if (declined == null) return false;
    markSessionDeclined(declined);
    return true;
  }

  /// The step after the address region in the REAL order, for a resume whose
  /// flow no longer offers any address step. The bank account step, then the
  /// questionnaire, sit immediately after the region when present; submission
  /// is the floor.
  VerificationStep? _addressExitFor(VerificationState state) {
    final order = buildStepOrder(_config, state);
    for (final step in order) {
      if (step == VerificationStep.bankAccount ||
          step == VerificationStep.questionnaire ||
          step == VerificationStep.submitted) {
        return step;
      }
    }
    return null;
  }

  void reset() {
    // Fresh step journey per session (mirrors the RN store's reset), opening
    // on the same step a fresh provider would, with the server facts kept.
    resetCaptureCameras();
    final serverConfig = state.serverConfig;
    final opening = openingStep(_config, serverConfig: serverConfig);
    // The kept ID of a redo is part of the flow's start, so a reset keeps it.
    final start = seedKeptIdType(
      _config,
      VerificationState(
        currentStep: opening,
        serverConfig: serverConfig,
        // A cancellation is the server's answer about this attempt, not
        // something a fresh start can undo: only an admin's uncancel can.
        sessionCancelledMessage: state.sessionCancelledMessage,
        // A decline is NOT kept: it ends that session only, and a new start
        // gets a fresh one (the server still refuses the old session).
        // A refused repeat is the server's answer about this person on this
        // workflow, so a fresh start would only meet it again: kept.
        repeatRefusal: state.repeatRefusal,
      ),
    );
    StepLog.reset();
    StepLog.record(start.currentStep);
    resetCurrentFix();
    // A reset is a new verification: its silent frames start from none.
    _silent.reset();
    // And its saved address offer starts from nothing.
    ref.read(addressBookProvider.notifier).reset();
    _progressTimer?.cancel();
    _lastSavedProgress = '';
    state = start;
  }

  // ── Attempt-session progress ────────────────────────────────────────────
  //
  // Written as the user advances, debounced and deduped, mirroring the web
  // SDK's useSessionProgress. Untouched progress is never written: the
  // presence of stored progress IS "they started", and a save-on-mount would
  // make every opened flow look started.

  Timer? _progressTimer;
  String _lastSavedProgress = '';
  bool _disposed = false;

  void _scheduleProgressSave(VerificationState next) {
    if (next.sessionId == null ||
        next.sessionCancelledMessage != null ||
        next.sessionDeclined != null ||
        next.repeatRefusal != null) {
      return;
    }
    _progressTimer?.cancel();
    _progressTimer = Timer(const Duration(milliseconds: 800), _saveProgressNow);
  }

  /// Writes the progress now. The debounced save above calls it, and so does
  /// the step log when something got in the way (utils/step_log.dart): a
  /// refused camera or a pressed Close must reach the server even when the
  /// applicant never comes back.
  void _saveProgressNow() {
    if (_disposed) return;
    {
      final s = state;
      final sessionId = s.sessionId;
      if (sessionId == null ||
          s.sessionCancelledMessage != null ||
          s.sessionDeclined != null ||
          s.repeatRefusal != null) {
        return;
      }
      _progressTimer?.cancel();
      final payload = progressFromState(
        s,
        effectiveCountryValue: effectiveCountry(_config, s),
      );
      if (isUntouchedProgress(
        payload,
        openingStep: kStepWireNames[openingStep(_config, serverConfig: s.serverConfig)] ?? 'consent',
      )) {
        return;
      }
      final fingerprint = jsonEncode(payload);
      if (fingerprint == _lastSavedProgress) return;
      _lastSavedProgress = fingerprint;
      // Losing a save costs some re-typing on a future resume, never anything
      // now. A cancelled or declined session (or a refused repeat) is the
      // exception: the server refused it, so the flow stops on its screen rather than carrying on into
      // a submission that can only be refused too.
      api.saveProgress(sessionId, payload).catchError((Object e) {
        endOnSessionRefusal(e);
      });
    }
  }

  /// The paid registry check for the typed company, run at selection so the
  /// register answers BEFORE the details screen asks the applicant to confirm
  /// what it said — and its key people arrive before that step asks for them
  /// (they also prefill it). Only a definitive "not on the register" stops the
  /// flow: everything else (a short balance, an outage, a spent lookup budget)
  /// continues and is checked at submission, exactly as before. A "not found"
  /// the server lets continue names the company details to type in instead
  /// (config/business_register_gap.dart) and continues too. Mirrors
  /// the web SDK's useBusinessCheck and the RN store's runBusinessCheck.
  Future<BusinessCheckResult> checkBusiness() async {
    final s = state;
    // Typed in by choice: the register is asked by number at submission.
    if (isManualEntry(s.businessCheck.status)) {
      return (canContinue: true, company: null);
    }
    final registrationNumber = s.registrationNumber?.trim() ?? '';
    if (registrationNumber.isEmpty) return (canContinue: true, company: null);

    // Already checked this exact company — do not pay to be told again.
    //
    // Only a SETTLED answer is reused. 'unavailable' is deliberately not one:
    // an outage said nothing about the company, so a repeat press retries the
    // register rather than replaying the outage. And a remembered answer keeps
    // its meaning: a stored not_found still blocks, and a stored register_gap
    // still continues with the fields it asked for.
    // The test result picked outside production is part of the question: the
    // same company asked as "not found" is a different answer (production
    // ignores the pin). Mirrors the web and RN SDKs.
    final pin = s.businessSandboxOutcome ?? '';
    final normalized =
        '${registrationNumber.toUpperCase()}${pin.isEmpty ? '' : '#$pin'}';
    final check = s.businessCheck;
    final settled = check.status != 'idle' &&
        check.status != 'checking' &&
        check.status != 'unavailable';
    if (check.checkedNumber == normalized && settled) {
      return (
        canContinue: businessCheckContinues(check.status),
        company: check.company,
      );
    }

    // No session means no anchor for the charge, so there is nothing to run
    // against. The check happens at submission, exactly as it did before.
    final sessionId = s.sessionId;
    if (sessionId == null) return (canContinue: true, company: null);

    state = s.copyWith(
      businessCheck:
          check.copyWith(
            status: 'checking',
            checkedNumber: normalized,
            ownershipPending: false,
            clearRegisterGap: true,
          ),
    );
    try {
      final registrationName = (s.registrationName ?? '').trim();
      final res = await api.businessSelect(
        sessionId: sessionId,
        country: s.businessCountry ?? _config.business?.country ?? '',
        subdivisionCode: s.businessSubdivisionCode,
        registrationNumber: registrationNumber,
        registrationName: registrationName.isEmpty ? null : registrationName,
        product: s.businessProduct,
        // The check the flow follows gets the test result the submission carries.
        sandboxOutcome: pin.isEmpty ? null : pin,
      );
      if (!res.checked) {
        // The organisation could not be charged. Not the applicant's problem
        // and not something they can fix, so it is not shown as an error — the
        // flow continues and the check runs at submission.
        // `lookup_limit_reached` is the one they DID cause, by re-picking
        // company after company, and the one they can act on: check the number
        // rather than keep trying.
        state = state.copyWith(
          businessCheck: state.businessCheck.copyWith(
            status: res.reason == 'lookup_limit_reached'
                ? 'limit_reached'
                : 'skipped',
          ),
        );
        return (canContinue: true, company: null);
      }
      if (!res.found) {
        // The server lets the company continue on details typed in by hand,
        // and names the ones it needs; the workflow decides the outcome.
        final requiredFields = res.registerGapRequiredFields;
        if (requiredFields != null) {
          state = state.copyWith(
            businessCheck: state.businessCheck.copyWith(
              status: 'register_gap',
              clearCompany: true,
              officers: const [],
              registerGapRequiredFields: requiredFields,
            ),
          );
          return (canContinue: true, company: null);
        }
        // Without that (an older server), a definitive "not on the register"
        // is worth stopping for: continuing would spend the applicant's time
        // on documents for a company that will fail anyway.
        state = state.copyWith(
          businessCheck: state.businessCheck.copyWith(
            status: 'not_found',
            clearCompany: true,
            officers: const [],
          ),
        );
        return (canContinue: false, company: null);
      }
      final company = res.business;
      state = state.copyWith(
        businessCheck: state.businessCheck.copyWith(
          status: 'found',
          company: company,
          officers: res.officers,
          // The register is still sending the shareholders: the prefill has
          // no owners yet, and the key-people step says so.
          ownershipPending: res.ownershipPending,
        ),
      );
      // Start the key-people step from the register's own officer list, so it
      // is a confirmation rather than a memory test. Applied at ARRIVAL rather
      // than at step mount (the screen is stateless) — same outcome, same
      // guard: never over anything the applicant has typed.
      if (res.officers.isNotEmpty && shouldPrefill(state.keyPeople)) {
        state = state.copyWith(
          keyPeople: prefillKeyPeople(
            res.officers,
            state.businessCountry ?? _config.business?.country ?? '',
          ),
        );
      }
      return (canContinue: true, company: company);
    } catch (_) {
      // A register outage is NOT "this company does not exist" — telling the
      // applicant their business is unregistered on the strength of a 503 is
      // the one wrong answer here. Retryable, and it never blocks: the check
      // still happens at submission.
      state = state.copyWith(
        businessCheck: state.businessCheck.copyWith(status: 'unavailable'),
      );
      return (canContinue: true, company: null);
    }
  }
}
