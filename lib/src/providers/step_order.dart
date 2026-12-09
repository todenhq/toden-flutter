import '../config/bank_account.dart';
import '../config/address_collection.dart';
import '../config/business_application.dart';
import '../config/id_selection_layout.dart';
import 'address_step_order.dart';
import '../config/verification_config.dart';
import '../config/scope.dart';
import '../config/supporting_documents.dart';
import 'verification_state.dart';
import 'step_resubmit.dart';

/// The effective country for the flow: the one picked in the country-select step
/// (multi-region), else the config's country. Every country-sensitive read
/// (ID-type filtering, validation, verify payload, liveness gating) goes through
/// this so a picked country flows through consistently.
///
/// Returns non-null: `config.country` is optional only so a `workflowId` mount
/// need not invent one, and `Verification.show` refuses to mount without a country
/// once the workflow has been merged in. The `?? ''` is unreachable in a mounted
/// flow — it exists so this stays total rather than forcing a bang operator into
/// every caller.
String effectiveCountry(VerificationConfig config, VerificationState state) =>
    state.selectedCountry ??
    config.country ??
    // KYB configs carry no individual `country` — the applicant's capture leg
    // falls back to the registry country until (or unless) one is picked.
    state.businessCountry ??
    config.business?.country ??
    '';

/// The country the liveness voice is matched to, or null when the flow knows
/// none: the holder's nationality where the document names one other than its
/// own country (a residence card held by a foreign national, Core 2026-12-08),
/// since the applicant's accent is theirs and not the issuer's; else the
/// country of the document being verified ([effectiveCountry]). Only for the
/// voice: everything the server is told keeps [effectiveCountry].
String? livenessVoiceCountry(VerificationConfig config, VerificationState state) {
  final holder = state.holderNationality;
  if (holder != null) return holder;
  final document = effectiveCountry(config, state);
  return document.isEmpty ? null : document;
}

/// Whether the flow has a country-select step of its own: it offers more
/// than one country AND keeps the `separate` layout. The default `combined`
/// layout picks the country on the ID-type step (id_selection_layout.dart).
bool hasCountrySelectStep(VerificationConfig config) =>
    (config.countries?.length ?? 0) > 1 && !countryOnIdStep(config.idSelectionLayout);

/// Whether the ID-type step carries the country row right now: the combined
/// layout, more than one country to pick from, and the country not already
/// answered (a KYB applicant who named theirs on the key-people step, or a
/// later check of a multi-ID run, whose country the first check settled).
/// Read by the screen and its header, so the two agree. Mirrors the web SDK's
/// `countryHere` in IdTypeStep.
bool countryOnIdTypeStep(VerificationConfig config, VerificationState state) =>
    countryOnIdStep(config.idSelectionLayout) &&
    countrySelectOptions(config, state).length > 1 &&
    !(isBusinessApplication(config.subjectType, config.scope) &&
        applicantSelfCountry(state) != null) &&
    state.multiIdSlots.isEmpty;

/// Where "Change country" takes an applicant whose document was issued in
/// another country than the one picked (config/document_capture_check.dart):
/// the flow's own country step on the separate layout, else the ID-type step
/// when it carries the country row. Null when the country is locked (one
/// country, a KYB applicant who named theirs on the key-people step, or a
/// later check of a multi-ID run, whose country the first check settled):
/// the notice then offers the retake alone.
VerificationStep? countryChangeStep(VerificationConfig config, VerificationState state) {
  if (state.multiIdSlots.isNotEmpty) return null;
  if (buildStepOrder(config, state).contains(VerificationStep.countrySelect)) {
    return VerificationStep.countrySelect;
  }
  return countryOnIdTypeStep(config, state) ? VerificationStep.idType : null;
}

/// The self-selected key person's ID-issuing country (uppercase ISO-2), when
/// the applicant picked themselves AND that entry carries one. The applicant
/// leg then SKIPS the country-select step — they already answered "where was
/// your ID issued?" on the key-people step.
String? applicantSelfCountry(VerificationState state) {
  final index = state.applicantKeyPersonIndex;
  if (index == null || index < 0 || index >= state.keyPeople.length) return null;
  final country = state.keyPeople[index].country.trim();
  return country.isEmpty ? null : country.toUpperCase();
}

