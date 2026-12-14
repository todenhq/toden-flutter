// Fixed texts of the tester's "Test data" control on the phone and email
// steps and its "Test numbers" / "Test emails" sheet
// (widgets/test_contacts_picker.dart). Not customisable: a tester tool,
// never applicant copy. One label per outcome a test contact is published
// with; any other outcome shows the server's. The same keys and English as
// the web and React Native SDKs, so each language translates them once.

const Map<String, String> kTestContactsTexts = {
  'testContacts.control': 'Test data',
  'testContacts.body': 'Pick the outcome to simulate',
  'testContacts.phone.title': 'Test numbers',
  'testContacts.email.title': 'Test emails',
  'testContacts.phone.outcome.verified': 'Verifies first time',
  'testContacts.phone.outcome.whatsappUndeliverable': 'WhatsApp fails, then text message',
  'testContacts.phone.outcome.smsFallbackRefused': 'WhatsApp and text message fail',
  'testContacts.phone.outcome.deliveryUnknown': 'Delivery unknown',
  'testContacts.phone.outcome.notServed': 'Number not served',
  'testContacts.phone.outcome.sendLimit': 'Send limit reached',
  'testContacts.phone.outcome.wrongCode': 'Every code is wrong',
  'testContacts.email.outcome.verified': 'Verifies first time',
  'testContacts.email.outcome.undeliverable': 'Bounces',
  'testContacts.email.outcome.sendFailed': 'Send fails',
  'testContacts.email.outcome.wrongCode': 'Every code is wrong',
  'testContacts.email.outcome.sendLimit': 'Send limit reached',
};
