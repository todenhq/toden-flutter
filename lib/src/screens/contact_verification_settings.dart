import '../config/contact_verification.dart';
import '../config/verification_config.dart';
import '../config/whatsapp_optin.dart';
import '../config/whatsapp_optin.dart' as optin show whatsappNotice;

// ─── Contact verification — resolved per-channel settings ─────────────────────
//
// The contact step is one widget mounted twice ('email' | 'phone'), so every
// option has to be read from a different config block per channel. Resolving
// that once here keeps the screen free of `isPhone ? … : …` ladders (and its
// file inside the 200-line limit).

/// Server-side minimum code length (the server clamps codeLength to 4–8).
const int kMinCodeLength = 4;

/// Server-side maximum code length.
const int kMaxCodeLength = 8;

/// The length to size the code field to once a code is out. The server decides
/// it from the pinned workflow and says so; anything but a length it could have
/// sent (an older server sends nothing) falls back to the configured one.
int sentCodeLength(int? sent, int configured) =>
    sent != null && sent >= kMinCodeLength && sent <= kMaxCodeLength ? sent : configured;

final _emailRe = RegExp(r'.+@.+\..+');

/// Deliberately permissive: the real proof of an address is that a code sent to
/// it arrives, and a stricter pattern only rejects addresses that would work.
bool isPlausibleContactEmail(String value) => _emailRe.hasMatch(value);

class ContactChannelSettings {
  final bool isPhone;
  final int codeLength;
  final OtpInputStyle inputStyle;

  /// Letters as well as digits in the code (config `alphanumericCode`).
  final bool alphanumeric;
  final bool required;

  /// Phone only: the delivery channels on offer for the number's country,
  /// WhatsApp first (config/whatsapp_optin.dart phoneChannelsFor). Empty for
  /// email. With more than one, the "Send the code by" row and its sheet
  /// show; the person's choice wins.
  final List<String> offeredChannels;

  /// Phone only: who Core says sends WhatsApp codes (`whatsappSender`).
  final String? whatsappSender;

  /// Phone only: the WhatsApp opt-in notice the step offers (its id goes with
  /// the opt-in), or null when WhatsApp is not on offer
  /// (config/whatsapp_optin.dart).
  final WhatsappNotice? whatsappNotice;

  final int? maxAttempts;

  /// Seed country for the phone field; falls back to the flow's country.
  final String defaultCountry;

  /// The visitor's IP country, pinned to the top of the dial-code picker.
  final String? geoCountry;

  /// The dial-code countries the phone field offers (empty = every country).
  final List<String> dialCountries;

  const ContactChannelSettings({
    required this.isPhone,
    required this.codeLength,
    required this.inputStyle,
    this.alphanumeric = false,
    required this.required,
    required this.offeredChannels,
    this.whatsappNotice,
    this.whatsappSender,
    required this.maxAttempts,
    required this.defaultCountry,
    this.geoCountry,
    this.dialCountries = const [],
  });

  /// The channel used until the person picks otherwise: WhatsApp whenever
  /// Core serves it with a sender, else SMS. Null for email. Only a press of
  /// the main button while it reads "Send code on WhatsApp" opts in.
  String? get defaultChannel => !isPhone
      ? null
      : initialPhoneChannel(offeredChannels, sender: whatsappSender);

  /// The "Send the code by" row shows: more than one channel to choose from.
  bool get showsChannelRow => isPhone && offeredChannels.length > 1;

  /// SMS can carry the code: SMS is in the sheet and "Text me instead"
  /// shows.
  bool get smsFallback => isPhone && smsFallbackOffered(offeredChannels);

  /// Whether the WhatsApp choice shows, and the code panel's "instead" link, for the
  /// person's choice [picked] and the channel Core says carried the code
  /// [shown]. Email offers neither.
  PhoneChannelChoice choice(String? picked, String shown) => !isPhone
      ? const PhoneChannelChoice(showsChoice: false)
      : PhoneChannelChoice.of(offeredChannels, whatsappNotice,
          via: picked ?? defaultChannel ?? 'sms', shown: shown);

  /// Reads the block matching [channel] off [config], applying the same
  /// defaults the server clamps to (6 digits, segmented, required).
  factory ContactChannelSettings.resolve(
    VerificationConfig config,
    String channel, {
    /// Where the visitor appears to be, from the server's IP lookup. The LAST
    /// resort for the phone field: an explicit workflow setting wins, then the
    /// flow's own country. A guess only ever beats an empty field, and nothing
    /// downstream treats it as a claim about the person.
    String? geoCountry,

    /// The phone field's dial-code country: its own channel list
    /// (`countryChannels`) wins over the step's.
    String? country,
  }) {
    final isPhone = channel == 'phone';
    final email = config.emailVerification;
    final phone = config.phoneVerification;

    return ContactChannelSettings(
      isPhone: isPhone,
      codeLength: isPhone ? (phone?.codeLength ?? 6) : (email?.codeLength ?? 6),
      inputStyle: isPhone
          ? (phone?.inputStyle ?? OtpInputStyle.segmented)
          : (email?.inputStyle ?? OtpInputStyle.segmented),
      alphanumeric: isPhone
          ? (phone?.alphanumericCode ?? false)
          : (email?.alphanumericCode ?? false),
      required: isPhone ? (phone?.required ?? true) : (email?.required ?? true),
      offeredChannels: isPhone
          ? phoneChannelsFor(phone?.channels,
              countryChannels: phone?.countryChannels, country: country)
          : const [],
      whatsappNotice: !isPhone
          ? null
          : optin.whatsappNotice(phone?.channels,
              sender: phone?.whatsappSender,
              countryChannels: phone?.countryChannels,
              country: country),
      whatsappSender: isPhone ? phone?.whatsappSender : null,
      maxAttempts: isPhone ? phone?.maxAttempts : email?.maxAttempts,
      defaultCountry:
          phone?.defaultCountry ?? config.country ?? geoCountry ?? '',
      geoCountry: geoCountry,
      dialCountries: isPhone ? (phone?.countries ?? const []) : const [],
    );
  }
}