/// Countries the country-select step offers: the workflow's `countries` when
/// configured, else the org's GRANTED countries from the server config — the
/// KYB applicant leg's case (business configs carry no individual country
/// list, and the applicant may hold an ID issued anywhere the org can
/// verify). Empty while the server config is still loading.
List<String> countrySelectOptions(VerificationConfig config, VerificationState state) {
  final configured = [
    for (final entry in config.countries ?? const <WorkflowCountryOption>[])
      entry.country.toUpperCase(),
  ];
  if (configured.isNotEmpty) return configured;
  if (state.serverConfig.status != ServerConfigStatus.ready) return const [];
  final seen = <String>{};
  for (final row in state.serverConfig.idTypes) {
    seen.add(row.country.toUpperCase());
  }
  return seen.toList();
}

/// Whether the NFC chip step applies to the selected ID: the config enables it,
/// the ID is chip-capable (`supportsNfc`), and the workflow's composite-key
/// selection (if any) includes it. Chip-capable IDs are document IDs, so this is
/// only ever true on the document-capture path.
bool hasNfcStep(VerificationConfig config, VerificationState state) {
  final nfc = config.nfc;
  if (nfc == null || !nfc.enabled) return false;
  final cfg = state.selectedIdType;
  if (cfg == null || !cfg.supportsNfc) return false;
  return nfc.selects(effectiveCountry(config, state), cfg.key);
}

/// The ID composites this attempt verifies (one per ID: on a multi-ID run the
/// committed slots and the ID still being captured). What the
/// supporting-documents step is resolved against: a NIN
/// slip is asked for because the person used their NIN, so the question can
/// only be answered once an ID is chosen.
List<String> verifiedIdComposites(VerificationConfig config, VerificationState state) =>
    verifiedIdsFor(
      country: effectiveCountry(config, state),
      idType: state.selectedIdType?.key,
      multiIdTypes: [
        for (final slot in state.multiIdSlots) slot.idType,
        for (final slot in state.multiIdHeldSlots) slot.idType,
      ],
    );

/// Whether the supporting-documents step has anything to ask for right now.
bool hasSupportingDocumentsFor(VerificationConfig config, VerificationState state) =>
    hasSupportingDocumentsStep(
      config.supportingDocuments,
      verifiedIdComposites(config, state),
    );

// ─── Step order (single source of truth) ─────────────────────────────────────
//
// The ordered list of steps for the current config + state. Both navigation
// (VerificationNotifier.nextStep/previousStep) and the progress bar read this, mirroring
// the web SDK's `buildStepOrder`. Optional steps are inserted only when their
// feature is enabled; each workstream flips its own `has*` gate on as it lands.

/// Whether the currently selected ID requires document capture (defaulting to
/// true until an ID is chosen, matching the web SDK), ANDed with the global
/// `enableDocumentCapture` flag.
bool requiresCaptureFor(VerificationConfig config, VerificationState state) {
  final requires = state.selectedIdType?.requiresDocumentCapture ?? true;
  return requires && config.enableDocumentCapture;
}

/// Whether liveness runs for the selected ID. The server per-ID `livenessCheck`
/// flag wins; falls back to the consumer's `enableLiveness`/`enableSelfie` when
/// the server config hasn't loaded.
bool livenessEnabledFor(VerificationConfig config, VerificationState state) {
  if (!config.enableLiveness || !config.enableSelfie) return false;
  // While an ID reopened by Go back is retaken, the selfie still follows the
  // last ID, which is the last one held behind it.
  final key = state.multiIdHeldSlots.lastOrNull?.idType ?? state.selectedIdType?.key;
  if (key == null) return true;
  final features = state.serverConfig
      .featuresFor(effectiveCountry(config, state), key);
  if (features == null) return true; // server config not loaded — assume on
  return features.livenessCheck;
}

