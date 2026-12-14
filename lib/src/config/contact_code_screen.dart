import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import '../i18n/business_variants.dart' show businessKey;
import '../i18n/translate.dart' show TextFn, WorkflowTexts;
import 'test_ids.dart' show testIdsOffered;

// ─── The contact step's entry and code screens ──────────────────────────────
//
// What the screens say, phone and email, laid out as the chip introduction is
// (nfc_intro_view.dart; user, 2026-12-13, ported from React Native's
// lib/contact-code-screen.ts and config/contact.ts contactEntryCopy):
// - entry: "Confirm your phone number" / "Confirm your email" beside the
//   hero, with a line naming only the channels offered (business flows keep
//   their business line);
// - code: "Enter the 6-digit code" with where to look under it (an
//   organisation's own codeSent text wins over that line), the Sandbox and
//   Development test-mode pill naming Core's test code (zeros, the code's
//   length), and the card: where the code went (a number in international
//   format) with the channel that carried it, and keeping the code private,
//   naming the organisation when its name is known.
// Once the code checks, a drawn check and "Number confirmed" / "Email
// confirmed" hold for [kVerifiedBeat] before the flow moves on. Under reduced
// motion nothing scales, shakes or cascades ([OtpMotion.still]).
//
// Pure, so the rules are tested without pumping the screen.

/// How long the verified check holds before the next step.
const Duration kVerifiedBeat = Duration(milliseconds: 700);

/// The old "code sent" texts an organisation may have customised: any of
/// them set keeps its words in place of the hint under the title.
const Map<bool, List<String>> _kCustomisedSentKeys = {
  true: [
    'contact.phone.codeSent',
    'contact.phone.codeSentAlphanumeric',
    'contact.phone.codeSentNoChannel',
    'contact.phone.codeSentNoChannelAlphanumeric',
  ],
  false: ['contact.email.codeSent', 'contact.email.codeSentAlphanumeric'],
};

/// PURE. Whether the organisation wrote its own codeSent text for the step,
/// in any language.
bool codeSentCustomised(WorkflowTexts? texts, {required bool isPhone}) {
  if (texts == null) return false;
  for (final byKey in texts.values) {
    for (final key in _kCustomisedSentKeys[isPhone]!) {
      if ((byKey[key] ?? '').trim().isNotEmpty) return true;
    }
  }
  return false;
}

/// PURE. The organisation's own codeSent key for the step: by whether a
/// channel is named on the phone step, and letters codes.
String codeSentKey(
    {required bool isPhone, required bool alphanumeric, bool channelNamed = true}) {
  final key = !isPhone
      ? 'contact.email.codeSent'
      : channelNamed
          ? 'contact.phone.codeSent'
          : 'contact.phone.codeSentNoChannel';
  return alphanumeric ? '${key}Alphanumeric' : key;
}

/// PURE. Where the code went, as the person typed it: a number in
/// international format (as the phone field shows it), an address as is.
String sentDestination(String destination, {required bool isPhone}) {
  if (!isPhone || destination.isEmpty) return destination;
  try {
    final formatted = PhoneNumber.parse(destination)
        .format(format: PhoneNumberFormat.international);
    return formatted.isEmpty ? destination : formatted;
  } catch (_) {
    return destination;
  }
}

/// PURE. The title beside the hero, with the code's real length.
String enterCodeKey({required bool alphanumeric}) => alphanumeric
    ? 'contact.codeScreen.enterCodeAlphanumeric'
    : 'contact.codeScreen.enterCode';

/// PURE. The line under the title: where to look for the code, by the
/// channel Core says carried it ([shown]).
String codeHintKey({required bool isPhone, required String shown}) => !isPhone
    ? 'contact.codeScreen.hintEmail'
    : shown == 'whatsapp'
        ? 'contact.codeScreen.hintWhatsapp'
        : 'contact.codeScreen.hintSms';

/// PURE. The card's caption for where the code went.
String sentByKey({required bool isPhone, required String shown}) => !isPhone
    ? 'contact.codeScreen.sentByEmail'
    : shown == 'whatsapp'
        ? 'contact.codeScreen.sentOnWhatsapp'
        : 'contact.codeScreen.sentBySms';

