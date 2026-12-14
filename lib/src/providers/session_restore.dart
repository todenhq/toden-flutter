import '../config/multi_id.dart' show MultiIdSlot;
import '../config/address_collection.dart';
import '../config/address_flow.dart';
import '../config/bank_account.dart';
import '../config/bank_account_resume.dart';
import '../config/business.dart';
import '../config/business_application.dart';
import '../config/business_check_resume.dart';
import '../config/id_types.dart';
import '../config/supporting_documents.dart';
import '../config/test_result.dart';
import '../utils/step_log.dart';
import 'address_step_order.dart';
import '../config/liveness_resume.dart';
import 'verification_state.dart';

// ─── Restoring a resumed attempt session ─────────────────────────────────────
//
// The inverse of progressFromState (session_progress.dart), mirroring the web
// SDK's RESTORE_PROGRESS reducer: a resumed session's stored snapshot puts the
// user back on the step they left, with their captures and typed data intact.
// Pure function so it tests without a provider or a network. Only fields the
// snapshot carries are touched — a partial or old snapshot degrades to
// restoring less, never to breaking the flow.

final Map<String, VerificationStep> _stepsByWireName = {
  for (final e in kStepWireNames.entries) e.value: e.key,
};

ApplicantRole? _applicantRoleFromKey(String key) {
  for (final r in ApplicantRole.values) {
    if (r.key == key) return r;
  }
  return null;
}

KeyPersonEntry? _keyPersonFromJson(Map<String, dynamic> row) {
  final name = (row['name'] as String?)?.trim() ?? '';
  if (name.isEmpty) return null;
  final role = keyPersonRoleFromKey((row['role'] as String?) ?? '') ?? KeyPersonRole.director;
  return KeyPersonEntry(
    name: name,
    role: role,
    email: (row['email'] as String?) ?? '',
    country: (row['country'] as String?) ?? '',
    ownershipPct: row['ownershipPct'] != null ? '${row['ownershipPct']}' : '',
    isCorporate: row['isCorporate'] == true,
    registrationNumber: (row['registrationNumber'] as String?) ?? '',
    owners: [
      for (final o in (row['owners'] as List?) ?? const [])
        if (o is Map)
          KeyPersonOwnerEntry(
            name: (o['name'] as String?) ?? '',
            ownershipPct: o['ownershipPct'] != null ? '${o['ownershipPct']}' : '',
            email: (o['email'] as String?) ?? '',
            country: (o['country'] as String?) ?? '',
          ),
    ],
  );
}

/// Steps that cannot be walked without a resolved ID type.
///
/// Landing on one without it is a dead end rather than a rough edge: the ID
/// screen has no format to validate against and no endpoint to submit to, so
/// Continue never enables and the applicant cannot go forward OR be told why.
const _needsIdType = {VerificationStep.idInput, VerificationStep.documentCapture, VerificationStep.nfc};

/// The terminal step is a RESULT, not a position, so it is never resumed onto.
///
/// A submission that FAILED still writes `submitted` as the last step reached,
/// and resuming there submits again, fails the same way, and writes it again:
/// closing the app and reopening lands straight back on the error with no way
/// forward. That trap is real and was hit by a workflow republished mid-flow,
/// where the applicant was walking one version and the server judged the
/// submission by a newer one.
///
/// Starting the flow again also re-resolves the workflow, so an applicant who
/// was mid-flight across a republish walks the CURRENT steps rather than
/// submitting against rules they were never shown.
const _neverResume = {VerificationStep.submitted};