/// Builds the ordered step list for [config] + [state]. Recomputed on every
/// navigation, so a step that depends on later state (document-capture vs
/// id-input, per-ID liveness) resolves correctly once that state is known.
///
/// A reviewer's resubmission narrowing is applied LAST, over the fully-built
/// order, so it works the same whichever branch below produced it.
List<VerificationStep> buildStepOrder(VerificationConfig config, VerificationState state) {
  return applyResubmitSteps(_fullStepOrder(config, state), config.resubmit);
}

/// The step the flow OPENS on: consent, unless the workflow switched that
/// screen off (`consentStep: false`), in which case the first real step. Built
/// from an otherwise empty state on purpose (nothing chosen yet is exactly the
/// moment the question is asked), but WITH the server facts the caller holds:
/// the address search step exists only when the server serves a search
/// backend, so an opening step computed off the loading placeholder put an
/// address-scope flow with consent off straight onto the pin step, the search
/// screen appearing in the order a moment later behind it (user report
/// 2026-09-08). RN reads the store, which already carries the preloaded
/// config; this is the same read.
VerificationStep openingStep(VerificationConfig config, {ServerSdkConfig? serverConfig}) =>
    buildStepOrder(
      config,
      VerificationState(serverConfig: serverConfig ?? ServerSdkConfig.loading),
    ).first;