/// PURE. The privacy row's caption key and its organisation, when known.
({String key, String? company}) privateCaption(String? company) =>
    company == null
        ? (key: 'contact.codeScreen.privateNoCompany', company: null)
        : (key: 'contact.codeScreen.privateCompany', company: company);

/// PURE. The organisation's name for the privacy row, in the header's order:
/// the host's appearance name, else the served one. None when unknown, or
/// when it is Toden itself, which the line already names.
String? companyName(String? host, String? served) {
  for (final name in [host, served]) {
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) continue;
    return trimmed.toLowerCase() == 'toden' ? null : trimmed;
  }
  return null;
}

/// PURE. The accessible name of Change.
String changeNameKey({required bool isPhone}) => isPhone
    ? 'contact.codeScreen.changePhone'
    : 'contact.codeScreen.changeEmail';

/// PURE. The test-mode pill shows in Sandbox and Development only.
bool testModeChipShown(String? environment) => testIdsOffered(environment);

/// PURE. Core's test code there: zeros, the code's length.
String testModeCode(int codeLength) => '0' * codeLength;

/// PURE. The verified line.
String verifiedLineKey({required bool isPhone}) => isPhone
    ? 'contact.codeScreen.verifiedPhone'
    : 'contact.codeScreen.verifiedEmail';

/// PURE. The entry screen's title and line beside the hero. The phone line
/// names only the channels [offered] for the number's country; a scoped
/// business flow keeps its business line.
({String title, String intro}) contactEntryCopy(
  TextFn t, {
  required bool isPhone,
  required List<String> offered,
  bool scopedBusiness = false,
}) {
  final title = t(isPhone
      ? businessKey('contact.entry.phoneTitle', scopedBusiness)
      : businessKey('contact.entry.emailTitle', scopedBusiness));
  final whatsapp = offered.contains('whatsapp');
  final sms = offered.contains('sms') || offered.isEmpty;
  if (scopedBusiness) {
    if (!isPhone) return (title: title, intro: t('contact.email.intro.business'));
    final only = offered.length == 1 ? offered.first : null;
    if (only == null || whatsapp) {
      return (title: title, intro: t('contact.phone.introNoChannel.business'));
    }
    return (
      title: title,
      intro: t('contact.phone.intro.business',
          vars: {'channel': t('contact.channel.$only')}),
    );
  }
  if (!isPhone) return (title: title, intro: t('contact.entry.emailIntro'));
  final key = whatsapp && sms
      ? 'contact.entry.phoneIntroBoth'
      : whatsapp
          ? 'contact.entry.phoneIntroWhatsapp'
          : 'contact.entry.phoneIntroSms';
  return (title: title, intro: t(key));
}

/// The code cells' motion: a typed cell pops in, a paste cascades, a delete
/// fades, a wrong code shakes the row. [still] (reduced motion) zeroes all
/// of it; colour and text feedback stay.
class OtpMotion {
  final bool still;
  const OtpMotion({required this.still});

  /// A newly filled cell: scale 0.85 to 1 and opacity 0 to 1.
  Duration get pop => still ? Duration.zero : const Duration(milliseconds: 160);

  /// A cleared cell's fade.
  Duration get fade => still ? Duration.zero : const Duration(milliseconds: 100);

  /// The wrong-code shake of the row.
  Duration get shake =>
      still ? Duration.zero : const Duration(milliseconds: 300);

  /// The shake's reach either side, in logical pixels.
  double get shakeAmplitude => still ? 0 : 8;

  /// The scale a new cell's character starts at.
  double get popFrom => still ? 1 : 0.85;

  /// The delay before cell [index] of a paste that filled [from] onwards
  /// starts its pop: 35 ms a cell, left to right.
  Duration cascadeDelay(int index, int from) => still || index <= from
      ? Duration.zero
      : Duration(milliseconds: 35 * (index - from));

  /// The drawn check's stroke.
  Duration get checkDraw =>
      still ? Duration.zero : const Duration(milliseconds: 380);
}
