import '../i18n/translate.dart';
import 'contact_engine_model.dart';
import 'contact_rate_limit.dart';
import 'sms_fallback_copy.dart';
import 'whatsapp_optin.dart';

// ─── Phone code engine: whose words ──────────────────────────────────────────
//
// For three refusals Core sends an end-user-safe `message` (UK English):
// a phone number in a country or of a type the engine does not serve, and the
// engine being briefly unavailable. There the customer's own override for the
// key wins, then the server's message, then the SDK's default. Every other
// refusal keeps the SDK's copy and ignores `message`, so flag-OFF Core's email
// refusals read as they did in 4.5.0. Mirrored by the web and React Native
// SDKs (lib/contact-engine-copy.ts); pinned by `messages` in the vectors.

/// The keys whose server message may be shown.
const Set<String> kServerMessageKeys = {
  'contact.error.countryNotSupported',
  'contact.error.numberTypeNotSupported',
  'contact.error.engineUnavailable',
};

String? _usable(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

/// Core's longest message the SDK will show (after trimming). Core's words
/// are trusted for tone, not for length (round 5 decision 11, F5).
const int kMaxServerMessageLength = 200;

/// The trimmed message: the very string that was measured is the one shown.
String? _usableServerMessage(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isNotEmpty && trimmed.length <= kMaxServerMessageLength
      ? trimmed
      : null;
}

/// The override in [language], then in English, then [serverMessage], then
/// [t]. Reads `texts` directly: these error keys are not customisable through
/// the dashboard, but an integrator's `texts` still wins. Core's message shows
/// only at 1 to 200 characters after trimming, and the trimmed text is shown.
String refusalText({
  required String key,
  required String? serverMessage,
  required WorkflowTexts? texts,
  required String? language,
  required TextFn t,
}) =>
    _usable(texts?[language ?? kBaseTextLanguage]?[key]) ??
    _usable(texts?[kBaseTextLanguage]?[key]) ??
    _usableServerMessage(serverMessage) ??
    t(key);

/// The alert for the engine's current error, or null for none. A legacy
/// error is today's first-send copy as it was described. With [nowMs], a
/// send limit's known wait reads as it does then (contact_rate_limit.dart).
String? engineErrorText(
  EngineError? error, {
  required TextFn t,
  WorkflowTexts? texts,
  String? language,
  String? orgName,
  bool smsOffered = true,
  int? nowMs,
}) {
  if (nowMs != null) {
    final shown = errorNow(error, nowMs);
    final count = shown.count;
    if (count != null) return t(shown.error!.key, vars: {'count': count});
    error = shown.error;
  }
  if (error == null) return null;
  // A verification that has had all its codes: start again or ask the organisation.
  if (error.key == kSessionCodeLimitKey) {
    return t(error.key,
        vars: {'orgName': orgName ?? kWhatsappUnavailableFallbackName});
  }
  // A refused WhatsApp notice on a WhatsApp-only step: no SMS to point to.
  if (error.key == kWhatsappNoticeRefusedKey && !smsOffered) {
    return whatsappNoticeRefusedNoSmsText(
        orgName ?? kWhatsappUnavailableFallbackName, t);
  }
  // Names the organisation to contact ([orgName], see contactOrgName).
  if (error.key == kWhatsappUnavailableKey) {
    if (smsOffered) return whatsappUnavailableUseSmsText(t);
    return whatsappUnavailableText(
        orgName ?? kWhatsappUnavailableFallbackName, t);
  }
  // With no organisation name to give, the "contact them" clause is left out.
  if (error.key == kCannotSendNowKey) {
    return cannotSendNowText(
        orgName == kWhatsappUnavailableFallbackName ? null : orgName, t);
  }
  // A legacy error is today's first-send copy, by its key (legacySendKey), in
  // the flow's language; legacyText keeps the English it was described with.
  if (error.source == EngineErrorSource.legacy) return t(error.key);
  if (!kServerMessageKeys.contains(error.key)) return t(error.key);
  return refusalText(
    key: error.key,
    serverMessage: error.serverMessage,
    texts: texts,
    language: language,
    t: t,
  );
}
