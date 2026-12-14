import '../i18n/translate.dart';

// ─── The WhatsApp choice on the phone step ───────────────────────────────────
//
// Core sends a phone code by WhatsApp only when the person chose it, on this
// screen, and keeps evidence of what they saw: the notice id, its locale, the
// SHA-256 of the notice's exact text, when it was shown and whether an SMS
// fallback line was shown. WhatsApp is the default (user decision 2026-12-13):
// under the number one row says which channel sends the code ("Send the code
// by WhatsApp", with Change), and the main button reads "Send code on
// WhatsApp" while WhatsApp is chosen. A press of that button is the opt-in
// (tap to consent), so the text Core records as shown is its label, with no
// organisation name in it. With SMS chosen the button is the ordinary "Send
// code" and sends no opt-in. `fallbackShown` is always false. Each notice
// names one sender: Toden's (`whatsapp_otp_toden_v4`, Toden's own WhatsApp
// sender) or the organisation's (`whatsapp_otp_v4`, its own WhatsApp
// account), and a send checks the notice against who sends. The WhatsApp
// label is Core's words, byte for byte, and is not a customisable or
// translated text: shown in other words, the evidence would describe a choice
// the person never saw. Core holds these notices in English only (`en`) and
// refuses any other locale, so the label shows in English in every language
// until Core registers a translated notice; the row and its sheet are ordinary
// translated step texts. Changed wording is a new notice id in Core first (v3,
// "Send on WhatsApp" from the two-button choice, stays accepted for older
// SDKs). test/whatsapp_optin_vectors.json pins all of it for the three SDKs
// (the web SDK's lib/whatsapp-optin.ts, React Native's
// config/whatsapp-optin.ts).
//
// Pure, so the rules are tested without pumping the screen.

const String kWhatsappNoticeLocale = 'en';
const String kTodenNoticeId = 'whatsapp_otp_toden_v4';
const String kOrganisationNoticeId = 'whatsapp_otp_v4';

/// The main button's words while WhatsApp is chosen: fixed, since they are
/// what the person agrees to.
const String kSendCodeOnWhatsapp = 'Send code on WhatsApp';

/// Each notice's text: the button's label, since its press is the opt-in.
const Map<String, String> _noticeTexts = {
  kTodenNoticeId: kSendCodeOnWhatsapp,
  kOrganisationNoticeId: kSendCodeOnWhatsapp,
};

/// The served senders that can carry a WhatsApp code; any of them makes
/// WhatsApp the default.
const List<String> _servedSenders = ['toden', 'organisation', 'simulated'];

/// The order the channels show in: WhatsApp first, as Core tries them.
const List<String> _channelOrder = ['whatsapp', 'sms'];

/// The code screen's way to SMS after a WhatsApp code (a translated step text).
const String kTextMeInsteadKey = 'contact.code.textInstead';

/// The key of Core's 400 `consent_notice_retired` / `consent_notice_unknown`,
/// as the engine records it.
const String kWhatsappNoticeRefusedKey = 'contact.error.whatsappNoticeRefused';

/// The alert key for Core's 422 `whatsapp_unavailable` (the web catalogue's).
const String kWhatsappUnavailableKey = 'contact.error.whatsappUnavailable';

/// Who to contact when the organisation's name is unknown (English; shown as
/// [kOrgFallbackNameKey] in the flow's language).
const String kWhatsappUnavailableFallbackName =
    'the organisation that asked you to verify';
const String kOrgFallbackNameKey = 'contact.error.orgFallbackName';

/// Who to contact when WhatsApp is unavailable: the served name, else the
/// host's, else a plain description.
String contactOrgName(Object? served, Object? host) {
  for (final name in [served, host]) {
    if (name is String && name.trim().isNotEmpty) return name.trim();
  }
  return kWhatsappUnavailableFallbackName;
}

String _orgNameIn(String orgName, TextFn t) =>
    orgName == kWhatsappUnavailableFallbackName ? t(kOrgFallbackNameKey) : orgName;

/// The refused notice's words when the step offers SMS.
String whatsappNoticeRefusedText([TextFn t = defaultText]) =>
    t(kWhatsappNoticeRefusedKey);

/// The same refusal on a WhatsApp-only step, which has no SMS to offer.
String whatsappNoticeRefusedNoSmsText(String orgName,
        [TextFn t = defaultText]) =>
    t('contact.error.whatsappNoticeRefusedNoSms',
        vars: {'orgName': _orgNameIn(orgName, t)});

/// The alert when Core cannot send by WhatsApp and the workflow has no other
/// channel.
String whatsappUnavailableText(String orgName, [TextFn t = defaultText]) =>
    t(kWhatsappUnavailableKey, vars: {'orgName': _orgNameIn(orgName, t)});

/// The notice the person agrees to by pressing "Send code on WhatsApp": its
/// id and text.
class WhatsappNotice {
  final String noticeId;
  final String text;
  const WhatsappNotice({required this.noticeId, required this.text});
}

