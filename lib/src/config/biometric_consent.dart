import '../i18n/translate.dart' show TextFn;

// ─── Biometric consent: the contract and the words ───────────────────────────
//
// Some places require a person's consent before face data is collected. The
// server decides whether a session must ask; the SDK asks it once, before the
// flow's first face capture (the liveness or selfie step), and shows one
// screen when it says so: the consent text over "Agree and continue", with a
// link to the biometric data policy when the server gives one. No checkbox and
// no decline button: the flow's own close is the way out. Agreement is final
// for the flow.
//
//   POST /biometric-consent/check  { sessionId?, step, document? }
//     → { show, status, trigger, policyUrl, retentionMonths }
//   POST /biometric-consent/agree  { sessionId?, textVersion, text, locale, step }
//     → { status: 'given', givenAt }
//
// Pure: the shapes, the reading of an answer and the words. The calls and
// their outcomes are config/biometric_consent_flow.dart. MIRRORS the web SDK's
// `lib/biometric-consent.ts` and the React Native SDK's
// `lib/biometricConsent.ts`: the same version, keys and wording.

/// Which wording the person agreed to. Change it whenever the English changes.
const String kBiometricConsentTextVersion = '2026-12-11';

/// How long face data is kept when the server does not say.
const int kDefaultRetentionMonths = 36;

/// How long the check may take before the flow goes on without it.
const Duration kBiometricConsentCheckTimeout = Duration(seconds: 8);

/// The server's limits on what /agree accepts.
const int kConsentTextMax = 4000;
const int kConsentLocaleMax = 16;

/// The screen's text keys (i18n/defaults_biometric_consent.dart).
const String kBiometricConsentTitleKey = 'biometricConsent.title';
const List<String> kBiometricConsentParagraphKeys = [
  'biometricConsent.body.collect',
  'biometricConsent.body.purpose',
  'biometricConsent.body.sharing',
  'biometricConsent.body.retention',
];
const String kBiometricConsentPolicyLinkKey = 'biometricConsent.policyLink';
const String kBiometricConsentAgreeKey = 'biometricConsent.agreeButton';
const String kBiometricConsentErrorKey = 'general.error.unknown';

const Set<String> _statuses = {'not_required', 'pending', 'given', 'declined'};

String? _text(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// What the check answered.
class BiometricConsentCheck {
  final bool show;
  final String? status;
  final String? trigger;

  /// Only a web address; anything else is no link at all.
  final String? policyUrl;
  final num? retentionMonths;

  const BiometricConsentCheck({
    required this.show,
    this.status,
    this.trigger,
    this.policyUrl,
    this.retentionMonths,
  });

  /// PURE. The answer read defensively; null when it is not one.
  static BiometricConsentCheck? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final show = raw['show'];
    if (show is! bool) return null;
    final status = raw['status'];
    final url = _text(raw['policyUrl']);
    final months = raw['retentionMonths'];
    return BiometricConsentCheck(
      show: show,
      status: status is String && _statuses.contains(status) ? status : null,
      trigger: _text(raw['trigger']),
      policyUrl: url != null && RegExp(r'^https?://', caseSensitive: false).hasMatch(url) ? url : null,
      retentionMonths: months is num && months.isFinite ? months : null,
    );
  }
}

/// PURE. The months the text names: the server's whole positive number, else the default.
int retentionMonthsOf(num? value) =>
    value != null && value == value.roundToDouble() && value > 0 ? value.toInt() : kDefaultRetentionMonths;

/// The screen's words in the flow's language, with the months filled in.
class BiometricConsentCopy {
  final String title;
  final List<String> paragraphs;
  final String policyLink;
  final String agree;

  const BiometricConsentCopy({
    required this.title,
    required this.paragraphs,
    required this.policyLink,
    required this.agree,
  });

  /// What is sent to /agree: the title and the paragraphs, as shown.
  String get text {
    final all = [title, ...paragraphs].join('\n\n');
    return all.length > kConsentTextMax ? all.substring(0, kConsentTextMax) : all;
  }
}

/// PURE. The screen's words through [t], with the months filled in.
BiometricConsentCopy biometricConsentCopy(TextFn t, num? retentionMonths) {
  final months = retentionMonthsOf(retentionMonths);
  return BiometricConsentCopy(
    title: t(kBiometricConsentTitleKey),
    paragraphs: [for (final key in kBiometricConsentParagraphKeys) t(key, vars: {'months': months})],
    policyLink: t(kBiometricConsentPolicyLinkKey),
    agree: t(kBiometricConsentAgreeKey),
  );
}

/// PURE. The language the text was SHOWN in: the flow's language, unless no
/// translation of these words exists yet and the person read them in English.
String consentLocale(String flowLanguage, BiometricConsentCopy shown, BiometricConsentCopy english) {
  final inEnglish = shown.text == english.text;
  final isEnglish = RegExp(r'^en\b', caseSensitive: false).hasMatch(flowLanguage);
  final code = inEnglish && !isEnglish ? 'en' : (flowLanguage.isEmpty ? 'en' : flowLanguage);
  return code.length > kConsentLocaleMax ? code.substring(0, kConsentLocaleMax) : code;
}

/// PURE. The step the face is captured on: a selfie when the liveness check is off.
String biometricConsentStepOf({required bool enableLiveness}) => enableLiveness ? 'liveness' : 'selfie';

/// PURE. The ID captured before the face, when there is one: the back's upload first.
Map<String, String>? consentDocumentOf({String? country, String? idType, String? front, String? back}) {
  final c = _text(country)?.toUpperCase();
  final type = _text(idType);
  final mediaId = _text(back) ?? _text(front);
  final document = <String, String>{
    if (c != null && RegExp(r'^[A-Z]{2}$').hasMatch(c)) 'country': c,
    if (type != null) 'idType': type,
    if (mediaId != null) 'mediaId': mediaId,
  };
  return document.isEmpty ? null : document;
}
