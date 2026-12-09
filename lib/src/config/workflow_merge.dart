import '../services/api_service.dart' show ApplicantWorkflow, WorkflowFlowConfig;
import 'biometric_options.dart';
import 'business.dart';
import 'contact_verification.dart';
import 'verification_config.dart';
import 'app_country.dart';
import 'nfc_config.dart';
import 'address_collection.dart';
import 'proof_of_address.dart';
import 'questionnaire.dart';
import 'bank_account.dart';
import 'supporting_documents.dart';
import '../providers/step_resubmit.dart';
import 'multi_id.dart';
import 'liveness_attempts.dart' show maxLivenessAttemptsFrom;
import '../i18n/translate.dart' show parseWorkflowTexts;

/// The config a workflow mount runs: [flow] merged over the consumer's [props]
/// (flow wins), the KYB [applicant] workflow overlaid, and the app's own
/// `country` applied last, onto the countries the workflow offers
/// (config/app_country.dart). One function for both places a workflow config
/// is installed, the workflow gate and a resumed session's pinned config
/// (config/pinned_workflow.dart), so the two can never merge differently.
VerificationConfig workflowConfigFor(
  VerificationConfig props,
  WorkflowFlowConfig flow,
  ApplicantWorkflow? applicant,
) =>
    applyAppCountry(
      overlayApplicantWorkflow(mergeWorkflowIntoConfig(props, flow), applicant),
      props.country,
    );

