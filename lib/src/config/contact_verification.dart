// ─── Contact verification config ──────────────────────────────────────────────
//
// Optional email / phone OTP steps shown right after consent. The org authors
// these in the workflow builder; the SDK collects a destination, sends a code,
// and verifies it — the proof token rides the verify submission. Mirrors the
// web SDK's Email/PhoneVerificationConfig.

import 'whatsapp_optin.dart';

enum OtpInputStyle {
  segmented,
  text;

  static OtpInputStyle fromString(String? raw) =>
      raw == 'text' ? OtpInputStyle.text : OtpInputStyle.segmented;
}

int _clampCodeLength(Object? raw) {
  final n = (raw as num?)?.toInt() ?? 6;
  return n < 4 ? 4 : (n > 8 ? 8 : n);
}

class EmailVerificationConfig {
  final bool enabled;

  /// When false, the step offers a "skip for now" affordance. Default true.
  final bool required;

  /// OTP length (clamped 4–8, default 6).
  final int codeLength;

  /// Server-enforced attempt budget (default 3) — the client never counts.
  final int maxAttempts;
  final OtpInputStyle inputStyle;

  /// Letters as well as digits in the code (`alphanumericCode`; default false,
  /// digits only). The server sends from 23456789ABCDEFGHJKMNPQRSTUVWXYZ and
  /// compares without regard to case; the field takes any letter or digit.
  final bool alphanumericCode;

  /// Decline the session when a code's attempts run out
  /// (`declineOnLastAttempt`; default false: the applicant can request a new
  /// code). The server enforces it and answers `session_declined`
  /// (config/session_declined.dart); the SDK only shows the ending.
  final bool declineOnLastAttempt;

  /// Work addresses only (`corporateOnly`). The server refuses a free-provider
  /// address at send (`invalid_destination`, reason
  /// `corporate_email_required`); the SDK does not pre-check it.
  final bool corporateOnly;

  const EmailVerificationConfig({
    this.enabled = false,
    this.required = true,
    this.codeLength = 6,
    this.maxAttempts = 3,
    this.inputStyle = OtpInputStyle.segmented,
    this.alphanumericCode = false,
    this.declineOnLastAttempt = false,
    this.corporateOnly = false,
  });

  factory EmailVerificationConfig.fromJson(Map<String, dynamic> json) =>
      EmailVerificationConfig(
        enabled: json['enabled'] as bool? ?? false,
        required: json['required'] as bool? ?? true,
        codeLength: _clampCodeLength(json['codeLength']),
        maxAttempts: (json['maxAttempts'] as num?)?.toInt() ?? 3,
        inputStyle: OtpInputStyle.fromString(json['inputStyle'] as String?),
        alphanumericCode: json['alphanumericCode'] == true,
        declineOnLastAttempt: json['declineOnLastAttempt'] == true,
        corporateOnly: json['corporateOnly'] == true,
      );
}

class PhoneVerificationConfig {
  final bool enabled;
  final bool required;
  final int codeLength;
  final int maxAttempts;
  final OtpInputStyle inputStyle;

  /// Letters as well as digits in the code (`alphanumericCode`; default false).
  final bool alphanumericCode;

  /// Decline the session when a code's attempts run out
  /// (`declineOnLastAttempt`; default false: the applicant can request a new
  /// code). The server enforces it and answers `session_declined`
  /// (config/session_declined.dart); the SDK only shows the ending.
  final bool declineOnLastAttempt;

  /// Delivery channels on offer (`sms` / `whatsapp`). The org chooses what is
  /// offered; when there is more than one, the USER picks between them on the
  /// step — only they know whether they have WhatsApp installed.
  final List<String> channels;

  /// A country's own channel list (ISO-2, upper case, to channels), served as
  /// the workflow saved it; a number of that country gets it instead of
  /// [channels] (config/whatsapp_optin.dart phoneChannelsFor).
  final Map<String, List<String>> countryChannels;

  /// Show the WhatsApp opt-in before a code is sent by WhatsApp
  /// (`consent.whatsappOptIn`; set by the workflow). The opt-in shows whenever
  /// WhatsApp is on offer; this also offers it when Core picks the channel
  /// itself and lists SMS only (config/whatsapp_optin.dart).
  final bool whatsappOptIn;

  /// Who sends WhatsApp codes (`whatsappSender`, served by Core):
  /// `organisation` when the step sends from the organisation's own WhatsApp
  /// account, which picks the organisation's opt-in notice; `toden` for
  /// Toden's own sender; `simulated` in Sandbox and Development, where the
  /// server only pretends to send and the step reads it as Toden's. Anything
  /// but `organisation`: Toden's sender and notice (config/whatsapp_optin.dart).
  final String? whatsappSender;

  /// Default dial-code country (ISO-2); falls back to the flow's country.
  final String? defaultCountry;

  /// The dial-code countries the phone field offers (ISO-2, upper case);
  /// empty offers every country. With one, its code is shown fixed, with no
  /// picker. The web SDK's `phoneVerification.countries`.
  final List<String> countries;

  const PhoneVerificationConfig({
    this.enabled = false,
    this.required = true,
    this.codeLength = 6,
    this.maxAttempts = 3,
    this.inputStyle = OtpInputStyle.segmented,
    this.alphanumericCode = false,
    this.declineOnLastAttempt = false,
    this.channels = const ['sms'],
    this.countryChannels = const {},
    this.whatsappOptIn = false,
    this.whatsappSender,
    this.defaultCountry,
    this.countries = const [],
  });

  /// Offered channels, normalised — never empty, unknown values dropped.
  List<String> get offeredChannels => offeredPhoneChannels(channels);

  /// The first offered channel. The step itself starts on WhatsApp whenever
  /// its opt-in notice can be shown (screens/contact_verification_settings.dart).
  String get via => offeredChannels.first;

  factory PhoneVerificationConfig.fromJson(Map<String, dynamic> json) =>
      PhoneVerificationConfig(
        enabled: json['enabled'] as bool? ?? false,
        required: json['required'] as bool? ?? true,
        codeLength: _clampCodeLength(json['codeLength']),
        maxAttempts: (json['maxAttempts'] as num?)?.toInt() ?? 3,
        inputStyle: OtpInputStyle.fromString(json['inputStyle'] as String?),
        alphanumericCode: json['alphanumericCode'] == true,
        declineOnLastAttempt: json['declineOnLastAttempt'] == true,
        channels: ((json['channels'] as List?) ?? const ['sms'])
            .map((e) => e.toString())
            .toList(growable: false),
        countryChannels: _countryChannelsOf(json['countryChannels']),
        whatsappOptIn: json['consent'] is Map &&
            (json['consent'] as Map)['whatsappOptIn'] == true,
        whatsappSender: json['whatsappSender'] is String
            ? json['whatsappSender'] as String
            : null,
        defaultCountry: json['defaultCountry'] as String?,
        countries: ((json['countries'] as List?) ?? const [])
            .map((e) => e.toString().toUpperCase())
            .toList(growable: false),
      );
}

/// The served `countryChannels`, read leniently: entries that are not a list
/// are dropped, and keys are upper-cased ISO-2 codes.
Map<String, List<String>> _countryChannelsOf(Object? raw) {
  if (raw is! Map) return const {};
  return {
    for (final entry in raw.entries)
      if (entry.value is List)
        entry.key.toString().toUpperCase():
            (entry.value as List).map((e) => e.toString()).toList(growable: false),
  };
}
