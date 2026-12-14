// Fixed texts of the contact step's entry and code screens (phone and email),
// laid out as the chip introduction is (user, 2026-12-13; config/
// contact_code_screen.dart, screens/contact_code_panel.dart,
// screens/contact_verification_entry.dart): the entry titles and the line
// naming the channels offered, the code screen's title with the code's
// length, where to look, the Sandbox and Development test-mode pill, the card
// saying where the code went (with Change) and keeping it private, and the
// confirmed line. Not customisable; an organisation's own codeSent text still
// wins over the line under the code screen's title. The same keys and English
// as the React Native SDK, so each language translates them once.

const Map<String, String> kContactCodeScreenTexts = {
  'contact.entry.emailTitle': 'Confirm your email',
  'contact.entry.emailIntro': "We'll send a code to check this address is yours.",
  'contact.entry.phoneTitle': 'Confirm your phone number',
  'contact.entry.phoneIntroBoth': "We'll send a code by WhatsApp or SMS to check it's yours.",
  'contact.entry.phoneIntroSms': "We'll send a code by SMS to check it's yours.",
  'contact.entry.phoneIntroWhatsapp': "We'll send a code by WhatsApp to check it's yours.",
  'contact.codeScreen.enterCode': 'Enter the {codeLength}-digit code',
  'contact.codeScreen.enterCodeAlphanumeric': 'Enter the {codeLength}-character code',
  'contact.codeScreen.hintWhatsapp': 'Open WhatsApp to find your code.',
  'contact.codeScreen.hintSms': 'Check your messages for your code.',
  'contact.codeScreen.hintEmail': 'Check your inbox and spam folder.',
  'contact.codeScreen.testModeTitle': 'Test mode',
  'contact.codeScreen.testModeBody': 'Use {code}. No real code was sent.',
  'contact.codeScreen.sentOnWhatsapp': 'Sent on WhatsApp',
  'contact.codeScreen.sentBySms': 'Sent by SMS',
  'contact.codeScreen.sentByEmail': 'Sent by email',
  'contact.codeScreen.change': 'Change',
  'contact.codeScreen.changePhone': 'Change phone number',
  'contact.codeScreen.changeEmail': 'Change email address',
  'contact.codeScreen.privateTitle': 'Keep this code private',
  'contact.codeScreen.privateCompany': 'No one from Toden or {company} will ask for it.',
  'contact.codeScreen.privateNoCompany': 'Don’t share it with anyone.',
  'contact.codeScreen.verifiedPhone': 'Number confirmed',
  'contact.codeScreen.verifiedEmail': 'Email confirmed',
};