/// Merges a resolved workflow's config over the consumer's [base] config —
/// **flow wins** on every key it defines; props fill the gaps (so a dev can
/// still set e.g. `userData` the flow doesn't carry). `appearance` merges
/// shallowly, per-field. Mirrors the web SDK's `mergeWorkflowConfig`.
///
/// Runtime data (apiKey, devUrl, userId, userData, metadata) is never
/// flow-controlled — [VerificationConfig.copyWith] doesn't expose those keys.
///
/// Only the keys the Flutter SDK currently supports are merged; later
/// workstreams (country-select, questionnaire, proof of address, NFC, liveness
/// modes, device intelligence) extend this as their config fields land — they
/// can read the untouched values from [WorkflowFlowConfig.raw] until then.
VerificationConfig mergeWorkflowIntoConfig(
  VerificationConfig base,
  WorkflowFlowConfig flow,
) {
  // Business (KYB) workflows carry no top-level country — fall back to the
  // registry country so downstream code that expects one never sees empty.
  String? country = flow.country;
  if (country == null && flow.subjectType == 'business') {
    final business = flow.raw['business'];
    if (business is Map) country = business['country'] as String?;
  }

  // Multi-region list (from the untouched payload). Flow-defined only; a
  // single-country flow leaves it null and behaves as before.
  List<WorkflowCountryOption>? countries;
  final rawCountries = flow.raw['countries'];
  if (rawCountries is List) {
    countries = rawCountries
        .whereType<Map>()
        .map((e) => WorkflowCountryOption.fromJson(e.cast<String, dynamic>()))
        .toList(growable: false);
  }

  final rawQuestionnaire = flow.raw['questionnaire'];
  final questionnaire = rawQuestionnaire is Map
      ? QuestionnaireConfig.fromJson(rawQuestionnaire.cast<String, dynamic>())
      : null;

  final rawPoa = flow.raw['proofOfAddress'];
  final proofOfAddress = rawPoa is Map
      ? ProofOfAddressConfig.fromJson(rawPoa.cast<String, dynamic>())
      : null;

  final rawSupporting = flow.raw['supportingDocuments'];
  final supportingDocuments = rawSupporting is Map
      ? SupportingDocumentsConfig.fromJson(rawSupporting.cast<String, dynamic>())
      : null;

  final rawAddress = flow.raw['addressCollection'];
  final addressCollection = rawAddress is Map
      ? AddressCollectionConfig.fromJson(rawAddress.cast<String, dynamic>())
      : null;

  final rawBank = flow.raw['bankAccount'];
  final bankAccount = rawBank is Map
      ? WorkflowBankAccountConfig.fromJson(rawBank.cast<String, dynamic>())
      : null;

  final rawEmail = flow.raw['emailVerification'];
  final emailVerification = rawEmail is Map
      ? EmailVerificationConfig.fromJson(rawEmail.cast<String, dynamic>())
      : null;

  final rawPhone = flow.raw['phoneVerification'];
  final phoneVerification = rawPhone is Map
      ? PhoneVerificationConfig.fromJson(rawPhone.cast<String, dynamic>())
      : null;

  final rawNfc = flow.raw['nfc'];
  final nfc =
      rawNfc is Map ? NfcConfig.fromJson(rawNfc.cast<String, dynamic>()) : null;

  // Set only on a session a reviewer sent back, never on a published workflow.
  final rawResubmit = flow.raw['resubmit'];
  final resubmit = rawResubmit is Map
      ? ResubmitConfig.fromJson(rawResubmit.cast<String, dynamic>())
      : null;

  final rawBusiness = flow.raw['business'];
  final business = rawBusiness is Map
      ? WorkflowBusinessConfig.fromJson(rawBusiness.cast<String, dynamic>())
      : null;

  // Per-field like appearance: a flow that only switches the selfie review on
  // must not wipe a host's `doneButton: false`.
  final rawBiometric = flow.raw['biometric'];
  final biometric = rawBiometric is Map
      ? (base.biometric ?? const BiometricFlowConfig())
          .merge(BiometricFlowConfig.fromJson(rawBiometric.cast<String, dynamic>()))
      : null;

  final flowVoice = VoiceGuidanceConfig.fromDynamic(flow.voiceGuidance);

  return base.copyWith(
    country: country,
    countries: countries,
    questionnaire: questionnaire,
    proofOfAddress: proofOfAddress,
    supportingDocuments: supportingDocuments,
    addressCollection: addressCollection,
    bankAccount: bankAccount,
    resubmit: resubmit,
    emailVerification: emailVerification,
    phoneVerification: phoneVerification,
    nfc: nfc,
    subjectType: flow.subjectType,
    // Raw-read like livenessMode: the parsed flow payload predates the field.
    scope: flow.raw['scope'] as String?,
    business: business,
    livenessMode: flow.raw['livenessMode'] as String?,
    flashSequenceLength: (flow.raw['flashSequenceLength'] as num?)?.toInt(),
    maxLivenessAttempts: maxLivenessAttemptsFrom(flow.raw['maxLivenessAttempts']),
    deviceIntelligence: flow.raw['deviceIntelligence'] as bool?,
    keyPeopleLinkRecovery: flow.raw['keyPeopleLinkRecovery'] as bool?,
    consentStep: flow.raw['consentStep'] as bool?,
    // Absent = the flow says nothing (the prop, on by default, stands).
    silentCapture: flow.raw['silentCapture'] as bool?,
    // Same: absent leaves the prop (on by default); only false turns it off.
    livenessBrightScreen: flow.raw['livenessBrightScreen'] as bool?,
    // Same: absent leaves the prop (on by default); only false turns it off.
    livenessGestureGuide: flow.raw['livenessGestureGuide'] as bool?,
    // Absent leaves the prop (classic when neither sets it).
    livenessGestureSet: _gestureSet(flow.raw['livenessGestureSet']),
    livenessDirectionCount: _directionCount(flow.raw['livenessDirectionCount']),
    // Absent = the flow says nothing (the prop stands; off when neither sets it).
    selfieReview: flow.raw['selfieReview'] as bool?,
    biometric: biometric,
    // Flow-defined idTypes win wholesale (an empty list means "all granted",
    // the same "unset = all" semantic the id-type picker applies). Null = the
    // flow didn't define it, so the consumer's prop is kept — EXCEPT on a
    // multi-region flow, which declares its offering inside countries[] and
    // leaves the top-level list unset on purpose. Keeping a prop there narrows
    // every country the flow offers: a hardcoded ['bvn','nin','passport']
    // reduced a 58-country flow to three NG types, because the picker falls
    // back to the top-level list for a country that pins none of its own.
    // A flow that sets its OWN top-level list still wins, so single-country
    // flows are untouched.
    idTypes: flow.idTypes,
    clearIdTypes: flow.idTypes == null && countries != null && countries.isNotEmpty,
    // Where a multi-country flow picks the country (id_selection_layout.dart).
    // Absent leaves the prop (combined when neither sets it).
    idSelectionLayout: IdSelectionLayout.tryParse(flow.raw['idSelectionLayout']),
    // Multi-ID policy comes from the FLOW only — there is no consumer prop for
    // it, and the server is the authority on how many checks a run carries.
    multiId: MultiIdConfig.fromJson(
      flow.raw['multiId'] as Map<String, dynamic>?,
    ),
    enableSelfie: flow.enableSelfie,
    enableDocumentCapture: flow.enableDocumentCapture,
    allowDocumentUpload: flow.allowDocumentUpload,
    allowDocumentScan: flow.allowDocumentScan,
    documentReview: flow.raw['documentReview'] as bool?,
    documentAudio: flow.raw['documentAudio'] as bool?,
    livenessAudio: flow.raw['livenessAudio'] as bool?,
    enableLiveness: flow.enableLiveness,
    showThemeToggle: flow.showThemeToggle,
    progressStyle: flow.progressStyle == null
        ? null
        : VerificationProgressStyle.fromJson(flow.progressStyle),
    disableClose: flow.disableClose,
    appearance:
        VerificationAppearance.mergeFromJson(base.appearance, flow.appearance),
    consent: flow.consent != null
        ? VerificationConsentContent.fromJson(flow.consent!)
        : null,
    success: flow.success != null
        ? VerificationSuccessContent.fromJson(flow.success!)
        : null,
    // The one key the PROP wins on, key by key (kyc-core VOICE_GUIDANCE.md):
    // a host's `voice` or `enabled` stands over the workflow's, and what the
    // host leaves unset comes from the workflow.
    voiceGuidance: flowVoice == null ? null : base.voiceGuidance.over(flowVoice),
    // Custom copy, replaced wholesale like consent (web: WORKFLOW_KEYS).
    texts: parseWorkflowTexts(flow.raw['texts']),
    // The flow's language is a default: the host's own `language` (it usually
    // knows the person's language) wins over it.
    language: base.language ??
        (flow.raw['language'] is String ? flow.raw['language'] as String : null),
    // So is its language picker: the host's own `languageSelector` wins.
    languageSelector: base.languageSelector ??
        (flow.raw['languageSelector'] is bool
            ? flow.raw['languageSelector'] as bool
            : null),
  );
}

