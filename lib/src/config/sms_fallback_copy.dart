import '../i18n/translate.dart';

// ─── The phone step's words around the SMS fallback ──────────────────────────
//
// The web catalogue's keys (contact.error.whatsappUnavailableUseSms,
// contact.error.cannotSendNow), read in the flow's language ([TextFn]), as
// the React Native SDK does. English: i18n/defaults_contact_delivery.dart.

/// Core's 422 `whatsapp_unavailable` on a step that offers SMS: the
/// "Send by text message" button is the way on.
String whatsappUnavailableUseSmsText([TextFn t = defaultText]) =>
    t('contact.error.whatsappUnavailableUseSms');

/// Core's 402: the organisation's credit ran out. Nothing the person can fix,
/// so no "try again" now; with no organisation name the clause is left out.
const kCannotSendNowKey = 'contact.error.cannotSendNow';
String cannotSendNowText(String? orgName, [TextFn t = defaultText]) =>
    orgName == null
        ? t('contact.error.cannotSendNowNoName')
        : t(kCannotSendNowKey, vars: {'orgName': orgName});
