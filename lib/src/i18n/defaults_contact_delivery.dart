// The phone code engine's words (4.9.0): the delivery status line under the
// code field, the resend control's waiting and ready states, and the alerts
// the engine path writes (config/contact_engine_state.dart).
//
// The KEYS and English are the web SDK's (i18n/groups/contact-delivery.ts and
// contact-code.ts), pinned byte for byte by `texts` in
// test/contact_engine_vectors.json. None is customisable: they are status
// lines and errors, which every SDK keeps as it wrote them, so they sit apart
// from kDefaultTexts and resolveText reads them as a fallback. Three error
// keys can still be overridden through `texts`, read directly by
// config/contact_engine_copy.dart refusalText. Part of kEnglishTexts
// (i18n/english_texts.dart), so the pipeline translates them.

const Map<String, String> kContactDeliveryTexts = {
  // No line while a code is on its way or sent (owner, 2026-12-10): only
  // news the person must know.
  'contact.delivery.smsFallbackSent':
      "We've sent your code by text message instead.",
  'contact.delivery.expired': 'This code has expired. Send a new one.',
  // Not confirmed is never failed: the code may still arrive, and it works.
  'contact.delivery.unknown':
      'Your code may still arrive. Enter it when it does, or resend the code.',
  'contact.delivery.unknownNoResend':
      'Your code may still arrive. Enter it when it does.',
  'contact.delivery.unknownWhatsapp':
      'Your code may still arrive on WhatsApp. Enter it when it does, or resend the code.',
  'contact.delivery.unknownWhatsappNoResend':
      'Your code may still arrive on WhatsApp. Enter it when it does.',
  'contact.delivery.failed':
      'We could not send the code. Resend the code to try again.',
  'contact.delivery.failedNoResend': 'We could not send the code.',
  // Core's `delivery.reason` `sms_fallback_refused`: neither WhatsApp nor the
  // text message that should follow it worked.
  'contact.delivery.failedFallbackRefused':
      'We could not send your code by WhatsApp or by text message. Resend the code to try again.',
  'contact.delivery.failedFallbackRefusedNoResend':
      'We could not send your code by WhatsApp or by text message.',
  'contact.delivery.failedFallbackRefusedSendNew':
      'We could not send your code by WhatsApp or by text message. Send a new code to try again.',
  // Under a "Send a new code" primary, which stands in for Resend.
  'contact.delivery.unknownSendNew':
      'We could not confirm delivery yet. Wait a moment or send a new code.',
  'contact.delivery.failedSendNew':
      'We could not send the code. Send a new code to try again.',
  // {label} is the org's own `contact.code.resend`, so it leads the visible
  // countdown as it leads the name. The name holds this visible label, not
  // the ticking time (accepted deviation from a strict WCAG 2.5.3 reading).
  'contact.delivery.resendIn': '{label} in {time}',
  // A waiting control's name is `{its visible label}, not available yet`.
  'contact.a11y.notAvailableYet': 'not available yet',
  'contact.delivery.resendReady': 'You can resend the code now.',
  // The same, when "Send a new code" is the only control (A11Y-01).
  'contact.delivery.sendNewReady': 'You can send a new code now.',
  'contact.delivery.resendLimit':
      'No more codes can be sent. Enter the last code you received.',
  'contact.delivery.resendPaused':
      'Codes cannot be resent right now. Enter the last code you received.',
  'contact.error.countryNotSupported':
      'Phone verification is not available for numbers in this country yet.',
  'contact.error.numberTypeNotSupported':
      'This number cannot receive verification codes. Use a mobile number.',
  'contact.error.engineUnavailable':
      'Phone codes are briefly unavailable. Try again in a moment.',
  'contact.error.codeAlreadyUsed':
      'This code has already been used. Send a new code to continue.',
  'contact.error.codeAlreadySent':
      'A code was already sent to this number. Enter that code to continue.',
  'contact.error.resendInstead':
      'We cannot start a new code for this number yet. Resend the code '
          'instead.',
  'contact.error.sendNotYet':
      'We cannot send a new code to this number yet. Try again in a few '
          'minutes.',
  'contact.error.codeInvalid':
      'This code is no longer valid. Request a new one.',
  'contact.error.codeExpired': 'This code has expired. Request a new one.',
  'contact.error.rateLimited':
      "We can't send a code right now. Please wait a moment and try again.",
  // Why Core would not send a code (config/contact_rate_limit.dart): a
  // known wait counts down.
  'contact.error.waitSecond':
      'A code was just sent to this number. You can ask for a new one in '
          '{count} second.',
  'contact.error.waitSeconds':
      'A code was just sent to this number. You can ask for a new one in '
          '{count} seconds.',
  'contact.error.waitMinute':
      'A code was just sent to this number. You can ask for a new one in '
          '{count} minute.',
  'contact.error.waitMinutes':
      'A code was just sent to this number. You can ask for a new one in '
          '{count} minutes.',
  'contact.error.destinationLimit':
      'This number has had several codes recently. Please wait a few minutes '
          'and try again.',
  'contact.error.sessionCodeLimit':
      "You've reached the number of codes for this verification. Please start "
          'again or contact {orgName}.',
  'contact.error.limitedTryLater':
      "We can't send a code right now. Please try again in a few minutes.",
  'contact.error.sendFailed': 'We could not send the code. Please try again.',
  'contact.error.network':
      'Network error. Check your connection and try again.',
  'contact.error.generic': 'Something went wrong. Please try again.',
};