/// Overlays a mapped APPLICANT workflow's capture template over an (already
/// workflow-merged) KYB config — the individual leg surface only (country,
/// countries, idTypes, capture/liveness toggles, NFC) — and records its id so
/// the applicant's own submission is stamped with it (server-side gates,
/// pricing and decisioning then run the mapped workflow). KYB publish REJECTS
/// these keys on the business config itself, so the overlay is collision-free
/// by construction. Contact OTPs, the questionnaire, branding and device
/// policy stay the KYB workflow's own. Mirrors the web SDK's
/// `overlayApplicantWorkflow`.
VerificationConfig overlayApplicantWorkflow(
  VerificationConfig merged,
  ApplicantWorkflow? applicant,
) {
  if (applicant == null) return merged;
  final flow = WorkflowFlowConfig.fromJson(applicant.config);

  List<WorkflowCountryOption>? countries;
  final rawCountries = flow.raw['countries'];
  if (rawCountries is List) {
    countries = rawCountries
        .whereType<Map>()
        .map((e) => WorkflowCountryOption.fromJson(e.cast<String, dynamic>()))
        .toList(growable: false);
  }

  final rawNfc = flow.raw['nfc'];
  final nfc =
      rawNfc is Map ? NfcConfig.fromJson(rawNfc.cast<String, dynamic>()) : null;

  return merged.copyWith(
    applicantWorkflowId: applicant.id,
    country: flow.country,
    countries: countries,
    idTypes: flow.idTypes,
    // The applicant leg picks its ID's country the mapped workflow's way.
    idSelectionLayout: IdSelectionLayout.tryParse(flow.raw['idSelectionLayout']),
    // The applicant leg runs the mapped workflow's own capture template, so it
    // carries that workflow's multi-ID policy too.
    multiId: MultiIdConfig.fromJson(
      flow.raw['multiId'] as Map<String, dynamic>?,
    ),
    enableSelfie: flow.enableSelfie,
    enableDocumentCapture: flow.enableDocumentCapture,
    allowDocumentUpload: flow.allowDocumentUpload,
    allowDocumentScan: flow.allowDocumentScan,
    documentReview: flow.raw['documentReview'] as bool?,
    documentAudio: flow.raw['documentAudio'] as bool?,
    livenessAudio: flow.raw['livenessAudio'] as bool?,
    enableLiveness: flow.enableLiveness,
    livenessMode: flow.raw['livenessMode'] as String?,
    flashSequenceLength: (flow.raw['flashSequenceLength'] as num?)?.toInt(),
    maxLivenessAttempts: maxLivenessAttemptsFrom(flow.raw['maxLivenessAttempts']),
    // The applicant leg's front-camera capture follows its own workflow.
    silentCapture: flow.raw['silentCapture'] as bool?,
    // So does the bright screen that lights the applicant's selfie.
    livenessBrightScreen: flow.raw['livenessBrightScreen'] as bool?,
    // And the face icon that acts out each gesture.
    livenessGestureGuide: flow.raw['livenessGestureGuide'] as bool?,
    // And which gestures it asks for, and how many head directions.
    livenessGestureSet: _gestureSet(flow.raw['livenessGestureSet']),
    livenessDirectionCount: _directionCount(flow.raw['livenessDirectionCount']),
    // And the selfie review after it.
    selfieReview: flow.raw['selfieReview'] as bool?,
    nfc: nfc,
  );
}

/// The workflow's `livenessGestureSet`, when it is one this SDK knows.
String? _gestureSet(Object? raw) =>
    raw == 'directions' || raw == 'classic' ? raw as String : null;

/// The workflow's `livenessDirectionCount` as a whole number, or null. The
/// range (2 to 4) is applied where it is used (challenge_manager.dart).
int? _directionCount(Object? raw) =>
    raw is num && raw == raw.roundToDouble() ? raw.toInt() : null;