/// The flow as configured, before any reviewer narrowing. Every branch builds
/// its head from `config.consentStep`: the consent screen is the opening
/// screen only while the workflow keeps it.
List<VerificationStep> _fullStepOrder(VerificationConfig config, VerificationState state) {
  final requiresCapture = requiresCaptureFor(config, state);
  final hasLiveness = livenessEnabledFor(config, state);
  final hasQuestionnaire = config.questionnaire?.isActive ?? false;
  final hasEmailVerify = config.emailVerification?.enabled ?? false;
  final hasPhoneVerify = config.phoneVerification?.enabled ?? false;

  final hasAddressCollection =
      hasAddressCollectionStep(config.addressCollection);
  // The workflow's bank account step (config/bank_account.dart).
  final hasBankAccount = bankAccountStepFor(config.bankAccount) != null;

  // Scoped flows: the scope's headline section IS the flow, whoever it is
  // about. A scoped BUSINESS workflow (address, questionnaire, contact) runs
  // these steps and never the KYB application below.
  final scope = configScope(config.scope);
  if (scope == 'address') {
    return [
      if (config.consentStep) VerificationStep.consent,
      if (hasEmailVerify) VerificationStep.contactEmail,
      if (hasPhoneVerify) VerificationStep.contactPhone,
      if (config.proofOfAddress?.enabled ?? false) VerificationStep.proofOfAddress,
      if (hasAddressCollection) ...addressStepsFor(config, state),
      if (hasQuestionnaire) VerificationStep.questionnaire,
      VerificationStep.submitted,
    ];
  }
  if (isFaceScope(scope)) {
    return [
      if (config.consentStep) VerificationStep.consent,
      if (hasEmailVerify) VerificationStep.contactEmail,
      if (hasPhoneVerify) VerificationStep.contactPhone,
      VerificationStep.liveness,
      if (hasQuestionnaire) VerificationStep.questionnaire,
      VerificationStep.submitted,
    ];
  }
  if (scope == 'questionnaire') {
    return [
      if (config.consentStep) VerificationStep.consent,
      if (hasEmailVerify) VerificationStep.contactEmail,
      if (hasPhoneVerify) VerificationStep.contactPhone,
      VerificationStep.questionnaire,
      VerificationStep.submitted,
    ];
  }
  if (scope == 'contact') {
    return [
      if (config.consentStep) VerificationStep.consent,
      if (hasEmailVerify) VerificationStep.contactEmail,
      if (hasPhoneVerify) VerificationStep.contactPhone,
      VerificationStep.submitted,
    ];
  }

  // Business (KYB) flow: the registry details plus whatever application
  // sections the workflow configures — no capture/liveness of its own. When the
  // workflow requires applicant verification, the ordinary individual capture
  // leg runs afterwards for the SUBMITTER's identity.
  if (isBusinessApplication(config.subjectType, config.scope)) {
    final business = config.business;
    return [
      if (config.consentStep) VerificationStep.consent,
      if (hasEmailVerify) VerificationStep.contactEmail,
      if (hasPhoneVerify) VerificationStep.contactPhone,
      VerificationStep.businessDetails,
      // The premises pin right after the details: it is about the place the
      // applicant has just identified, before the application moves on to
      // documents and people. Mirrors the web and RN SDKs.
      //
      // Spliced through `addressStepsFor` like the individual branch below,
      // rather than naming the pin step here: that function is what collapses
      // KYB to the single premises screen, and stating the collapse twice
      // would be two places to keep agreeing.
      if (hasAddressCollection) ...addressStepsFor(config, state),
      // Documents BEFORE key people: they are about the company the applicant
      // has just identified, so they follow that thread, and the register's
      // officer list — which the key-people step is a confirmation of — is what
      // should still be in mind when they get to naming people.
      if (hasBusinessDocumentsStep(business)) VerificationStep.businessDocuments,
      // The company's bank account, checked against its registered name:
      // company details, so it stays in the company section, after the
      // paperwork. Mirrors the RN SDK's businessSectionSteps.
      if (hasBankAccount) VerificationStep.bankAccount,
      // The questionnaire BEFORE key people: its questions are about the
      // COMPANY (volumes, source of funds), so they belong with the company
      // section — and naming the directors hands the application over to other
      // people, so the applicant's own questions must not trail that. Mirrors
      // the web and RN SDKs.
      if (hasQuestionnaire) VerificationStep.questionnaire,
      if (hasKeyPeopleCollection(business)) VerificationStep.businessKeyPeople,
      if (hasApplicantVerification(business)) ...[
        VerificationStep.applicantRole,
        // The applicant may hold an ID issued anywhere the org can verify —
        // more than one granted country means they pick theirs first, exactly
        // like a multi-region individual flow. Mirrors the web SDK. EXCEPT
        // when they picked themselves from the key people and that entry
        // carries a country — already answered, so the step is skipped.
        // The combined layout asks on the ID-type step instead.
        if (countrySelectOptions(config, state).length > 1 &&
            applicantSelfCountry(state) == null &&
            !countryOnIdStep(config.idSelectionLayout))
          VerificationStep.countrySelect,
        VerificationStep.idType,
        if (requiresCapture) VerificationStep.documentCapture else VerificationStep.idInput,
        if (hasNfcStep(config, state)) VerificationStep.nfc,
        if (hasLiveness) VerificationStep.liveness,
      ],
      VerificationStep.submitted,
    ];
  }

  final hasCountrySelect = hasCountrySelectStep(config);
  final hasProofOfAddress = config.proofOfAddress?.enabled ?? false;
  final hasNfc = hasNfcStep(config, state);

  return [
    if (config.consentStep) VerificationStep.consent,
    if (hasEmailVerify) VerificationStep.contactEmail,
    if (hasPhoneVerify) VerificationStep.contactPhone,
    if (hasCountrySelect) VerificationStep.countrySelect,
    VerificationStep.idType,
    if (requiresCapture) VerificationStep.documentCapture else VerificationStep.idInput,
    if (hasNfc) VerificationStep.nfc,
    if (hasLiveness) VerificationStep.liveness,
    // Collection, not evidence — so it sits after every check the verification
    // is decided on, and ahead of the address evidence it is judged on (user
    // decision 2026-09-22). An empty resolution drops the step entirely.
    if (hasSupportingDocumentsFor(config, state)) VerificationStep.supportingDocuments,
    if (hasProofOfAddress) VerificationStep.proofOfAddress,
    // The address capture is REAL steps — find it, confirm it, show it, commit
    // it — so the progress bar advances through them and back/forward is
    // ordinary step navigation rather than a state machine inside one screen.
    // Which of the four apply is `addressStepsFor` (address_step_order.dart),
    // read here and by the flow itself so the two cannot disagree.
    if (hasAddressCollection) ...addressStepsFor(config, state),
    // Where the person is paid, once everything about who they are is captured
    // (the builder rail's "Bank & Wallet" stage, before its "Final Steps").
    if (hasBankAccount) VerificationStep.bankAccount,
    if (hasQuestionnaire) VerificationStep.questionnaire,
    VerificationStep.submitted,
  ];
}
