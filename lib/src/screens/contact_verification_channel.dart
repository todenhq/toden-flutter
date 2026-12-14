import '../i18n/translate.dart' show TextFn;

// ─── Contact verification — delivery-channel names ────────────────────────────
//
// The channels' names, for the step's copy and the "Send the code by" row and
// sheet (contact_send_by.dart). The org decides which channels are ON OFFER;
// the person receiving the code decides between them, because only they know
// whether they have WhatsApp installed or whether SMS is reaching them today.

const Map<String, String> kChannelLabels = {
  'sms': 'SMS',
  'whatsapp': 'WhatsApp',
};

/// The text key of each channel's name, for anything that shows it.
const Map<String, String> kChannelLabelKeys = {
  'sms': 'contact.channel.sms',
  'whatsapp': 'contact.channel.whatsapp',
};

/// A channel's name in the flow's language.
String channelLabel(String channel, TextFn t) {
  final key = kChannelLabelKeys[channel];
  return key == null ? channel : t(key);
}
