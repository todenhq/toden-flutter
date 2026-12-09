import '../config/verification_config.dart';
import '../i18n/translate.dart';
import '../config/business_document_groups.dart';
import '../config/repeat_refusal.dart';
import '../config/session_cancelled.dart';
import '../config/session_declined.dart';
import 'api_service.dart';

// ─── mapToVerificationError — raw API error → typed VerificationError ────────────────────────────
//
// Used at every call site that talks to the server (upload, verify) so the
// `onError` callback always receives a documented, typed `code`. Mirrors the
// web SDK's `mapToVerificationError` (lib/errors.ts) so the two platforms surface the
// same codes.

/// Which operation failed — picks the fallback code for non-HTTP failures.
enum ErrorContext { upload, verify }

/// Server error tokens with a dedicated user-facing message, keyed by the
/// response body's `error`: the code, and the key of the message
/// (i18n/defaults_services.dart). Mostly the business (KYB) submission path.
/// Checked **before** the generic status branches so e.g. a 500
/// `pricing_not_configured` doesn't read as a transient server blip, and a 422
/// doesn't fall through to a bare `unknown`. Mirrors the web SDK's
/// `CODED_ERRORS` (lib/errors.ts), key for key.
///
/// The business-application sections DO have screens now, so
/// `missing_company_info` and `key_people_required` are recoverable: the
/// applicant goes back and fills in what's missing. Reaching them means the
/// client-side gate let something through (e.g. the workflow was republished
/// mid-flow with a newly required slot). `missing_documents` is mapped below,
/// since it names what is missing. `entity_type_mismatch` is a reference naming
/// a record of the other type (a business flow naming a person, or the
/// reverse): a configuration problem, not a retry.
const Map<String, ({String code, String key})> _codedErrors = {
  'workflow_not_found': (
    code: 'invalid_workflow',
    key: 'general.error.workflowNotFound'
  ),
  'workflow_subject_mismatch': (
    code: 'invalid_workflow',
    key: 'general.error.workflowSubjectMismatch'
  ),
  'entity_type_mismatch': (
    code: 'invalid_workflow',
    key: 'general.error.entityTypeMismatch'
  ),
  'business_verifications_disabled': (
    code: 'feature_disabled',
    key: 'general.error.businessVerificationsDisabled',
  ),
  'country_mismatch': (
    code: 'invalid_workflow',
    key: 'general.error.countryMismatch'
  ),
  'product_unsupported': (
    code: 'invalid_workflow',
    key: 'general.error.productUnsupported'
  ),
  'registration_name_required': (
    code: 'unknown',
    key: 'general.error.registrationNameRequired'
  ),
  'only_test_ids_allowed': (
    code: 'unknown',
    key: 'general.error.onlyTestIdsAllowed'
  ),
  'pricing_not_configured': (
    code: 'unknown',
    key: 'general.error.pricingNotConfigured'
  ),
  'missing_company_info': (
    code: 'unknown',
    key: 'general.error.missingCompanyInfo'
  ),
  'key_people_required': (
    code: 'unknown',
    key: 'general.error.keyPeopleRequired'
  ),
};

/// Maps [error] to a typed [VerificationError] whose message is in the flow's
/// language ([t]); a message the server wrote passes through as it came.
VerificationError mapToVerificationError(
  Object error, {
  required ErrorContext context,
  TextFn t = defaultText,
}) {
  final uploadCtx = context == ErrorContext.upload;

  if (error is VerificationApiException) {
    if (error.error == 'missing_documents') {
      return VerificationError(
          code: 'unknown', message: missingDocumentsMessage(error.details, t));
    }
    final coded = _codedErrors[error.error];
    if (coded != null) {
      return VerificationError(code: coded.code, message: t(coded.key));
    }

    switch (error.error) {
      // An organisation cancelled this verification. Retrying can never work
      // until somebody uncancels it, so it is never "try again": the server's
      // own words, under a code of its own (config/session_cancelled.dart).
      case kSessionCancelledCode:
        return VerificationError(
          code: kSessionCancelledCode,
          message: sessionCancelledText(error.message, t: t),
        );
      // The server declined this session (a used-up contact code on a step
      // that declines on its last attempt). Terminal like a cancellation
      // (config/session_declined.dart).
      case kSessionDeclinedCode:
        return VerificationError(
          code: kSessionDeclinedCode,
          message: sessionDeclinedFor(error, t: t)!.message,
          details: error.details,
        );
      // The workflow refuses a repeat: already verified, or still being
      // checked. Terminal too, and the app hears which verification already
      // exists (config/repeat_refusal.dart).
      case kAlreadyVerifiedCode:
      case kVerificationPendingCode:
        final refusal = repeatRefusalFrom(error)!;
        return VerificationError(
          code: refusal.code,
          message: repeatRefusalText(refusal, t: t),
          details: error.details,
          verificationId: refusal.verificationId,
        );
      case 'insufficient_credits':
        return VerificationError(
          code: 'insufficient_credits',
          message: t('general.error.insufficientCredits'),
          details: error.details,
        );
      case 'invalid_api_key':
        return VerificationError(
          code: 'invalid_api_key',
          message: error.message ?? t('general.error.invalidApiKey'),
        );
      case 'id_type_not_allowed':
        return VerificationError(
          code: 'feature_disabled',
          message: t('general.error.idTypeNotAllowed'),
        );
      case 'feature_disabled':
        return VerificationError(
          code: 'feature_disabled',
          message: switch (error.details?['feature']) {
            'document_verification' =>
              t('general.error.documentVerificationDisabled'),
            'gov_db_check' => t('general.error.govDbCheckDisabled'),
            _ => error.message ?? t('general.error.featureDisabled'),
          },
          details: error.details,
        );
      // The SDK caught its OWN inconsistency before making a request. It is
      // neither a network fault nor a server fault, and titling it "Connection
      // Failed" sends everyone — the applicant, and whoever they report it to —
      // looking at the network for something that never left the device.
      case 'invalid_state':
        return VerificationError(
          code: 'invalid_state',
          message: error.message ?? t('general.error.invalidState'),
        );
      case 'upload_failed':
        return VerificationError(
          code: 'upload_failed',
          message: error.message ?? t('general.error.uploadFailed'),
        );
      case 'timeout':
      case 'network_error':
      case 'connection_error':
        return VerificationError(
          code: 'network_error',
          message: t('general.error.network'),
        );
    }

    // Nothing came back at all — DNS, routing, a refused connection, a device
    // with no path to the host. Kept SEPARATE from a 5xx on purpose: telling
    // somebody the server errored when their request never arrived sends them
    // (and whoever they report it to) looking through server logs for a request
    // that was never made.
    if (error.statusCode == 0) {
      return VerificationError(
        code: uploadCtx ? 'upload_failed' : 'network_error',
        message: error.message ?? t('general.error.unreachable'),
      );
    }

    // 5xx that survived retries — the request DID arrive.
    if (error.statusCode >= 500) {
      return VerificationError(
        code: uploadCtx ? 'upload_failed' : 'network_error',
        message: t('general.error.server'),
      );
    }

    return VerificationError(
      code: uploadCtx ? 'upload_failed' : 'unknown',
      message: error.message ?? t('general.error.unknown'),
    );
  }

  return VerificationError(
    code: uploadCtx ? 'upload_failed' : 'unknown',
    message: t('general.error.unknown'),
  );
}
