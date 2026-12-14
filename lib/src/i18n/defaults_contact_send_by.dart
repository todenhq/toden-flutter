// Fixed texts of the phone step's "Send the code by" row and its sheet
// (screens/contact_send_by.dart). Not customisable: they name the channel the
// code goes by, next to the WhatsApp button's fixed words. `{channel}` is the
// channel's name (contact.channel.*). The same keys and English as the web
// and React Native SDKs, so each language translates them once.

const Map<String, String> kContactSendByTexts = {
  'contact.sendBy.label': 'Send the code by',
  'contact.sendBy.change': 'Change',
  'contact.sendBy.rowName': 'Send the code by {channel}, change',
  'contact.sendBy.sheetBody': 'Choose how you get your code',
};
