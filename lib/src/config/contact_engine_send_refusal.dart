import '../services/api_service.dart';
import '../services/contact_errors.dart';
import 'contact_engine_answer.dart';
import 'contact_engine_model.dart';
import 'contact_rate_limit.dart';
import 'sms_fallback_copy.dart';
import 'whatsapp_optin.dart'
    show kWhatsappNoticeRefusedKey, kWhatsappUnavailableKey;

// ─── Phone code engine: a refused first send ─────────────────────────────────
//
// The alert a refused send writes, split from contact_engine_state.dart for
// the 200-line rule. Mirrors the web and React Native SDKs'
// lib/contact-engine-refusals.ts sendRefusalError.

/// The alert for a refused (or unanswered) send: a phone number Core cannot
/// serve, a send limit (contact_rate_limit.dart), else today's describer.
EngineError sendRefusalError(EngineAnswer answer, bool emailStep) {
  final body = answer.body;
  final reasonKey = kEngineDestinationReasons[stringOf(body, 'reason')];
  if (errorCodeOf(body) == 'invalid_destination' && reasonKey != null) {
    return EngineError.engine(reasonKey, stringOf(body, 'message'));
  }
  // An unpriced country (422): Core's own sentence, under the country copy key.
  if (answer.status == 422 &&
      !emailStep &&
      errorCodeOf(body) == 'phone_country_not_supported') {
    return EngineError.engine(
        'contact.error.countryNotSupported', stringOf(body, 'message'));
  }
  // A send limit (429): words for why, and a countdown when Core named the
  // wait (contact_rate_limit.dart).
  if (answer.status == 429 && isRateLimitCode(errorCodeOf(body))) {
    final copy = rateLimitCopy(stringOf(body, 'reason'),
        rateLimitWaitSeconds(body, answer.clock.retryAfter),
        phone: !emailStep);
    final wait = copy.waitSeconds;
    return wait == null
        ? EngineError.engine(copy.key)
        : EngineError.waiting(
            copy.key, answer.clock.receivedAtMs + wait * 1000);
  }
  final error = answer.error ??
      const VerificationApiException(statusCode: 0, error: 'network_error');
  return EngineError.legacy(legacySendKey(error), describeSendError(error));
}

/// The web catalogue key for today's first-send copy (describeSendError).
String legacySendKey(Object error) {
  final e = error is VerificationApiException ? error : null;
  if (e?.statusCode == 402) return kCannotSendNowKey;
  return switch (e?.error) {
    'invalid_destination' => e?.details?['reason'] == 'corporate_email_required'
        ? 'contact.error.corporateEmailRequired'
        : 'contact.error.invalidDestination',
    'send_rate_limited' => 'contact.error.rateLimited',
    'phone_country_not_supported' => 'contact.error.countryNotSupported',
    'send_failed' => 'contact.error.sendFailed',
    'insufficient_credits' => kCannotSendNowKey,
    'whatsapp_unavailable' => kWhatsappUnavailableKey,
    'consent_notice_retired' ||
    'consent_notice_unknown' =>
      kWhatsappNoticeRefusedKey,
    'network_error' || 'timeout' => 'contact.error.network',
    _ => 'contact.error.generic',
  };
}
