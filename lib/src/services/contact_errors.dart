import '../config/sms_fallback_copy.dart';
import '../config/whatsapp_optin.dart';
import '../i18n/translate.dart';
import 'api_service.dart';

// ─── Contact-verification error copy ──────────────────────────────────────────
//
// Maps the server's `error` codes (VerificationApiException.error) for the OTP send /
// check endpoints to user-facing copy, in the flow's language ([TextFn]).
// Mirrors the web SDK's contact-errors, key for key (contact-code.ts).

/// The words for a failed code send. A workflow that takes work addresses only
/// refuses a free-provider one with `invalid_destination` and the reason
/// `corporate_email_required`; an older server sends no reason.
String describeSendError(Object err, [TextFn t = defaultText]) {
  final code = err is VerificationApiException ? err.error : null;
  if (code == 'invalid_destination' &&
      err is VerificationApiException &&
      err.details?['reason'] == 'corporate_email_required') {
    return t('contact.error.corporateEmailRequired');
  }
  // The organisation's credit ran out (402); the screen names it.
  if (err is VerificationApiException && err.statusCode == 402) {
    return cannotSendNowText(null, t);
  }
  return switch (code) {
    'insufficient_credits' => cannotSendNowText(null, t),
    // The screen names the organisation (config/contact_engine_copy.dart).
    'whatsapp_unavailable' =>
      whatsappUnavailableText(kWhatsappUnavailableFallbackName, t),
    'consent_notice_retired' ||
    'consent_notice_unknown' =>
      whatsappNoticeRefusedText(t),
    _ => t(switch (code) {
        'invalid_destination' => 'contact.error.invalidDestination',
        'send_rate_limited' => 'contact.error.rateLimited',
        'phone_country_not_supported' => 'contact.error.countryNotSupported',
        'send_failed' => 'contact.error.sendFailed',
        'network_error' || 'timeout' => 'contact.error.network',
        _ => 'contact.error.generic',
      }),
  };
}

/// Shown once a code is used up: its last attempt failed, or the server
/// refuses it outright. English; the key is [kCodeUsedUpKey].
const kCodeUsedUpMessage = 'Too many incorrect attempts. Request a new code.';

/// The key of [kCodeUsedUpMessage].
const kCodeUsedUpKey = 'contact.error.tooManyAttempts';

/// How many tries the current code has left after a wrong one, when the
/// server says (`invalid_code` carries `attemptsRemaining`).
int? attemptsRemainingOf(Object? err) {
  if (err is! VerificationApiException) return null;
  final value = err.details?['attemptsRemaining'];
  return value is int ? value : null;
}

/// Whether the current code can no longer be checked: the wrong code just
/// entered was its last try (`invalid_code` with `attemptsRemaining: 0`), or
/// the server refused a further check on it (`too_many_attempts`). Only a new
/// code helps, so the step disables its field until one is sent.
bool isCodeUsedUp(Object? err) {
  if (err is! VerificationApiException) return false;
  if (err.error == 'too_many_attempts') return true;
  return err.error == 'invalid_code' && attemptsRemainingOf(err) == 0;
}

/// Whether the server refused the code itself (wrong, used up or expired), as
/// opposed to the request failing. The step clears the field for these.
bool isWrongCode(Object? err) =>
    err is VerificationApiException &&
    const {'invalid_code', 'too_many_attempts', 'challenge_expired'}
        .contains(err.error);

/// The words for a failed code check.
String describeCheckError(Object err, [TextFn t = defaultText]) {
  if (isCodeUsedUp(err)) return t(kCodeUsedUpKey);
  final code = err is VerificationApiException ? err.error : null;
  return t(switch (code) {
    'invalid_code' => 'contact.error.invalidCode',
    'challenge_expired' => 'contact.error.codeExpired',
    'challenge_not_found' => 'contact.error.codeInvalid',
    'network_error' || 'timeout' => 'contact.error.network',
    _ => 'contact.error.generic',
  });
}
