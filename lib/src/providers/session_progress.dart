import '../config/address_collection.dart';
import '../config/bank_account_resume.dart';
import '../providers/verification_state.dart';
import '../config/business.dart';
import '../config/business_check_resume.dart';
import '../utils/step_log.dart';

// ─── The attempt session's progress snapshot ─────────────────────────────────
//
// Mirrors the web SDK's progressFromState so the dashboard's attempt page
// reads both without branching: step + captured media slots + what was typed.
// Pure functions, tested without a provider or a network.

/// The snapshot the server stores.
///
/// [effectiveCountryValue] is the country the flow is actually running in,
/// which is NOT always one the applicant picked — a single-region flow takes it
/// from the config and never sets `selectedCountry`. Storing only an explicit
/// pick left the snapshot unable to describe itself: this SDK keeps the ID type
/// as a resolved definition, so a reader with no country could not rebuild it
/// and resumed the applicant onto the ID screen with no ID type at all.
Map<String, dynamic> progressFromState(VerificationState s, {String? effectiveCountryValue}) {
  final mediaIds = <String, String>{
    if (s.mediaIds.documentFront != null) 'documentFront': s.mediaIds.documentFront!,
    if (s.mediaIds.documentBack != null) 'documentBack': s.mediaIds.documentBack!,
    if (s.mediaIds.selfie != null) 'selfie': s.mediaIds.selfie!,
    if (s.mediaIds.proofOfAddress != null) 'proofOfAddress': s.mediaIds.proofOfAddress!,
    if (s.mediaIds.addressPhoto != null) 'addressPhoto': s.mediaIds.addressPhoto!,
  };
  return {
    'step': kStepWireNames[s.currentStep] ?? 'consent',
    'stepLog': StepLog.snapshot(),
    'mediaIds': mediaIds,
    'data': {
      if (s.selectedCountry != null)
        'selectedCountry': s.selectedCountry
      else if (effectiveCountryValue != null && effectiveCountryValue.isNotEmpty)
        'selectedCountry': effectiveCountryValue,
      if (s.selectedIdType != null) 'selectedIdType': s.selectedIdType!.key,
      if (s.idNumber != null && s.idNumber!.isNotEmpty) 'idNumber': s.idNumber,
      // Multi-ID: which check the attempt was on and the IDs already committed,
      // as the web SDK saves them. Without these a run resumed past its IDs
      // lost them and submitted an empty ID type (2026-12-01).
      if (s.multiIdSlotIndex > 0) 'multiIdSlotIndex': s.multiIdSlotIndex,
      if (s.multiIdSlots.isNotEmpty)
        'multiIdSlots': [for (final slot in s.multiIdSlots) slot.toWire()],
      'business': {
        if (s.businessCountry != null) 'country': s.businessCountry,
        if (s.businessProduct != null) 'product': s.businessProduct,
        'registrationNumber': s.registrationNumber ?? '',
        'registrationName': s.registrationName ?? '',
        'address': s.businessAddress ?? '',
        'email': s.businessEmail ?? '',
        'phone': s.businessPhone ?? '',
        'website': s.businessWebsite ?? '',
        // The business contact the key-people invites go to, as web and RN save it.
        'contactEmail': s.businessContactEmail ?? '',
        // The registry facts the applicant states, the region answer and the
        // test result pin, under the keys the web and RN SDKs save. Without
        // them a session resumed past the details step submitted none of
        // them, and a register gap or a company typed in by choice was
        // refused with 422 missing_company_info.
        'dateOfIncorporation': s.businessDateOfIncorporation ?? '',
        'taxId': s.businessTaxId ?? '',
        'vatNumber': s.businessVatNumber ?? '',
        'companyType': s.businessCompanyType ?? '',
        'natureOfBusiness': s.businessNatureOfBusiness ?? '',
        'subdivisionCode': s.businessSubdivisionCode ?? '',
        'regionNotListed': s.businessRegionNotListed,
        if ((s.businessSandboxOutcome ?? '').isNotEmpty) 'sandboxOutcome': s.businessSandboxOutcome,
      },
      // How the business check settled, when a resume must rebuild it: never
      // the register's record or key people (config/business_check_resume.dart).
      if (businessCheckProgressJson(s.businessCheck) case final Map<String, dynamic> check)
        'businessCheck': check,
      'businessApplication': {
        'keyPeople': [for (final p in s.keyPeople) p.toJson()],
        // The company documents, ids and names only (never a preview). Left
        // out, a KYB applicant who closed the app after uploading resumed with
        // none, and the submission was refused as missing documents. Same key
        // the web and RN SDKs write, which the server reads (and prunes).
        if (s.businessDocuments.isNotEmpty)
          'documents': [
            for (final d in s.businessDocuments)
              {
                'type': d.type,
                if (d.group != null) 'group': d.group,
                'mediaId': d.mediaId,
                'fileName': d.fileName,
                if (d.size != null) 'size': d.size,
                if (d.isPdf) 'isPdf': true,
              },
          ],
        'applicantRole': s.applicantRole?.key,
        'applicantName': s.applicantName ?? '',
      },
      'contact': {
        if (s.emailAddress != null) 'emailAddress': s.emailAddress,
        if (s.phoneNumber != null) 'phoneNumber': s.phoneNumber,
        if (s.emailToken != null) 'emailToken': s.emailToken,
        if (s.phoneToken != null) 'phoneToken': s.phoneToken,
        if (s.expiredContact.isNotEmpty) 'expired': s.expiredContact,
      },
      // The uploads, without their previews: a restored slot shows as
      // uploaded, which is what the mediaId is for. Preview bytes never ride
      // progress — the same rule the selfie keeps.
      if (s.supportingDocuments.isNotEmpty)
        'supportingDocuments': [
          for (final d in s.supportingDocuments)
            {'type': d.type, 'mediaId': d.mediaId},
        ],
      'questionnaireAnswers': s.questionnaireAnswers,
      // The smart address survives a resume — a placed pin is work done, and
      // so is the address the applicant picked for it. Richer than the wire
      // payload on purpose: the label's anchor and the answered keep/update
      // question are display reasoning the server never sees, but losing them
      // on a resume would ask the applicant to settle it all over again.
      if (s.address != null) 'address': addressProgressJson(s.address!),
      // The bank account step's entry: what the submission needs, saved like
      // the ID number is (config/bank_account_resume.dart).
      if (s.bankAccount != null) 'bankAccount': bankAccountProgressJson(s.bankAccount!),
      // The tester's Test result pick, so a resume keeps it (config/test_result.dart).
      if (s.testOutcome != null) 'testOutcome': s.testOutcome,
      if (s.testOutcomeChosen) 'testOutcomeChosen': true,
    },
  };
}

/// Nothing needs saving until they move off the opening screen: the presence
/// of stored progress IS "they started". Judged against the flow's OPENING
/// step (`consent` unless the workflow switched it off, then the first real
/// step), or a consent-less flow would save on mount and every opened link
/// would read "In progress".
bool isUntouchedProgress(
  Map<String, dynamic> payload, {
  String openingStep = 'consent',
}) {
  if (payload['step'] != openingStep) return false;
  // Something got in the way on the opening screen (a pressed Close, an error):
  // that is a journey worth keeping. Coming and going alone is not.
  final log = payload['stepLog'];
  final events = log is Map ? log['events'] : null;
  if (events is List &&
      events.any((e) => e is Map && e['code'] != 'app_backgrounded' && e['code'] != 'app_foregrounded')) {
    return false;
  }
  return (payload['mediaIds'] as Map).isEmpty;
}