/// The sender the notice names: the organisation's own account (`organisation`)
/// only when Core says so, else Toden's (`toden`). Core's `toden` and
/// `simulated` (Sandbox and Development, where nothing is really sent) and
/// anything unknown all read as Toden's.
String whatsappSenderKind(Object? served) =>
    served == 'organisation' ? 'organisation' : 'toden';

/// A notice's exact words: Core digests the same text.
String whatsappNoticeText(String noticeId) => _noticeTexts[noticeId] ?? '';

/// The phone step's channels, normalised: never empty, unknown values dropped.
List<String> offeredPhoneChannels(List<String>? channels) {
  final known = (channels ?? const <String>[])
      .where((c) => c == 'sms' || c == 'whatsapp')
      .toSet()
      .toList();
  return known.isEmpty ? const ['sms'] : known;
}

/// The channels a number of [country] can get, WhatsApp first: the
/// country's own served list ([countryChannels]) when it has one, else the
/// served [channels]. Unknown values are dropped and the list is never empty
/// (SMS). Core lists WhatsApp only when it can route a WhatsApp code.
List<String> phoneChannelsFor(List<String>? channels,
    {Map<String, List<String>>? countryChannels, String? country}) {
  final own = country == null || country.isEmpty
      ? null
      : countryChannels?[country.toUpperCase()];
  final listed = own != null && own.isNotEmpty ? own : channels;
  final offered = offeredPhoneChannels(listed);
  return [for (final c in _channelOrder) if (offered.contains(c)) c];
}

/// WhatsApp is on offer when the channels for the number list it. The
/// workflow's `consent.whatsappOptIn` setting alone does not offer it.
bool whatsappOffered(List<String>? channels,
        {Map<String, List<String>>? countryChannels, String? country}) =>
    phoneChannelsFor(channels, countryChannels: countryChannels, country: country)
        .contains('whatsapp');

/// The notice for the step, or null when WhatsApp is not on offer (the step
/// then sends by SMS). It names no organisation, so it needs no served name.
WhatsappNotice? whatsappNotice(List<String>? channels,
    {required Object? sender,
    Map<String, List<String>>? countryChannels,
    String? country}) {
  if (!whatsappOffered(channels,
      countryChannels: countryChannels, country: country)) {
    return null;
  }
  final id = whatsappSenderKind(sender) == 'organisation'
      ? kOrganisationNoticeId
      : kTodenNoticeId;
  return WhatsappNotice(noticeId: id, text: whatsappNoticeText(id));
}

/// The channel the step starts on, and starts on again when the country
/// changes: WhatsApp when it is on offer and either Core served who sends it
/// (toden, organisation or simulated) or it is the only channel offered,
/// else the first other channel, else SMS.
String initialPhoneChannel(List<String>? channels,
    {Object? sender,
    Map<String, List<String>>? countryChannels,
    String? country}) {
  final offered = phoneChannelsFor(channels,
      countryChannels: countryChannels, country: country);
  if (offered.contains('whatsapp') &&
      (_servedSenders.contains(sender) || offered.length == 1)) {
    return 'whatsapp';
  }
  return offered.firstWhere((c) => c != 'whatsapp', orElse: () => 'sms');
}

/// SMS can carry the code: "Text me instead" shows, and SMS is in the
/// Change sheet.
bool smsFallbackOffered(List<String>? channels,
        {Map<String, List<String>>? countryChannels, String? country}) =>
    phoneChannelsFor(channels, countryChannels: countryChannels, country: country)
        .contains('sms');

/// What the phone step offers around the channel, from the person's choice
/// ([via]) and the channel Core says carried the code ([shown]).
class PhoneChannelChoice {
  /// The channel row and the consent button replace the old picker and the
  /// Send button whenever there is a notice, that is whenever WhatsApp is
  /// offered.
  final bool showsChoice;

  /// "Text me instead" after WhatsApp, where SMS is offered; WhatsApp again
  /// after Core fell back to SMS, only for a person who pressed "Send code on
  /// WhatsApp", since a WhatsApp send needs that press first.
  final String? otherChannel;

  const PhoneChannelChoice({required this.showsChoice, this.otherChannel});

  factory PhoneChannelChoice.of(
    List<String>? channels,
    WhatsappNotice? notice, {
    required String via,
    required String shown,
  }) {
    final String? other = shown == 'whatsapp'
        ? (smsFallbackOffered(channels) ? 'sms' : null)
        : notice != null && via == 'whatsapp'
            ? 'whatsapp'
            : null;
    return PhoneChannelChoice(
      showsChoice: notice != null,
      otherChannel: other,
    );
  }
}

/// `consent` for `/contact/send`: present only for a WhatsApp send the person
/// chose by pressing "Send code on WhatsApp". `fallbackShown` is always false: the step
/// shows no fallback line (owner decision, 2026-12-10).
Map<String, dynamic>? whatsappConsent(
        String? via, WhatsappNotice? notice, DateTime shownAt) =>
    via != 'whatsapp' || notice == null
        ? null
        : {
            'whatsappOptIn': {
              'noticeId': notice.noticeId,
              'locale': kWhatsappNoticeLocale,
              'shownAt': shownAt.toUtc().toIso8601String(),
              'fallbackShown': false,
            },
          };