/// The state after hydrating [s] from a resumed session's stored [progress].
///
/// [fallbackCountry] is the country the flow would use if the applicant had
/// never picked one — `effectiveCountry`, which the whole runtime resolves
/// through. It matters because this SDK stores the ID type as a RESOLVED
/// definition rather than a key, so rebuilding it needs a country; a session
/// whose applicant never explicitly picked one stored no `selectedCountry`, the
/// ID type therefore could not be resolved, and the resume dropped them on the
/// ID-number screen with no ID type and a permanently disabled Continue.
/// [offeredAddressSteps] is what this mount's address flow actually contains
/// (`addressStepsFor`). A saved address step the flow no longer offers is
/// clamped onto the nearest one it does — see [resumeAddressStep]. Defaults to
/// empty, which leaves a saved address step alone: a caller that cannot say
/// what is offered must not be taken to mean "nothing is".
/// [bankAccount] is this flow's bank account step block and [businessFlow] whether
/// it is a business's flow: a saved bank account restores only while the step
/// is on and offers its country (config/bank_account_resume.dart). Absent
/// means no step, so none is restored.
VerificationState restoredState(
  VerificationState s,
  Map<String, dynamic> progress, {
  String? fallbackCountry,
  List<VerificationStep> offeredAddressSteps = const [],
  VerificationStep? addressExit,
  List<String> offeredCountries = const [],
  WorkflowBankAccountConfig? bankAccount,
  bool businessFlow = false,
}) {
  final data = (progress['data'] as Map?)?.cast<String, dynamic>() ?? const {};
  // A country picked before that this flow no longer offers (the app has since
  // named or locked another: config/app_country.dart) makes the saved position
  // meaningless: its ID type and captures belong to that country. Start again
  // rather than resume into a country the flow cannot change away from.
  // [offeredCountries] is the flow's own list; empty means it lists none and
  // any country stands.
  final savedCountry = data['selectedCountry'];
  if (savedCountry is String &&
      offeredCountries.isNotEmpty &&
      !offeredCountries.any((c) => c.toUpperCase() == savedCountry.trim().toUpperCase())) {
    return s;
  }
  final mediaIds = (progress['mediaIds'] as Map?)?.cast<String, dynamic>() ?? const {};
  final business = (data['business'] as Map?)?.cast<String, dynamic>() ?? const {};
  final app = (data['businessApplication'] as Map?)?.cast<String, dynamic>() ?? const {};
  final contact = (data['contact'] as Map?)?.cast<String, dynamic>() ?? const {};

  final step = _stepsByWireName[progress['step']];
  final country = (data['selectedCountry'] as String?) ??
      s.selectedCountry ??
      ((fallbackCountry?.isEmpty ?? true) ? null : fallbackCountry);
  final idTypeKey = data['selectedIdType'] as String?;
  final restoredSlots = _restoredMultiIdSlots(data['multiIdSlots']);

  // The company documents. Restored as uploaded by id: the snapshot carries
  // ids, never preview bytes (the page fetches its file back,
  // services/restored_media.dart). The server has already dropped
  // any whose upload expired, so each one here can still be submitted.
  // An entry saved before uploads named their group carries only its type; the
  // step still finds its group by that type, and it is submitted by type.
  final businessDocuments = <BusinessDocumentUpload>[
    for (final row in (app['documents'] as List?) ?? const [])
      if (row is Map &&
          (row['type'] is String || row['group'] is String) &&
          row['mediaId'] is String &&
          (row['mediaId'] as String).isNotEmpty)
        BusinessDocumentUpload(
          type: row['type'] is String ? row['type'] as String : '',
          group: row['group'] is String ? row['group'] as String : null,
          mediaId: row['mediaId'] as String,
          // No name: '' (shown as Uploaded, never as Skipped).
          fileName: row['fileName'] is String ? row['fileName'] as String : '',
          size: row['size'] is num ? (row['size'] as num).toInt() : null,
          isPdf: row['isPdf'] == true,
        ),
  ];

  final keyPeople = <KeyPersonEntry>[
    for (final row in (app['keyPeople'] as List?) ?? const [])
      if (row is Map)
        if (_keyPersonFromJson(row.cast<String, dynamic>()) case final KeyPersonEntry p) p,
  ];

  // Uploads restore as ids alone — the snapshot carries no preview bytes, so
  // the slot fetches its file back by id (services/restored_media.dart).
  // Anything unreadable is dropped rather than restored half-formed.
  final supportingDocuments = <SupportingDocumentUpload>[
    for (final row in (data['supportingDocuments'] as List?) ?? const [])
      if (row is Map)
        if (SupportingDocumentUpload.fromJson(row.cast<String, dynamic>())
            case final SupportingDocumentUpload doc)
          doc,
  ];

  final idType = idTypeKey != null && country != null
      ? resolveIdTypeDefinition(country, idTypeKey)
      : s.selectedIdType;

  // Never resume onto a step the restored state cannot support. Whatever went
  // missing, sending the applicant back to pick their ID is somewhere they can
  // act; the ID screen without an ID type is somewhere they can only sit.
  // A restored selfie is taken again: its liveness claim cannot be restored
  // (config/liveness_resume.dart).
  final selfieRestored = mediaIds['selfie'] is String;
  final saved = step ?? s.currentStep;
  final restored = selfieRestored ? resumeStepWithoutSelfie(saved) : saved;
  final resumable = _neverResume.contains(restored) ? s.currentStep : restored;
  // The bank account restores only while this flow's step still offers its
  // country and it still passes the step's checks; one that cannot sends a
  // person past the step back to it (config/bank_account_resume.dart).
  final restoredBank = restoredBankAccount(data['bankAccount'], bankAccount);
  final target = bankAccountResumeStep(
    resumable,
    saved: data['bankAccount'],
    restored: restoredBank,
    block: bankAccount,
    business: businessFlow,
  );
  // Same principle one flow along: an address step this mount no longer offers
  // is absent from the step order, so next and back are both no-ops and the
  // applicant is stranded. When the flow offers NO address steps at all (the
  // workflow was republished with address collection off), the applicant is
  // routed past the region to [addressExit], the step they would have reached
  // had they finished, never left on a screen the order cannot place.
  final inFlow = isAddressFlowStep(target)
      ? resumeAddressStep(target, offeredAddressSteps) ?? addressExit ?? target
      : target;
  final safeStep = idType == null && _needsIdType.contains(inFlow) ? VerificationStep.idType : inFlow;

  return s.copyWith(
    currentStep: safeStep,
    mediaIds: s.mediaIds.copyWith(
      documentFront: (mediaIds['documentFront'] as String?) ?? s.mediaIds.documentFront,
      documentBack: (mediaIds['documentBack'] as String?) ?? s.mediaIds.documentBack,
      // Never the restored selfie (see above).
      selfie: s.mediaIds.selfie,
      proofOfAddress: (mediaIds['proofOfAddress'] as String?) ?? s.mediaIds.proofOfAddress,
      addressPhoto: (mediaIds['addressPhoto'] as String?) ?? s.mediaIds.addressPhoto,
    ),
    selectedCountry: country,
    selectedIdType: idType,
    idNumber: (data['idNumber'] as String?) ?? s.idNumber,
    // Multi-ID: the committed IDs and the check the attempt was on, so a run
    // resumed past its IDs still submits them. A chip read does not survive.
    multiIdSlots: restoredSlots,
    multiIdSlotIndex: restoredSlots != null ? _positiveInt(data['multiIdSlotIndex']) : null,
    businessCountry: (business['country'] as String?) ?? s.businessCountry,
    businessProduct: (business['product'] as String?) ?? s.businessProduct,
    registrationNumber: _nonEmpty(business['registrationNumber']) ?? s.registrationNumber,
    registrationName: _nonEmpty(business['registrationName']) ?? s.registrationName,
    businessAddress: _nonEmpty(business['address']) ?? s.businessAddress,
    businessEmail: _nonEmpty(business['email']) ?? s.businessEmail,
    businessPhone: _nonEmpty(business['phone']) ?? s.businessPhone,
    businessWebsite: _nonEmpty(business['website']) ?? s.businessWebsite,
    businessContactEmail: _nonEmpty(business['contactEmail']) ?? s.businessContactEmail,
    businessDateOfIncorporation:
        _nonEmpty(business['dateOfIncorporation']) ?? s.businessDateOfIncorporation,
    businessTaxId: _nonEmpty(business['taxId']) ?? s.businessTaxId,
    businessVatNumber: _nonEmpty(business['vatNumber']) ?? s.businessVatNumber,
    businessCompanyType: _nonEmpty(business['companyType']) ?? s.businessCompanyType,
    businessNatureOfBusiness: _nonEmpty(business['natureOfBusiness']) ?? s.businessNatureOfBusiness,
    // The region answer: a listed region, or "isn't listed" (exactly one).
    businessSubdivisionCode: _nonEmpty(business['subdivisionCode']) ?? s.businessSubdivisionCode,
    businessRegionNotListed: business['regionNotListed'] is bool
        ? business['regionNotListed'] as bool
        : s.businessRegionNotListed,
    businessSandboxOutcome: _nonEmpty(business['sandboxOutcome']) ?? s.businessSandboxOutcome,
    // A register gap or a company typed in by choice, which the details
    // screen and the submission depend on (config/business_check_resume.dart).
    businessCheck: restoredBusinessCheck(data['businessCheck']) ?? s.businessCheck,
    keyPeople: keyPeople.isNotEmpty ? keyPeople : s.keyPeople,
    businessDocuments: businessDocuments.isNotEmpty ? businessDocuments : s.businessDocuments,
    applicantRole: app['applicantRole'] is String
        ? _applicantRoleFromKey(app['applicantRole'] as String) ?? s.applicantRole
        : s.applicantRole,
    applicantName: _nonEmpty(app['applicantName']) ?? s.applicantName,
    emailAddress: (contact['emailAddress'] as String?) ?? s.emailAddress,
    phoneNumber: (contact['phoneNumber'] as String?) ?? s.phoneNumber,
    emailToken: (contact['emailToken'] as String?) ?? s.emailToken,
    phoneToken: (contact['phoneToken'] as String?) ?? s.phoneToken,
    expiredContact: contact['expired'] is List
        ? (contact['expired'] as List).whereType<String>().toList()
        : s.expiredContact,
    supportingDocuments:
        supportingDocuments.isNotEmpty ? supportingDocuments : s.supportingDocuments,
    questionnaireAnswers: data['questionnaireAnswers'] is Map
        ? {
            ...s.questionnaireAnswers,
            ...(data['questionnaireAnswers'] as Map).cast<String, dynamic>(),
          }
        : s.questionnaireAnswers,
    // The device fix is deliberately NOT restored: it is evidence of standing
    // somewhere at a MOMENT, so it is taken fresh at confirm. See
    // addressFromProgressJson, which coerces every other field on the way in.
    address: addressFromProgressJson(data['address']) ?? s.address,
    bankAccount: restoredBank ?? s.bankAccount,
    // The tester's Test result pick (config/test_result.dart).
    testOutcome: testOutcomeOf(data['testOutcome']) ?? s.testOutcome,
    // ...and having answered it, Real result included.
    testOutcomeChosen: testOutcomeOf(data['testOutcome']) != null ||
        data['testOutcomeChosen'] == true ||
        s.testOutcomeChosen,
  );
}

String? _nonEmpty(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// Saved multi-ID slots that still read as slots, or null. Anything without an
/// ID type is dropped: a snapshot from an older build restores less, never breaks.
List<MultiIdSlot>? _restoredMultiIdSlots(Object? raw) {
  if (raw is! List) return null;
  String? text(Object? v) => v is String && v.isNotEmpty ? v : null;
  final slots = <MultiIdSlot>[
    for (final row in raw)
      if (row is Map && row['idType'] is String && (row['idType'] as String).isNotEmpty)
        MultiIdSlot(
          idType: row['idType'] as String,
          idNumber: text(row['idNumber']),
          documentFront: text(row['documentFront']),
          documentBack: text(row['documentBack']),
          documentFrontVideo: text(row['documentFrontVideo']),
          documentBackVideo: text(row['documentBackVideo']),
        ),
  ];
  return slots.isEmpty ? null : slots;
}

int? _positiveInt(Object? v) => v is num && v > 0 ? v.toInt() : null;

