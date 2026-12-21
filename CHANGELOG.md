## 4.10.0 (2026-12-21)

No breaking changes and no public API changes. **Flutter: rebuild the app.** Native code changed (the plugin's new `network` method on iOS and Android), so a hot restart is not enough: run `pod install` and make a new build.** Deploy Toden Core before this release: it reads the network report and the device fingerprint the session start now carries.

- **Added: the device fingerprint goes with the session start.** With Device Intelligence on, `/session/start` now carries the quick fingerprint (the install id, the clock's time zone, the screen, the languages, the model), so a session declined before it submits (the liveness limit, a used-up code) still gets a device report. The attestation and the integrity checks still go only with the submission. Nothing is sent when Device Intelligence is off.
- **Added: the phone's own report of its network.** With Device Intelligence on, the fingerprint now carries `network`: whether a VPN is up (iOS and Android) and, on Android, the SIM card's country and the country of the mobile network the phone is on, and on iOS the country chosen in the phone's Region setting (iOS stopped telling apps the SIM's country in iOS 16.4, and the Region setting is kept apart from the language, so a phone in Lagos set to English (US) usually still says Nigeria). A VPN hides the address but not these, and Core uses them to say where a person behind a VPN most likely is. No new permission and no prompt: on Android the VPN is read from the connectivity service when the app already holds `ACCESS_NETWORK_STATE`, and otherwise from the network interface names. **Native code changed (the plugin's `network` method on iOS and Android): rebuild the app.**
- **Fixed: the flash could stay on a dark screen for good.** Before the first colour the SDK raises the screen and locks the camera, and it waited for both with no limit. A camera that never answers left 3D Flash Check and 3D Max dark, and the step could not finish. Each now waits at most 0.6 seconds, then the flash goes ahead untuned. A raise or lock that lands later is undone when it lands, and the screen raise is restored exactly once. Dart only: no rebuild needed.

## 4.9.0 (2026-12-14)

No breaking changes to the public API. **Native changes that host apps must take up:**

- **Flutter: rebuild the app.** Native code changed (the camera list and the signed document photos), so a hot restart is not enough: run `pod install` and make a new build. The iOS plugin lists the iPhone's combined back cameras (triple, dual wide and dual) for the camera choice (`CombinedCameras.swift`) and forgets an App Attest key it can no longer use (`AppAttest.swift`); the Android plugin lists the device's cameras for its native document camera and prepares Play Integrity differently. No new permissions.
- **Flutter on Android: set `minSdkVersion` to at least 24 (Android 7.0), up from 21**, in `android/app/build.gradle`. It is Flutter's own default, and the plugin's camera, NFC, voice and web view dependencies already needed it, so most apps already have it.
- **On Android the SDK now uses Play Integrity 1.6.0** (`com.google.android.play:integrity`, up from 1.4.0), and the plugin ships keep rules for it (`consumer-rules.pro`), so a host's R8 release build never strips it. No new pub dependencies; `phone_numbers_parser` must still resolve to 9.2.3 or later, as in 4.7.0.

This release brings the phone code engine, WhatsApp as the default channel for phone codes, redesigned phone and email screens, a biometric consent screen, signed document photos, testing aids for Sandbox and Development, clearer capture and upload screens, and a business check that carries on when the register cannot find the company. Things to check:

- **Paste code is gone from the code field** and from the saved-address sheet. One-time-code autofill and pasting into the field still work.
- **The phone step's channel picker is replaced** by a "Send the code by" row with WhatsApp chosen by default when Core serves a WhatsApp sender (see Changed). The main button then reads "Send code on WhatsApp", and its press is the person's WhatsApp opt-in.
- **Signed capture setup** (see the README's Device Intelligence section): register your iOS App ID and Android package name in the Toden console (Settings, Organisation, Mobile apps). On Android there is nothing to link in Play Console; Google Play only vouches for an app it distributed, so install from Google Play (an internal testing track counts) to see captures signed. **Android signed capture has not yet been proven on a Play-installed build**: the bytes are pinned by tests shared with Core, but the end-to-end check from a Play internal testing track is still to be run before this release goes out.

**What needs which Core release, and how it degrades.** Everything below needs the Core release that ships with it. Against an older Core:

- **Phone codes without the engine.** The delivery status, the server's resend cooldown and the resend and status calls need Core's phone code engine (`POST /contact/resend`, `GET /contact/challenges/:id`), which is on unless an organisation has been switched off. Without it a send answer carries no `delivery` (and no `resendToken`), and the phone and email steps make the same requests as 4.7.0 (Resend sends through `/contact/send` again) and show the same messages, in the new layout. One difference shows in either mode, on iPhone only: when the first send of a phone code is refused (for example a number that cannot receive codes), VoiceOver now reads the message out.
- **WhatsApp.** The SDK sends the v4 opt-in notices (`whatsapp_otp_toden_v4`, `whatsapp_otp_v4`). A Core without them answers `consent_notice_unknown`; the step then says "We couldn't send your code by WhatsApp. Please get it by text message instead." and moves the row to SMS when SMS is offered. Core lists `whatsapp` in `phoneVerification.channels` (or `countryChannels`) only when it can route it, serves `phoneVerification.whatsappSender` (`toden`, `organisation` or `simulated`), and serves the organisation's name as `branding.companyName` for the refusal messages.
- **Biometric consent.** The screen shows only when Core's consent check says a session must ask. That check is behind a Core switch that is off by default, so most flows show no new screen. An older Core with no check (404) skips the screen and takes the silent frame as before.
- **Sample documents, the Test result, Test data and company types** appear only when Core serves them (`testResultPicker`, the sample list, `GET /sandbox/test-contacts`, the test IDs, `GET /business/company-types`). An older Core offers none of them, and the steps work as in 4.8.0.
- **A company the register cannot find** continues only when Core answers `registerGap`; without it, not found stops the business check as before.
- **Signed document photos need the matching Core.** When a submission carries document photos from the SDK's camera, the signed proof covers one `file:` line per photo after the face lines. A Core without that change builds the proof from the face lines only, so it cannot match the signature and reads the capture as not verified. Release this SDK only once that Core is live. A proof without documents reads exactly as before.
- **Camera names and file details** are extra upload fields, which an older Core ignores.

### Added: phone and email codes

- **Delivery status for phone codes.** When Core reports how a code's delivery is going, a line under the code cells says so when there is something to know (nothing while a code is on its way or sent), with an icon beside the words: "Your code may still arrive. Enter it when it does." ("...on WhatsApp" for a WhatsApp code) or "We could not send the code. Resend the code to try again." When "Send a new code" is the way on, the line names that button rather than Resend. Screen readers read it once each time it changes, and again for each new code even when the words stay the same; on iPhone it is announced when it appears and each time it changes. While a delivery is still pending or unconfirmed, the SDK asks Core again every 3 seconds, at most 10 times for each code sent (asking for the same code again does not add more; a status request held back by another request in flight is skipped at most 5 times in a row, and the next one counts as a used request), plus up to 10 more each of the first 3 times Core answers a resend with "a code is still being sent" for that code (after that the line says delivery could not be confirmed yet, without asking again), and stops when the step closes or a new code is sent.
- **A code Core cannot confirm yet is never called failed.** When the delivery status reads `unknown` (Core's grace period after a refused text message fallback, or the SDK has stopped asking), the line says the code may still arrive and the code field stays open. Core's `delivery.reason` is read: `sms_fallback_refused` (a WhatsApp code whose text message fallback was refused for good) shows "We could not send your code by WhatsApp or by text message." with the way on that is on screen. A reason the SDK does not know reads as a plain failure.
- **Resend follows Core's cooldown.** The Resend pill reads "Resend code in 0:25" (the time in bold) until Core allows another code, then "Resend code" again, and "You can resend the code now." is announced once ("You can send a new code now." when "Send a new code" is the button on screen). Your own wording for `contact.code.resend` leads the countdown too: "Send again" reads "Send again in 0:25". The lines that say "resend" in words keep the word (`contact.delivery.unknown`, `contact.delivery.failed`, `contact.delivery.resendReady` and `contact.error.resendInstead`): they are not customisable texts. The countdown follows Core's clock (from its `Date` header), so a phone whose clock is wrong still counts the right wait, never longer than 30 seconds from Core's answer. Its accessible name stays fixed, the label followed by "not available yet" ("Resend code, not available yet", or "Send again, not available yet"), so the name holds the visible label, not the ticking time (a deliberate choice: a screen reader does not read every second, so this is not a strict reading of WCAG 2.5.3). A "Send a new code" button that is waiting is named the same way. When the pill disappears while a screen reader is on it, focus moves to the code field, or to the main button when the field is closed. When Core says no more codes can be sent, or resending is paused, the pill is replaced by a short note, which screen readers read out once. A resend goes through Core's `POST /contact/resend` with an id for each tap, reused only when Core never answered, so a tap retried after a dropped connection is not sent twice. That id is dropped after 60 seconds, or once Core has answered for the code since. A resend or status check that gets no answer within 15 seconds counts as never answered; the first send keeps its 4.7.0 timeouts. The other-channel pill waits for the same cooldown, dimmed while it waits. If Core answers that resend is not available, the same tap sends a new code the 4.7.0 way, and focus moves to the code field.
- **One timer on the code screen, and no line when all is well.** With the engine on, the code screen shows only the resend countdown; there is no expiry timer, no "Code sent" line and no "Sending your code…". The status line appears only for something the person must know: Core texted the code instead of WhatsApp ("We've sent your code by text message instead.", with an info icon), a code that may still arrive, a code that was not sent, or an expired code. The expiry still applies: when it passes (by Core's clock), the line reads "This code has expired. Send a new one.", Resend is open at once, and a code typed after that gets Core's own answer; with no resend left, the main button sends a new code. Without the engine (the email step, or Core without it), the expiry line stays under the code cells, as in 4.7.0.
- **A code typed during a resend is checked at once.** A resend in progress leaves the code field open and focused, and Verify stays available; the resend's one automatic retry waits for that check, for up to 15 seconds, and a new code the step asks Core for on its own waits for the check too, and is not sent if the check verified the code, or if the check takes longer than 15 seconds: the button to send one then stays on screen for a tap. A check that answers "used up" after a newer code was already sent leaves that newer code open: the step says the old code is no longer valid and empties the field.
- **A used-up code is unlocked by a resent code.** With the engine on, "Send a new code" after the last wrong attempt resends the code, and the field opens again once Core reports the new code sent. When no code can be resent, it sends a new one; if Core still holds the earlier code for this number, the step says so and asks to try again in a few minutes.
- **Core's SMS fallback of a WhatsApp code is seen.** Core answers a WhatsApp send `accepted` (WhatsApp took it, not delivered) and texts the code by itself when no delivery report comes in time. The step keeps asking about a WhatsApp code until a status read names SMS (its `deliveryChannel` turns to `sms`, or `delivery.sendCount` grows), backing off: 10 reads over a minute, 3 seconds apart at first and up to 12. Then the line reads "We've sent your code by text message instead.", said once, the other-channel pill goes so only Resend remains, and the asking stops. If nothing changes within the minute it stops quietly. An SMS code is not asked about once accepted.
- **Errors are announced once on iPhone.** With the engine on, the error under the code cells is announced through the same path as the status line, and an error and a status that change together are read as one message, the error first.
- **Phone codes sent with no session get the engine too.** A phone step with no session (an embed that starts none, or a KYB applicant continuing on a submitted business) gets the same delivery status, "Get it by SMS", Resend and cooldown as a step with one. Core answers the publishable-key send that creates such a code with a `resendToken`. The SDK keeps it in memory beside that code only, never in storage, a log or the step log, and sends it as `resendToken` on `POST /contact/resend` and in the `X-Toden-Challenge-Token` header on `GET /contact/challenges/:id`, never in a URL. Until the first status read names Core's resend time, Resend waits. When Core refuses the token (404 `feature_unavailable`), the status check stops quietly and the next Resend falls back to `/contact/send`, as in 4.7.0. A sessionless send answer without a token behaves exactly as in 4.7.0.
- **Core's own words for numbers it cannot serve and brief outages.** When Core refuses a number because its country or number type is not supported (including 422 `phone_country_not_supported`), or says phone codes are briefly unavailable, the step shows Core's message, trimmed, when it is 1 to 200 characters long once trimmed (otherwise the SDK's own wording). Your own wording for `contact.error.countryNotSupported`, `contact.error.numberTypeNotSupported` or `contact.error.engineUnavailable`, passed in `texts`, still wins. During an outage the code already typed and the code on its way are kept.
- **Clear words when Core will not send a code yet.** A 429 refusal (`send_rate_limited`, or `session_verification_limit`) no longer reads "Too many codes requested. Please wait a while and try again.", which blamed the person for limits they had not hit. The step reads Core's `reason` and, when Core names a wait, `retryAfterSeconds` in the body or the `Retry-After` header (the body wins; a wait over an hour, or one that is not a whole number of seconds, counts as none; a `Retry-After` too long to read is a 60 second wait, never an error). With a wait on the phone step: "A code was just sent to this number. You can ask for a new one in 30 seconds." ("2 minutes" from a minute up), counting down live while the main button and "Send a new code" wait; when it reaches zero the alert goes. A screen reader hears the words once. Changing the number lifts the wait. A number's own limit with no wait (`destination_limit`): "This number has had several codes recently. Please wait a few minutes and try again." A limit of this verification (`session_number_limit`, `session_dispatch_limit`, `session_reverification_limit`): "You've reached the number of codes for this verification. Please start again or contact Acme Bank." A limit of the organisation, the network or the day's budget (`org_limit`, `ip_limit`, `range_limit`, `budget_exhausted`, `managed_org_limit`): "We can't send a code right now. Please try again in a few minutes." `limits_unavailable` reads "Something went wrong. Please try again." with no countdown. Any other reason, or none (an older Core): "We can't send a code right now. Please wait a moment and try again." On the email step the words never name a number and there is no countdown. A refused resend uses the same words without a time (Resend alone counts down), and its wait follows Core's when Core names one (else 30 seconds); `budget_exhausted` on a resend hides Resend with the paused note.
- **Calm words when Core cannot send a code.** Core's 402 (`insufficient_credits`, or any 402) shows "We can't send a code right now. Please try again later or contact Acme Bank." instead of the generic error, with no "contact" clause when no organisation name is known. A WhatsApp-only step that Core cannot serve (422 `whatsapp_unavailable`) shows "We can't send codes by WhatsApp right now. Please try again later or contact Acme Bank."; with SMS offered, the step says "WhatsApp isn't available for this number. Please get your code by text message instead." and moves the row to SMS. Core's 400 `consent_notice_retired` or `consent_notice_unknown` shows "We couldn't send your code by WhatsApp. Please get it by text message instead." and moves the row to SMS, or on a WhatsApp-only step "We couldn't send your code by WhatsApp right now. Please try again later or contact Acme Bank." The organisation is the one Core serves (`branding.companyName`), else your `appearance.companyName`, else "the organisation that asked you to verify".
- **Test data on the phone and email steps** (Sandbox and Development). At the end of the field's label row, "Test data" opens a sheet of Core's test numbers (for the chosen dial code, asked again when it changes) or test emails, one per delivery outcome. A pick fills the field, closes the sheet and returns focus; it never sends. Shown only when Core lists test contacts (`GET /sandbox/test-contacts`).
- **Verified.** A right code shows a success-coloured circle whose tick draws itself, over "Number confirmed" or "Email confirmed", announced once, with a light haptic. The step moves on by itself after 700 ms. Reduced motion shows the finished check.
- **The phone code texts in every language.** The delivery lines, the resend control, the refusals and the new screens' texts show in the flow's language. "Send code on WhatsApp" stays in English, and the consent evidence keeps `locale: 'en'`: Core holds these notices in English only. New text keys, none of them customisable in the dashboard's text editor and the same as the web and React Native SDKs: `contact.delivery.*` (`resendIn` reads "{label} in {time}"), `contact.a11y.notAvailableYet`, new `contact.error.*` keys (including `waitSecond`, `waitSeconds`, `waitMinute`, `waitMinutes`, `destinationLimit`, `sessionCodeLimit` and `limitedTryLater`), `contact.sendBy.*`, `contact.entry.*` and `contact.codeScreen.*`. `contact.error.rateLimited` has new words.

### Added: capture and uploads

- **Biometric consent before the first face capture.** When Core says a session must ask, one screen ("Consent to use your face data") shows the consent text over "Agree and continue", with a link to the biometric data policy when Core gives one, before the liveness or selfie step. No silent front-camera frame is taken during document capture until the person agrees, or while Core's answer is missing (offline, an error or a timeout); a Core without the check (404) takes it as before. The check is off unless Core switches it on (see above). The text is translated into every language the SDK ships.
- **Signed capture covers document photos.** The document photos the SDK's own camera took (the ID's sides, multi-ID checks, proof of address, the premises photo, supporting and company documents) are hashed as sent and signed beside the face capture, App Attest on iOS and Play Integrity on Android. A photo picked from the gallery, a sample, a recording, a silent frame or a drawn signature is never signed. Best effort and bounded, as before.
- **A passed check says so.** A passed ID or selfie check ends on a green tick that draws itself, holds for 1.6 seconds and reads "Your passport looks good" (the document's own name) with "Your photos are uploaded and checked.", or "Your selfie looks good". A finished screen's success is the same solid tick. "Capture complete" shows once the selfie is taken, as on web.
- **Choose which camera scans the document.** "Select camera" opens a camera sheet, with the switch icon in its rings above the title, listing the cameras by name; the choice is remembered for the session. On iPhone the combined back cameras (triple, dual wide, dual) are in the list and open at 1x, and documents prefer them. On Android the native document camera and photo camera offer Select camera too. The switch control is a single switch icon.
- **Each camera capture names the camera that took it.** Every live camera capture sends a readable camera name (owners' names, ids and serials removed; on iOS, iOS's own names such as "Back Triple Camera"; on Android's native camera, the names React Native uses); gallery picks, signatures and samples send none. The face camera also goes in `integrity.camera`.
- **Each upload sends its file's own details**, read from the original before it is cropped or re-encoded: the document camera's and photo camera's still and a gallery ID photo send their EXIF (camera, lens, settings, the time taken with its offset, and the GPS position and its accuracy when the file holds them), HDR and depth flags, and the original's type, size and extension, never its name. A photo, file or PDF sent as chosen is read as it is sent. The selfie sends its still's EXIF where a camera still exists, and otherwise the frame's size, the moment it was taken and which way the camera faced; the silent front-camera frame does the same. Best effort, bounded to 1.5 seconds; a failed read never holds the upload back.
- **An upload that fails says why.** A sheet names the reason (no internet connection, a slow connection, a file too large, a wrong file type, a problem on our side, or a plain failure) and Try again resends the same file. The selfie and the address entrance photo use it too.
- **Every photo camera fills the window.** Proof of address, supporting and company documents and the address photo use the document camera's own controls (back, close, Switch camera, shutter, Upload and torch), with the camera choice remembered.
- **Instant shutter feedback on document photos.** The frame freezes and says "Got it. You can put the document down." while the photo is saved behind its preview.
- **Uploaded documents look the same everywhere.** Proof of address, supporting and company documents show an uploaded file as a small ticked page beside its name; a photo opens the document viewer, and a PDF keeps the file view. Supporting and company documents offer "Take a photo" and "Upload a file" tiles. Restored uploads (a resumed session) show their real preview.
- **The Ghana Card's capture guide** follows the real card, front and back.
- **A language change during the flow is recorded** on the drop-off journey (for example `en>fr`).

### Added: testing in Sandbox and Development

- **Sample documents.** "Use a sample document" fills a capture step with a sample of exactly the document asked for, and hides when there is none: an ID front brings its own back (three cards and three passports to choose from), and proof of address (by the chosen kind), supporting documents, company documents (filed as the document the sample is) and signatures offer theirs, including while a signature pad is open. It is pinned above "Protected by".
- **Test result.** A tester picks the result the verification should come back with (Approved, In review or Declined; Development also offers Real result) in a bottom sheet on the opening step's Continue, and can change it from the flask control in the header, its dot tinted by the pick. It is sent with the submission (and with the company check on a business flow) and shown in the environment banner. Shown only when Core serves `testResultPicker`.
- **The chip read is simulated** in Sandbox, and in Development with a test result picked; the submission says the chip was simulated.
- **Test data beside the ID number.** For number-only IDs, "Test data" opens a sheet of test IDs by outcome; a pick fills the field, and the sheet marks the ID already in the field. With a test ID in the field, the outcome's icon follows the control in its tint.

### Added: business checks

- **A company the register cannot find no longer stops a business check.** When Core lets a not-found company continue (`registerGap`), the applicant types the company's details in, in every country (the fields Core requires are required even where the workflow had them off), and the workflow decides what follows. "Not in the registry? Enter the details yourself." under the search opens the same full form by choice, with a way back to the search. The search reads "Search by business name or registration number".
- **Company type is a picker** wherever the register's country has known types (`GET /business/company-types`), with "Other type" and a text box; with no list, the text box stays.
- **"My state or region isn't listed"** is a last option in the region picker and opens the typed-in form. The region goes with the submission (`business.subdivisionCode`, or `business.regionNotListed`), and where the country has a federal register a note says "Federally incorporated? Choose {name}."
- **A resumed session keeps the business check**, including a company typed in or not found on the register.

### Changed

- **"Send the code by", with WhatsApp the default.** The phone step's channel picker is replaced. Under the phone number one grouped-card row shows the channel: a tile with the channel's icon, "Send the code by", the channel's name, its line and a "Change" button. It shows only when more than one channel is served for the number. WhatsApp is chosen by default when the channels for the number list it and Core serves `whatsappSender` (`toden`, `organisation` or `simulated`), or when it is the only channel; otherwise SMS. The channels for a number are Core's `countryChannels` list for the dial code's country when it has one, else `channels`, and the default is worked out again when the country changes. Change opens a bottom sheet, "Send the code by" / "Choose how you get your code", listing only the channels Core serves, the chosen one tinted and ticked. The rows are one radio group, and a pick closes the sheet. Change is named "Send the code by WhatsApp, change".
- **The WhatsApp press is the opt-in.** With WhatsApp chosen the main button reads "Send code on WhatsApp" (Core's words, English in every language, not customisable). A press sends `via: 'whatsapp'` with `consent: { whatsappOptIn: { noticeId, locale: 'en', shownAt, fallbackShown: false } }`, `noticeId` being `whatsapp_otp_toden_v4` (Toden's sender, and `simulated`) or `whatsapp_otp_v4` (the organisation's own account) and `shownAt` the time of the press in UTC; Core records "Send code on WhatsApp" as the text shown. With SMS chosen it is the ordinary "Send code", with no consent. Consent is per send and only from a press of a control labelled "Send code on WhatsApp": the main button, or the code screen's "Send code on WhatsApp" pill after a WhatsApp send was answered by SMS. A resend of the code on screen (`POST /contact/resend`) carries none, since Core keeps the first. Any other new code for a WhatsApp step ("Send a new code", or a fresh code Core asks for by itself) returns to the entry screen for a new press instead of sending with a consent nobody gave. The step names the channel Core actually used (`deliveryChannel`), in either mode. `test/whatsapp_optin_vectors.json` pins the rules for all three SDKs. `PhoneVerificationConfig` gains `countryChannels`, `whatsappOptIn` and `whatsappSender`, read from the workflow, all with defaults.
- **The phone and email entry screens, laid out as the chip introduction.** Each opens with the phone or envelope icon in two soft rings beside a title and one line: "Confirm your phone number" with "We'll send a code by WhatsApp or SMS to check it's yours." (naming only the channels offered for the number's country), or "Confirm your email" with "We'll send a code to check this address is yours." ("Confirm your business ..." for a business, which keeps its business line). The field (with its Test data control) and the "Send the code by" row follow, then the main button and the rates line. The header keeps only the step's title.
- **The code screen, laid out the same way.** It opens with the channel's icon (the WhatsApp mark, the message bubble or the envelope) beside "Enter the 6-digit code" ("6-character" for letters and digits) and where to look ("Open WhatsApp to find your code.", "Check your messages for your code.", "Check your inbox and spam folder."); if your workflow customised `contact.phone.codeSent` or `contact.email.codeSent`, your words show there instead. In Sandbox and Development one slim pill follows: the flask, **Test mode**, "Use 000000. No real code was sent." (zeros of the code's length). The cells are fixed boxes from the start edge, 48 wide and 64 tall, narrower only when the width cannot hold them, with the status line (or, without the engine, the expiry) under them. Right under that, one row of small bordered pills: "Resend code" and, beside it, the other channel: "Get it by SMS" after a WhatsApp code (the new default for `contact.code.textInstead`, which resends the same challenge by SMS with `switchTo: 'sms'` and no opt-in; your own wording still wins), or "Send code on WhatsApp" after a WhatsApp send was answered by SMS. "Get it by SMS" shows only while Core still allows another code for the challenge. A wrong or used-up code's error card sits right under the pills. Then a grouped card: where the code went (the number in international format, or the address, with "Sent on WhatsApp" / "Sent by SMS" / "Sent by email" and "Change" back to the number or address, still filled in) and "Keep this code private" ("No one from Toden or {company} will ask for it."). Then "Verify code" and the rates line. The resend control keeps its single countdown, its fixed accessible name and its announcements.
- **The code cells animate, as React Native's do.** Digits are in the large heading size. A typed character pops in (scale 0.85 to 1 with a fade, 160 ms, easing out), and the field's focus ring, drawn outside the cell, glides to the next cell. A pasted or autofilled code fills in left to right, 35 ms apart. A deleted character fades out. A wrong code tints the cells' border and fill in the error colour and shakes them once (300 ms, 8 px), with an error buzz; a right code tints them in the success colour. Only transform and opacity animate, and input is never delayed. Reduced motion turns the movement off and keeps the colours and words.
- **Fields: Optional instead of asterisks.** Every input is labelled plainly when required and carries a small Optional pill when not; no field shows an asterisk. The business details form shows errors once a field is left; its date field shows its calendar, and no other business details field carries a decorative icon. The mixed supporting documents intro now reads "Upload the ones marked Optional if you have them."
- **One sheet header everywhere.** A sheet's handle and close stay pinned while its hero and title scroll, with a compact title and a hairline once scrolled. A sheet's grouped list runs to the sheet's edges. The language sheet opens on the globe with its search pinned.
- **"Selfie already taken"** shows the capture's scene with the oval cut out onto it, as on web; without a scene the still is placed with its face in the oval.
- **The selfie after the gestures is taken as React Native takes it**, within a second or two: a 0.5 second hold that forgives one stray frame, the best frame after 3 seconds, and one photo at once after 8. A head direction counts as it is made (100 ms or 4 frames past the line), and the selfie shutter shows as soon as the selfie is encoded.
- **Face detection on iOS works on a half-size copy of each frame**; the camera, recording and selfie stay at 1080p.
- **The drop-off insights cover the engine.** A resend Core accepts, the new code the step sends when resend is not available, and a "Send a new code" tap while a code is out are recorded on the step log as `code_resent`. A resend that never reaches Core, or gets no answer within 15 seconds, is recorded as `network_error`; the delivery status checks record nothing.
- **The SDK reports itself as 4.9.0** in `X-SDK-Version`.
- **For code that imports the SDK's `src/` files directly** (these classes are not exported from `package:toden_flutter/toden_flutter.dart`): `VerificationApiService.contactSend` takes an optional `Map<String, dynamic>? consent`; `contactResend` takes optional `String? switchTo`, `String? resendToken` and `int? codeLength`; `contactChallengeStatus` takes an optional `String? challengeToken`. A subclass that overrides them (a test fake, for example) must add those parameters. A custom `ContactEngineHooks.resend` now receives `(challengeId, requestId, switchTo, sessionless)`, where `sessionless` is a `SessionlessResend` or null, and `ContactEngineHooks.status` receives `(challengeId, challengeToken)`.

### Fixed

- **Phone numbers no longer gain a leading 0 with newer versions of the number parser.** From 9.1 the parser's national format adds the national prefix, so a fresh install sent `+23408012345678` instead of `+2348012345678`; 4.5.0 to 4.8.0 are affected too. The number sent is now built from the national significant number, whether or not the person types the leading 0, and the field shows the number as before (`801 234 5678`).
- **An App Attest key the install can no longer use** is forgotten and a fresh key attested over the same challenge, so captures on that iPhone are signed again instead of never.
- **Android signing prepares Play Integrity as soon as the config names the project**, shares the one prepare, prepares afresh and retries once on an expired provider (which used to cost the submission its proof), and sends the `requestHash` bytes the other SDKs and Core expect.
- **The selfie is only taken from a frame that passed the face gate**; a photo taken as the face leaves is dropped and the person goes back to the gate.
- **The selfie step's last spoken prompt plays to its end** when the step closes after the selfie; leaving mid-check still stops it at once.
- **A resumed business check keeps what was entered.** The saved progress now holds the company facts, the region answer, the test result and the business contact email, which a resume used to drop.
- **The business details form:** an empty company type is asked again, and an incorporation date cannot be after today. The test result now reaches the company check run on Continue, so a picked "Not found" shows the not-found path.

### Known gap

- **Session id in the status URL (Core follow-up).** The status check still sends the session in its query string (`GET /contact/challenges/:id?sessionId=`); moving it to an `X-Session-Id` header needs Core to accept that header (and allow it in CORS, handoff session first, then the header, then the query) and to redact the query from its logs.
- **Android signed capture is not yet proven on a Play-installed build.** The end-to-end check from a Play internal testing track has not been run for this release.

## 4.8.0

No breaking API changes. Additions to the API, and things to check in your integration:

- **The flow speaks 59 languages.** `VerificationConfig.language` now shows the whole flow in that language, not only your custom texts: a supported code (`fr`, `pt-BR`, `ar`) or `auto` for the device's own. The new `languageSelector` adds a language button to the header. A workflow may set both; your config wins. `copyWith` takes `language` and `languageSelector`.
- **Languages are downloaded, not bundled.** The language in use is fetched from Toden when the flow opens, kept on the device and checked for a newer version; the flow waits for it for at most 3 seconds, then opens in English. Your app's size does not grow with the languages.
- **The ID's country is no longer picked from the visitor's location.** On a flow that offers several countries, the country row opens on the country your app passed, else the country of the phone number it passed, else the workflow's primary country. The IP and the device's region only suggest. If your flow relied on the location to fill it in, pass `country`.
- **Two customisable texts now name the document.** The chip step's `nfc.title` and `nfc.description` take a `{document}` placeholder, filled with the chosen ID ("Scan Passport Chip"). A workflow's own wording for them is shown as written; add `{document}` to it to name the document too. Many texts that were fixed in English are now translated; they are not in the customisable list.
- `UserData.toJson()` now includes `businessName`, and `DocumentCaptureCheckResult` gains `sharp`. The submission carries the language the flow was shown in (`metadata.device.flowLanguage`).

**Deploy note for Toden:** this needs the Toden server release that ships with it. Against an older server it degrades safely: languages other than English are not downloaded (the flow shows English), the voice speaks English, a blurry document is not asked for again, the business name is ignored, each document's capture method is not recorded, Toden's selfie check does not ask again for a black and white selfie (the SDK's own camera check still runs), and a password-locked PDF is not refused at upload. Toden can switch the camera colour check off, for everyone or for one organisation, without a release.

### Added

- **The flow in 59 languages.** Every screen, sheet and message, and the names of countries and IDs, are shown in the chosen language; Arabic and the other right-to-left languages are laid out from the right.
- **A language button in the header**, a globe beside the language's code (`EN`, `PT-BR`), on every screen but the full-screen cameras, opening a searchable list of every language.
- **The liveness voice speaks the flow's language**, with a voice matched to the language's region; where there is none, the device's own voice in that language, else English as before. Where the document names a holder's nationality other than its own country (a residence card held by a foreign national), the voice is matched to the holder's.
- **A blurry document photo is taken again before submitting.** When the capture check reads a photo as too blurry to read, the person is asked to retake it, after a cut-off document and with no way past it. The verification would otherwise fail on it after it was charged.
- **Suggested countries for the ID.** The country sheet lists the likely countries first, each tagged Suggested: the country your app passed, the phone number's, the workflow's primary country, the visitor's location and the device's region, at most three.
- **A camera with no colour is refused.** An infrared or night-vision camera shows a black and white picture, which the liveness and face match cannot use. The liveness does not start, and a document is not captured, until the camera shows colour; the person is told, in the flow's language, to turn on a light or switch to another camera, and it continues on its own once colour appears.
- **Camera or file, for each document.** The SDK now tells Toden whether each document was scanned with the camera or uploaded from a file (the ID's sides, proof of address, supporting and company documents, and the address photo), shown on the result.

### Changed

- **A closer, sharper selfie.** The liveness camera is drawn a little larger behind the window, so a face that fills the window is at a distance the front camera focuses at, and a face may now fill the window without being told to move back. People no longer have to hold the phone far away.
- **The selfie review shows the face where it was taken.** The photo is drawn exactly where and as large as the camera drew it, instead of moving the face to the window's centre. A selfie to take again is explained in one line with an alert mark over the buttons, as on React Native, and Continue carries no tick.
- **The ID's country opens on the person's own country, or empty.** See the integration note above. On the country step of a flow that keeps it separate, no row is marked before a pick, the suggested countries sit at the top, and the country your app passed is no longer marked as chosen.
- **The picture before the document camera** spans the column, its corner marks in line with the card and button under it.
- **The header's controls** (language, theme, close) share one soft capsule, and the camera screens' back button is an arrow, as on React Native.
- **The check and chip screens name the document.** "Checking your passport" while a photo is checked, "Scan Passport Chip" and "Hold your passport flat…" on the chip step, and "These details come from your passport's secure chip" after it, instead of the word "document", in every language.
- **Document photos are shown as cards, with a viewer to zoom and turn them.** Every captured or uploaded document (the ID's sides, proof of address, supporting and company documents, the entrance photo) is drawn at the document's own shape with an ID card's corners, its side named above it, as on the result in the console. Tapping it opens a viewer to zoom (pinch, double-tap or the buttons) and to turn the picture a quarter at a time; turning it changes only the view, never the photo sent. A two-sided ID is reviewed as one large card with a Front / Back tab; switching sides, by the tab or a sideways flick on the card, turns the card over as the scan does. Retake names the side shown, and a side the check wants again is marked on its tab.

### Fixed

- **No "allow all the time" location ask on a flow whose address step is off.** A workflow that had switched the address step off but kept its background-location setting still asked for it at the end of the flow.
- **A business check's proof of address is checked for the business's name.** `userData.businessName` is now sent with the submission; it was left out before, so the document was compared with the person's name.
- **The names of Nigeria's NIN and BVN** read in full in another language.
- **Document and liveness recordings reach Toden instead of being dropped.** A clip is sent as it is when under 5 MB, else shrunk through smaller settings in turn, and only dropped when nothing under Toden's 25 MB upload limit can be made of it; an encode that hangs is given up after 45 seconds. On Android a side's clip could be emptied, or carry the other side's footage, when the camera moved from one side to the next. A verification whose scanned ID side has no recording now goes to review, so each dropped clip cost a manual review.
- **A password-locked PDF is refused with a clear message** instead of leaving the verification waiting. Proof of address, supporting and company documents say, in the flow's language, to upload a copy without the password, or a photo or screenshot of the page.
- **No jump between "Checking your selfie" and "Submitting verification".** The header stays empty while the selfie is handed over, as it is on the submitted step, so the two loading screens line up.
- **"Driver's Licence" in UK English**, in the ID list, the titles and the ID number messages, as the rest of the flow is written. The name Toden sends is recognised in either spelling, and the sample card in the capture guide now shows the same name.



## 4.7.0

No breaking API changes. Additions to the API (for a subclass or a direct caller of `VerificationApiService`), and things to check in your integration:

- `SessionStartResponse` gains `configSnapshot`, `workflowVersion` and `applicantWorkflow`, and `VerificationApiService` gains `startBusinessSession`, a separate method so a subclass overriding `startSession` keeps compiling.
- `WorkflowBusinessConfig` and its key people, documents and applicant blocks gain `toJson()`, the inverse of `fromJson`.
- `WorkflowResolution.flowVersion` now reads the version the server sends (it was always 0).
- The address intro's `address.intro.badge` and `address.intro.step1.stage`, `step2.stage` and `step3.stage` texts are no longer customisable and leave the default texts: the redesigned intro does not show them. A workflow's copy for them was already unused.
- Corners and the soft cards' colour follow the workflow differently (see Changed): check a branded flow's look before releasing.

**Deploy note for Toden:** this needs the Toden server release that ships with it. Against an older server it degrades safely: no selfie is asked for again, the wrong-country sheet falls back to 4.6.0's notice, a resumed session walks the latest workflow version as before, and a business mount with no workflow is refused as before. The chip step uses the access key from the capture check only with a server that sends it; otherwise it scans the photo page as before.

### Added

- **A document from another country is asked about in a sheet.** When the capture check names the country a document is from (a Ghanaian passport while Nigeria is selected), a sheet opens over the review with that country's flag, the two countries side by side ("You chose", "Your passport") and, when the flow offers that country with the same ID, a Switch to {country} button that moves on with the photos already taken: nothing is scanned, uploaded or read again. Otherwise it offers Scan another document (Upload another document for photos picked from the device) and, where the flow offers more than one country, Choose another country; picking the document's own country there brings the person back to the review with their photos. Put away, the sheet leaves a one-line reminder with See options. The check now waits up to 20 seconds for the server's full read, and the back's check names the front's upload so both sides are read together.
- **The selfie is asked for again when the face cannot be compared.** After the selfie uploads, the SDK asks the server whether the face comparison can read it. No face it can read: the liveness step is taken again. Blurry, too dark or too far away: the person is asked to take it again, with Continue anyway. After two retakes Continue anyway is always offered, and an error or an 8 second wait asks nothing. Flows that skip the selfie review wait for the answer, showing "Checking your selfie" meanwhile, and show the review only when it asks for a retake.
- **The email and phone steps open filled in.** The email step opens with `userData.email` and the phone step with the phone number your app passed (international format), ready to send when it is valid. The person can still change either before verifying it.
- **Multi-ID per country.** A workflow that verifies several IDs can run a single ID in a country it switches multi-ID off for (`countries[].multiId: false`), while its other countries keep multi-ID.
- **KYB without a workflow.** A mount set up as a business with no workflow (subject type `business` with its business block) now starts its session as a business one, so the business submission runs from that config. Before, the session was filed as a person's and the submission was refused (`workflow_subject_mismatch`). Toden turns KYB without a workflow on per organisation; until then the start is refused with `business_verifications_disabled`. A person's mount and a workflow mount send exactly what they sent before.
- **A resumed session runs the workflow version it started on.** The server judges a submission by the workflow version its session was started with. When the workflow was republished while someone was part way through, a resumed attempt walked the new version and could be refused at the end (for example `bank_account_required` for a bank step the new version no longer has). The SDK now switches to the session's own version before it restores the person's progress. A fresh session, or one on the current version, is unchanged.
- **The Toden mark in the selfie window.** The face window of the liveness camera carries the Toden mark as faint glass, as Toden's own sign-in page draws it, so the person still sees their face through it. Not on a white-label flow, whose attribution is the organisation's own.
- **Flags are ringed in their own colour.** The country lists, the chosen country, the step title and the wrong-country sheet draw each flag at a larger size inside a ring of the flag's own colour, as the bank list draws bank logos.
- **The step log records the applicant's choices.** Choosing the ID's country and ID type, and changing either, are recorded on the journey with what was picked before, so the console's timeline can show them.
- **The chip step skips the second scan.** The capture check now reads the chip access details from the photo page, so the chip step uses them instead of scanning the page again.

### Changed

- **A new look, one family of screens.** The screens and sheets are drawn in the chip step's language: an icon in two soft rings over a left-aligned title, one soft card holding the rows with a round tinted icon leading each and a fine line between them, and a tinted note for the one thing to know. Labels are in sentence case; there are no capitalised eyebrows.
- **No corner is rounder than the workflow's own.** `appearance.borderRadius` now caps every card and panel: the larger corner sizes stop at its value, so a workflow with 4px corners gets 4px cards. Circles, pills and the bottom sheets' outer corners keep their shape. With no corner setting, cards drop from 16 to 20px to the 12px base.
- **Soft cards take a shade of the brand colour.** On a light theme the soft cards are the surface colour with 5% of the primary colour mixed in, so they show on a white page and match the brand; on a dark theme they are the surface colour as before.
- **The document camera, redesigned.** One calm frame over a dimmed surround (darker once the document is held), four white corner marks that breathe while it looks, a white line that runs round the frame as the person holds still, a light tap when the document is held and a firmer one as each side is taken, with a tick in the frame that a screen reader announces. One pill names the document and, on a two-sided ID, the side. The shutter is solid white when ready and hollow glass while held.
- **The screen before the document camera** shows the document unboxed, a white line tracing round it as it is read, the tips as one card and the button at the foot, and names the document in lower case mid-sentence ("Have your passport with you").
- **The liveness camera looks like the document camera.** A black surround round the face window, the same dark glass for its instruction and step count, a white line round the window that breathes until a face is found, the document's tick for each step and for the selfie, and the document camera's back and close buttons. In a dark room the surround still turns light, because it lights the face.
- **The chip step.** The read is one ring that fills as it goes, the iPhone's own chip sheet says how far along the read is and closes on "Chip read", the illustration is simpler and moves (the document and phone come together and the field switches on), and the success screen shows the details as one card.
- **The ID list** draws each ID as its own soft card with its icon in the brand colour, and a tap is felt.
- **Proof of address.** Each kind of document shows how recent it must be on its own line, the photo and file choices are two tiles side by side, and an uploaded document is a card with Replace and Remove at its foot.
- **The address screens.** The address intro numbers its three steps, the saved address sheets and the success screen's address check use the soft card, and the address check marks its first step done.
- **Every bottom sheet** has a larger left-aligned title and its body in the soft card. The option list and country picker keep their own style; the option list's sheet is drawn as the country picker's.
- **Supporting documents** show each document as a soft card whose icon carries its number, then a green check once provided, and the upload slot has no dashed outline.
- **The status bar is light over the full-screen cameras**, now both are black round their window.
- **An ID list with one ID is not shown.** Where the flow offers one ID (a single-ID flow, or a multi-ID check narrowed to one, such as BVN as the second ID), it is picked and the flow goes straight to its number or capture. Back from there steps past the list: to the ID before it on a multi-ID run, else to the step before the list. The list still shows when the country is picked on the same screen.
- **Where the voice's gender is left open, 95 people in 100 hear a female voice.** A workflow with the voice set to any gender (the default) now settles on a female voice for about 95 people in 100, chosen from the person's own seed, so one person keeps one voice. A workflow that names a gender gets that gender.
- **"Checking your selfie" keeps the flow's own theme.** The bright screen that lights the face lets go once the selfie is taken, so a dark flow stays dark while the selfie is checked. A retake lights it again.
- **The document step no longer shows a "Required: {document}" band.** The header already names the document and, on a two-sided ID, the side.

### Fixed

- **The screen after a submission that asks for location all the time is no longer blank on Android.** It could not be laid out inside the sheet's scroll view, so nothing showed.
- **The picture before the document camera** no longer shows a thin rim round the sample document.
- **A multi-ID run survives a reload and Back.** A resumed run keeps the IDs it had committed (it used to submit with an empty ID type), Back works past a check that had one ID to offer, and the selfie no longer repeats the ID strip.
- **A later ID keeps what was typed when the person steps back out of it.** Going back to an earlier ID, or to the consent screen, and forward again finds the later ID with its number and photos still there.
- **The bank account step.** Its fields are checked as they are typed, as the ID number is, and a resumed run keeps the account it entered.
- **The ID strip is not drawn over a full-screen camera.** It showed under the status bar over the document camera.
- **Uploads name the attempt session**, and a retaken side clears chip details only from the side it replaced.
- **The multi-ID strip takes the base corner radius**, as the other components do.

## 4.6.0

No breaking API changes. Three things to check in your integration:

- `VerificationError.code` gains `already_verified` and `verification_pending`, and the exported `VerificationStep` enum gains `bankAccount`: check exhaustive `switch` statements on them.
- `onClose` is now called exactly once per close. It used to be called two or three times for one close, so drop any workaround that ignored the repeats.
- Closing mid-flow now asks "Leave verification?" first, so `onClose` is called when the person picks Leave rather than on the X.

**Deploy note for Toden:** the new screen needs the server release that lets a workflow refuse a repeat verification. Until then the server never sends these refusals and nothing changes. The bank account step appears only when the server serves the workflow's bank account step, which it does only while bank account verification is on for the organisation. A refused photo names its ID on a multi-ID flow only with a server that sends it; against an older server Go back reopens the last ID, as before.

### Added

- **A screen for someone already verified.** A workflow can refuse a second verification for a person already verified on it (on by default in Live). When `/session/start` or the submission answers `409 already_verified`, the flow ends at once on a screen that says "You're already verified" and one Close button, instead of walking the person through every capture step and refusing them at the end with "Submission Failed". When the earlier verification is still being checked (`409 verification_pending`), the screen says "We're still checking your details" instead. `onError` fires once with the new code `already_verified` or `verification_pending`, and the new optional `VerificationError.verificationId` (also in `details['verificationId']`) names the earlier verification so your app can update its own records. A session cancelled or declined first keeps its own screen. The words are the text keys `general.alreadyVerified.title`, `general.alreadyVerified.description`, `general.verificationPending.title` and `general.verificationPending.description`. The screen is drawn like the success screen: a badge, the heading, a short description in the SDK's own words, and one Close button at the bottom. While the earlier verification is still being checked, the badge shows an ID card with a slowly turning arc (still when reduced motion is on), and a short track shows where it is: details received, being checked, then the result. The server's own sentence is not repeated on the screen; it reaches your app as the `onError` message.

- **A document from another country is caught at the scan step.** After a document photo uploads, the capture check now also reads the document's machine-readable zone for the country that issued it. When that zone (read with every check digit valid) names another country than the one picked, the review says "This document isn't from {country}. Use a document issued in {country}, or change the country you picked." with the picked country's name, instead of the verification being declined later as `document_country_mismatch`. This problem is shown first, and there is no "Continue anyway" past it. The main button is "Change country", which goes back to where the country is picked (the country step, or the ID type step when that step carries the country); the retake button sits under it. A workflow that locks the country (one country, a business applicant who named theirs on the key people step, or a later ID in a multi-ID check) offers the retake alone. An unclear answer, or a server without the check, changes nothing.

- **A bank account step.** When the workflow has the bank account step, the flow asks for the account the person, or the business, is paid into, and the server checks with the bank that the account is held in the verified name (on a business flow, the registered name). It covers Nigeria, Kenya and South Africa. On a person's flow it comes after the identity and address steps and before the questionnaire; on a business flow it comes in the business section, after the company documents; on a multi-ID flow it comes once, after the last ID and the selfie, and the account goes with the one submission. The step opens on "Country of the bank account" with the country's flag and a Change button, offering the workflow's countries (all three by default) and starting on the ID's or registry's country when it is one of them; with one country offered it is shown, not picked. The bank is picked from a searchable sheet showing each bank's logo in a ring of its own colour, or a bank icon where there is none. The fields under it come from the server for that country and holder: the account number everywhere, and in South Africa also the account type and the holder's ID number (a person) or company registration number (a business). That number is not asked when the person's South African national ID, or a South African registry, already gives it. Each field is checked before the person can continue ("Enter the account number."), and changing the country clears the bank and every field. An optional step offers Skip for now. A refusal about the account at submission brings the person back to this step. In Sandbox the real bank lists are shown, and the account number's last four digits choose the answer: 0000 matches, 1111 is a close match, 2222 is someone else's, 3333 does not exist and 9999 cannot be checked. The consent screen lists the step as "Confirm your bank account" ("Confirm the business's bank account" on a business flow), and the step is `VerificationStep.bankAccount`. The step looks as it does in the web SDK, and its words are the SDK's own and cannot be reworded in the workflow editor.

- **"Leave verification?" before closing mid-flow.** The header X, the selfie camera's X, the photo camera's X, the drag down on the sheet, and the system back or a tap on the backdrop on the flow's first step now ask first, in a bottom sheet. Keep going is the main answer, and the question's own X, its backdrop, a drag and the system back mean Keep going too. Over the photo camera the question opens on the camera, so Keep going returns to it still running. Leave closes the flow as the X used to, and `onClose` is called once. The drag down on the sheet now follows the finger and closes when released far or fast enough, asking first mid-flow (it used to close the sheet outright). The line under the question says the person's progress is saved and they can come back to finish, or, when no session started, that it will not be saved. It does not ask on the consent screen, once submitted, on a screen that ends the flow, or with `disableClose`. While the question is up over the selfie check, the check waits: its timer stops, no frame is judged, and a lost face or a movement under the question cannot fail it, so stopping to read the question can no longer end in "Time's up" or count against `maxLivenessAttempts`. Keep going restarts the current challenge with its full time (a face that left or changed meanwhile starts the check again from positioning, never a failure), and Leave records no failed attempt. The header X is now labelled for screen readers. The words are the web SDK's, word for word, and cannot be reworded in the workflow editor.

### Changed

- **`phone_numbers_parser` 9.2.3 or later.** The SDK formats phone numbers with that version's API, so an app that pins an older 9.x needs to allow 9.2.3.
- **Text fields and selects look like the web's.** A text field now sits on the page's own colour instead of a grey fill that made it look disabled, stands 48px like a select, and starts its text where the select beside it does. A closed select keeps that 48px height, so picking a value with a logo no longer makes it taller. Its arrow is the web's up-and-down arrows, and the rows in its sheet are as tight as the web's (at least 44px, 8px above and below). The country cards on the business details and bank account steps line up with the fields under them.

### Fixed

- **A searchable select stays above the keyboard.** Filtering a long list (the banks) down to a few results shrank the sheet and sank it behind the keyboard, so the results were out of sight until the keyboard closed. The sheet now keeps its full height and rides above the keyboard.
- **A submission tries the session once more.** The session starts when the flow opens, and the flow carries on if that fails, so a submission could go out without one: a business application that verifies its applicant was then refused at the last step with words about a session the person never saw. The submission now tries to start the session once more, and where the flow cannot go on without one it says so before anything is sent.
- **Each ID on a multi-ID flow submits only its own documents.** Back into an earlier ID could leave the next ID's back photo and recording (and chip read) in place, so an ID with no back side was submitted with them. Each ID now carries exactly its own documents, and the entrance photo is kept when Back goes into an ID from after the address step.
- **Picking a different ID drops the last one's evidence.** The earlier ID's photos, recordings, chip read and typed number stayed in the capture, so a number-only ID picked in place of a photographed one was submitted with that photo, and a document ID picked after a number-only one carried its number. Picking a different ID now clears them and keeps the selfie, Proof of Address and entrance photo; picking the same ID again keeps what it captured.
- **On a multi-ID flow, a refused photo names its ID and Go back reopens it.** Go back after a refused document photo landed on a capture with no ID picked. It now reopens that ID on its camera with the refused side cleared, since its review would send the refused photo again. The IDs before it stay as they were and the ones after it are kept, so Continue returns to the step after the IDs with every ID in order. A refusal that names no ID reopens the last ID. The submitted screen no longer throws an error as it closes after such a refusal.
- **Back into an ID on a multi-ID flow reopens its review.** Back into the last ID (from the step after the IDs, or from the next ID's picker) opened the camera for a document already captured. It now opens on the review with that ID's photos, and Continue there moves on without uploading again. The photos are held in memory only, never saved with the session's progress.
- **Back on a multi-ID flow never lands on an empty capture.** With no selfie, Back from the steps after the IDs (bank account, Proof of Address, supporting documents, address, questionnaire) opened a capture screen with no ID picked. Back now steps into the last ID with what it captured.
- **A supporting document asked for because of the last ID is no longer skipped.** On a multi-ID flow the step after the last ID was worked out without that ID, so a supporting document required only by its type was skipped.
- **`onClose` is called once per close.** `Verification.show` called it two or three times for one close: the X or a screen's own Close called it, the sheet closing called it again, and the end of the presentation a third time. It is now called exactly once whichever way the flow closes (the X, Leave, a drag down, the system back, a screen's own Close, or your app taking the flow down), and the `Future` `Verification.show` returns still completes.
- **Android's back no longer closes the flow from the full-screen cameras.** While the selfie camera or the document camera had the whole screen, the system back closed the whole flow at once, with no "Leave verification?" and no step back. It now does what the camera's own Back and X do: it goes back a step where there is one, and otherwise asks "Leave verification?" first (the selfie check waits while the question is up), so Keep going returns to the camera and Leave calls `onClose` once.

## 4.5.0

No breaking changes: with a legacy publishable key and no provider, every request is exactly what 4.4.0 sent. The native plugin changes, so rebuild the app.

**Deploy note for Toden:** user tokens need the matching Toden server release. Until it is deployed, a provider's token is sent and ignored.

### Added

- **User tokens for scoped publishable keys.** A scoped publishable key needs a short-lived user token from your server for address presence. Give the SDK a provider with `TodenUserTokens.setProvider`, or `getUserToken` on `VerificationConfig`, `AddressPresence.report`, `BackgroundPresence.enable` or `fetchPresenceWatchStatus`. The provider gets no user id: your server mints the token for the user in its own session. The SDK checks each token is for this user, for presence, for this key's environment and not expired before it sends it in `X-Toden-User-Token`; a provider that answers `null` means no header, and one that fails keeps an unexpired token it gave before or sends no header.
- **One new token and one retry.** A 403 `user_token_invalid`, with a provider, gets one new token and one retry. `user_token_required`, `scope_not_declared` and every other answer are never retried, and none of these is treated as an invalid API key.
- **`TodenUserTokens.setUserToken` for silent pushes.** Hand the SDK a token from a silent push and the native background queue is sent at once. A token for another user throws `UserTokenException` with `userTokenMismatch`.
- **Background tokens in device-only storage.** Native code never calls your provider. The checked token is kept in the Keychain on iOS (after first unlock, this device only) and in `noBackupFilesDir` on Android, never in `UserDefaults` or the backed-up preferences, and is checked again against the armed user. `standDownPresence` forgets it.

- **Face checks with a scoped publishable key.** A flow whose scope is `biometric-authentication` or `biometric-enrollment` asks your provider for a `biometric` token before each start and sends it on `/session/start`; it is kept in memory for that flow only. A workflow mount refused with `user_token_required` gets one token and one more start, and a face check refused with `user_token_invalid` gets one new token, a resumed session and one more submission. `too_many_attempts` goes to your app. `VerificationApiService.startSessionWithUserToken` carries the token, so a subclass that overrides `startSession` keeps compiling.
- **Presence device.** With a provider, the phone registers a key it never exports (Secure Enclave on iOS, Android Keystore with StrongBox where the phone has it) right after an address verification. Native background code then signs for its own 1-hour presence token, and every queued day is sealed with the key, so a late report still counts for its own day. On a watch kept open past its deadline for late reports, the days after the deadline stay queued after a send. `standDownPresence` deletes the key.
- **API key expiry webhooks (your server only).** The `api_key.expiring` and `api_key.expired` webhook events go to your webhook endpoint, not to the SDK. Nothing in this SDK changes for them.

### Changed

- **The verification's presence token is kept in device-only storage.** It moves out of the SDK's documents file, `UserDefaults` (iOS) and the backed-up preferences (Android) on first run, into the Keychain (this device only) and `noBackupFilesDir`.
- **`TodenUserTokens.setUserToken` works after a cold start.** With no user or key passed, it reads the user and key the background tier is armed for, as React Native does. It never uses that key for another user.
- **An error answer in Toden's v1 shape (`{ error: { code, message } }`) is read by its code.** It used to fail as a type error.
- **The background queue is sent oldest first, in chunks of 31 days, on iOS and Android.** A chunk the server takes leaves the queue; a chunk it answers with 400 is dropped, since it can never succeed; any other answer keeps the queue for next time. Days are never dropped for their age. With user tokens in use and no fresh token, or a locked Keychain, the background keeps its queue and sends nothing.
- **More values on `PresenceReportReason`.** It gains `userTokenRequired`, `userTokenInvalid`, `userTokenMismatch` and `scopeNotDeclared`, and a user-token refusal ends the wait for the watch at once instead of reporting `noWatch`. Check exhaustive `switch` statements.

## 4.4.0

No breaking changes, and no new plugins: a normal upgrade, with no extra rebuild step.

**Deploy note for Toden:** the voice chosen for each person comes from what the matching Toden server says about each voice. Until it is deployed, a workflow with a voice speaks with it, and one without speaks with the device's voice, as before.

### Added

- **`country` chooses among a multi-country workflow's countries, and `lockCountry` removes the picker.** On a workflow that offers several countries, the `country` you pass is now the one the country picker opens on, listed first, ahead of the workflow's own country and the device's location. Add `lockCountry: true` and the person is not asked at all. A country the workflow does not offer is ignored, and on a single-country workflow nothing changes.

- **A Toden voice by default, from the person's own country.** The liveness prompts are now spoken by a Toden voice unless the workflow names the device's own (`voiceGuidance.voice: 'device'`): a voice from the country of the document being verified (a Nigerian hears a Nigerian voice, a Kenyan a Kenyan one), else a neighbouring country's (a Tanzanian hears a Kenyan voice; Toden's own short list), else the workflow's `voice`, else an American voice. `localVoice` chooses how: `'any'` (the default), `'female'`, `'male'`, or `'off'` to skip the person's country and its neighbours; `localVoiceNeighbours: false` skips neighbours only. One voice is chosen per person (by `userId` when you pass one) and kept for the session.

### Changed

- **The device's voice is no longer the default.** A workflow or app that names no voice used to speak with the device's voice; it now speaks with a Toden voice as above. Set `voiceGuidance: { voice: 'device' }` to keep the device's voice. A prompt with no Toden clip (a workflow's own wording, a language other than English) is still said by the device's voice.
- **A document cut off by its photo must be taken again.** When the capture check says the document runs off the photo, the review offers only the retake. "Continue anyway" is still offered for a face or a barcode that could not be read. The verification fails a cut-off document, so continuing only spent the attempt.
- **Sharper document photos, compressed once.** A camera photo of a document used to be compressed three times or more before upload. It is now written once, by the crop, at JPEG 95 and up to 2600 pixels on its longer side. On Android the photo is taken at 1440 by 2560 (it was 1080 by 1920). A card's barcode keeps its bars, so it can be read from the photo. On iPhone the photo is still 1080p.
- **The photo waits for its recording.** No photo of a document side is taken until that side's recording has run 2.2 seconds: auto-capture stays unarmed until then, and the shutter waits out the remainder. A shorter recording could not be checked against its photo.
- **Bigger country rows.** A country in the picker is a 40 point flag in a 72 point row (it was 32 in 64) with its name at 16 points (it was 14), easier to pick with a thumb.
- **The sample of a Nigerian voter's card and driver's licence matches the card.** The voter's card back shows its two barcodes at the top and its front shows none; the Nigerian licence back shows its short barcode at the top right with the large block under it. Other countries' licences keep the general sample.

### Fixed

- **A resumed session cannot bring back a country the flow no longer offers.** A session saved on one country and reopened with another locked used to open on the saved one. It now starts again on the country the flow offers.

## 4.3.0

**Deploy note for Toden:** Toden voices need the matching Toden server release, which serves the voice list and clips at `/api/kyc/assets/voices/`. Until then, and while the voices switch is off, every prompt uses the device voice as before. Head directions ask the server for each attempt's directions at `POST /api/v1/liveness/directions`; a server without it answers nothing useful and the SDK picks the directions itself, as the web SDK does.

### Added

- **Toden voices for the liveness prompts.** When a workflow picks a Toden voice (`voiceGuidance.voice`, for example `lyra`), the liveness step says its prompts in that pre-recorded voice. The SDK fetches the voice list from the Toden server when the step opens (3 seconds at most), loads that voice's clips in the background, and plays a clip whenever the text to say is exactly that clip's text. Everything else, and every failure (no voice list, a clip that did not load or will not play, a prompt the workflow reworded), is said by the device voice, so nothing waits and the flow never stops for it. On iOS the clips play beside the camera and the liveness recording's microphone without stopping or lowering either; on Android they take no audio focus. `VoiceGuidanceConfig` gains `voice`. Prompts no longer cut each other off mid-word: a prompt that comes while another is being said waits for it to finish, then a short pause, and only the newest waiting prompt is said.
- **Head directions.** A workflow's `livenessGestureSet: 'directions'` asks for head directions in place of nod, turn, blink and smile: as many as `livenessDirectionCount` (2 to 4; 3 when unset) of turn your head to the left, turn your head to the right, look up and look down, always with at least one head turn, the rest at random, in a shuffled order. Left and right are the person's own, which on the mirrored picture are the screen's. A direction counts once the head has held it for a few frames (a turn at the classic turn's 25 degrees, up or down at 15 degrees from where the person's head rested before the first gesture). Going the wrong way is never a failure or a red warning: after about a second of it the face icon shows the way again. `classic`, or no setting, keeps the old gestures. `VerificationConfig` gains `livenessGestureSet` and `livenessDirectionCount`, and both ride a workflow and a mapped applicant workflow. The screen before the camera shows the four directions.
- **The server picks the head directions.** With head directions, each liveness attempt (and each retry) asks the Toden server for its directions once. The SDK's own pick stands in until the answer comes and is replaced only if the first instruction has not been given; the first instruction waits up to 2.5 seconds for it. An answer for an earlier attempt is ignored. The liveness claim names the plan (`integrity.liveness.directionPlanId`) when its directions were the ones asked; with no answer the SDK picks its own and names none.
- **The line round the window is four sides for head directions.** On the full-screen camera, each side of the window is one part of the line: the side to turn to is amber (`#ffb020`) and thicker (10 against 6), a done side is green, the rest a quiet white at 70%, with one soft shadow under the whole line and no marks on it. When the run's directions are done the sides close into one green ring with a single pulse (none when the device asks for less motion). The tick in the window shows after every direction. The "Step 1 of 3" count is not shown with head directions, since the line says how far along the check is, but screen readers still hear it.
- **A moment of "Hold still" before the first gesture.** Once the face is in place, the camera says "Hold still" for a second and a half before asking for anything, and moving out of place starts it again. The line round the window fills over it.
- **The selfie review looks as the camera did.** Full screen, the review shows the camera frame the selfie was cut from (held in memory, never uploaded), under the camera's own light blur, moved so the face is in the middle of the window and made smaller only if the face would spill over it (at most 0.8 of the window); an edge the picture no longer reaches fades out. The uploaded selfie is unchanged. A selfie taken any other way, or one from before the app restarted, is shown as before.
- **Two new dependencies: `just_audio` and `audio_session`.** They are native plugins, so the host app needs a full rebuild (`flutter clean`, then `pod install` on iOS), not a hot restart.

### Changed

- **A passed gesture is said "Good." in place of "Great!".** Said after every gesture, "Great!" sounded over-excited; "Good." is calm and shorter. The same word on web, React Native and Flutter, and in every Toden voice. A workflow that sets its own `presence.challenge.passed` text keeps it.
- **A face icon acts out each liveness gesture.** The animated picture that acted out each gesture above the camera window (and under the circle) is gone, and the SDK no longer downloads a picture per gesture. In its place a face icon, in the manner of a phone's face unlock, pops up in the window, acts out the gesture being asked for once (turn, nod, blink or smile), and goes, quicker than it came, so the person has the window to themselves. It comes back only if they stop responding (nothing done with their face for 5 seconds), and stays away while they are asked to move into place, for the flash and the hold-still check, and once the gesture lands. The instruction above the window still says each gesture in words. It is a picture only: hidden from screen readers, and a single pose when the device asks for less motion. It never touches the camera picture, so the recording, the selfie and the flash check are unchanged. A workflow can turn it off with the new `livenessGestureGuide` setting; `VerificationConfig.livenessGestureGuide` does the same.
- **The screen before the liveness camera shows what is coming.** In place of its face icon and the tinted box round it, the "Let's confirm you're really here" screen now shows a small copy of the camera's window, standing on the page by itself, with a cartoon person in it. They come in once and settle, then turn, nod, blink and smile in a loop, while the line round the window fills green one part per gesture. Each gesture ends as it does in the camera, with a light green cover over the window and a tick that pops up at once; when the four parts have joined, it starts again. A passive check shows them holding still while the line closes. It is a picture only: hidden from screen readers, and still when the device asks for less motion. The sentence under the title is gone, since the picture now says it; a workflow that has written its own sentence there (`primer.selfie.body`, `primer.selfie.bodyPassive`) still has it shown. The person is painted in shades of the workflow's own colour, skin, hair and clothes alike, so they have no skin colour and stand for anyone. The character is "Toon Head" by Johan Melin, used under CC BY 4.0, with short hair of our own (see Credits in the README).
- **The face check's list starts with what to take off.** "Put your face in the circle" is gone from the list before the liveness camera: the picture above it shows the window, and the camera says so when the face is not in it. A workflow's own words for that line (`primer.selfie.checklist1`) are no longer shown.
- **The screen before the document scan shows a scan.** In place of its icon, the document screen's tinted box now shows the document the person chose within the camera's frame marks, drawn with the same sample the camera's guide shows: a line of light reads it, a light green cover and a tick say it worked, and a document with two sides turns over to its back, which is read the same way. A passport page, or any one-sided document, is read again after a rest. It is a picture only: hidden from screen readers, and still when the device asks for less motion.
- **The document step names the document, and says "Passport".** The screen before the document camera no longer repeats a title and a sentence under its picture ("You're about to scan your ID" and "We'll photograph your document..."): the step's heading above already names the document and says what to do. A workflow that has written its own title or sentence there still has it shown. The checklist names the document ("Have your Passport with you") and says the scan "Takes a few seconds", not "about a minute". The three texts take a `{document}` placeholder, so a workflow's own words for them can name it too. A passport is called "Passport" throughout the step, in its heading, the "Required" badge and the camera's hints, not "International Passport".
- **A one-sided document is scanned.** The heading for a passport or a one-sided card read "Capture Your Passport" and "Photograph your Passport. Position it within the frame and hold steady." It now reads "Scan Your Passport" and "Place your Passport within the frame." Only the defaults change (`uploadDocument.title.capture`, `uploadDocument.description.capture`): a workflow's own words are kept.
- **Two-sided IDs are scanned too.** The front of a two-sided card read "Capture Your {document}"; it now reads "Scan Front of Your {document}", like the one-sided documents and the web SDK. Only the default changes (`uploadDocument.title.scanFront`): a workflow's own words are kept.
- **No "I've turned it over" button.** After the front of a two-sided card is captured, the prompt that turns the sample card over no longer has a button to skip its wait: it moves on to the back by itself, after the same wait as before.
- **The face icon is drawn as Apple draws its face recognition face.** A round head that turns as the face turns, with eyes that look where the head is about to go, a nose and a mouth, in a heavier solid white line (the colour of the line round the window) with no shadow, in place of four corner marks in the workflow's colour. It acts out the four head directions too.
- **A lighter blur round the window, and the line outside it.** The full-screen liveness camera blurs the room round the window by 2 points (it was 11) under a thinner tint (0.08, it was 0.16), and the line round the window now runs outside it, 7 points clear of the window and 6 points wide, as the web SDK draws it.
- **Spoken prompts are a breath apart.** The pause between one prompt and the next is 0.7 seconds (it was a quarter of a second), so they no longer come back to back.
- **The card turns over in the frame.** Between the two sides of a card the camera keeps running, with no closing and reopening of it on iPhone, and nothing on screen moves: the sample already in the frame turns over where it stands, at its size, and the frame's hint line says "Good. Now flip your card over to scan the back." The side badge reads BACK and the heading names the back from the start of it, and the shutter and the upload button wait, saying why. The back's sample then stays in the frame for the back scan and fades as the front's does; it used to be hidden. The separate turn-over card over a dimmed camera is gone. The line is the workflow's `uploadDocument.flipBanner` text, which a workflow can now reword.
- **"Face Verification" is now "Face check".** The title of the liveness step uses a word people know. Only the default changes (`presence.title`): a workflow that sets its own title keeps it.
- **The liveness prompts use one wording on every Toden SDK**, the words the Toden voices say. "Kindly nod your head" is now "Nod your head", "Kindly turn your head" is "Turn your head", "Smile please" is "Smile", "Kindly move closer" is "Move closer", "Kindly move further away" is "Move further away", "Centre your face in the frame" is "Centre your face", "Kindly look straight at the camera" is "Look straight at the camera", "Kindly hold still" is "Hold still", and "Too bright. Reduce glare" is "Too bright. Reduce the glare". Only the defaults change (`presence.challenge.nod`, `presence.challenge.turn`, `presence.challenge.smile`, `presence.position.lookStraight`, `presence.position.moveCloser`, `presence.position.holdStill`): a workflow's own words are kept, and are said by the device voice.
- **Every change of instruction is said.** The liveness step used to speak only when its stage changed, so some lines were shown but never said. It now says the instruction whenever its words change: the hold before the screen flashes, the flash retry, the final capture's guidance, the retake, and the gesture asked for again after a second face leaves the frame. A second face still comes first, then the lighting, then the instruction, and the same line twice in a row is said once.
- **The device voice is the Enhanced one when the device has it.** For the prompts no Toden voice says, the SDK now picks the device's Enhanced (or Premium) voice for the language when one is installed, and the default voice otherwise.
- **`voiceGuidance` set in the app now wins over the workflow, key by key.** A workflow used to replace it whole. Now `VoiceGuidanceConfig(voice: 'rory')` keeps the workflow's `enabled` and `language`, and `VoiceGuidanceConfig.off` mutes the prompts whatever the workflow says; what the app leaves unset still comes from the workflow.

## 4.2.0

No breaking changes. The version jumps from 4.0.1 to 4.2.0 so the three SDKs share one number; there is no 4.1.0.

**Deploy note for Toden:** the letters-and-digits code and the work-address message need the matching server release, which sends `alphanumericCode` in the workflow and the `corporate_email_required` reason. Until then the code field stays digits only and a refused address shows the existing message. The declined session screen needs the server release that sends `session_declined`; until then a used-up code only disables the field. The limit on liveness attempts needs the server release that adds `maxLivenessAttempts` to the workflow and `/api/kyc/liveness/failed`; until then a failed face check offers Try Again as many times as before.

### Added

- **Codes with letters as well as digits.** When a workflow's email or phone verification turns on `alphanumericCode`, the code field accepts letters and digits, upper-cases them, and opens a text keyboard that capitalises, with autocorrect off. Paste and one-time-code autofill work the same way, and the instruction asks for the "6-character code". Digits-only codes are unchanged.
- **A clear message for work-address-only workflows.** When email verification takes work addresses only (`corporateOnly`) and the person enters a free-provider address, the SDK asks for a work email instead of showing a general error.
- **A screen for a declined session.** When a workflow's email or phone verification turns on `declineOnLastAttempt` and the person uses up a code, the server declines the session and the SDK ends the flow on its own screen: "We couldn't verify your email address" (or phone number), the server's message or a default one, and Close. Every later refusal on that session (starting or resuming it, saving progress, submitting) shows the same screen rather than an error with Try again, and `onError` receives `session_declined` once, the way a cancelled session reports `session_cancelled`. `EmailVerificationConfig` and `PhoneVerificationConfig` gain `declineOnLastAttempt` (default false).
- **A limit on liveness attempts.** On by default: the face check may fail 3 times in one verification, unless the workflow sets `maxLivenessAttempts` to 1 or 2, or turns the limit off with `false`. Each failed check is reported to the server, which counts them, and the panel under "Time's up. Let's try again." says how many attempts are left ("1 attempt left." or "2 attempts left."), shown as a small warning: an amber pill with a warning icon. At the limit the server declines the session (`session_declined`, reason `liveness_attempts_exceeded`) and the flow ends on the declined screen, "We couldn't verify your face", with the server's message and Close, and `onError` receives `session_declined` once. Try Again never waits on the report, and a report that fails changes nothing. `VerificationConfig` gains `maxLivenessAttempts`, set by the workflow (3 when it leaves the setting out).
- **An explanation before the chip read.** The chip step now opens on a screen laid out like the address-monitoring explanation, saying the document has a chip the phone can read and how to hold it: for a passport, close it and place the phone on the front cover (and try the back cover if nothing happens); for a card, place the phone on the card. It names where the phone's reader is (the top of an iPhone, the middle of an Android phone's back), asks for a thick phone case to come off first, and lists the photo page first: ticked when document capture already read the code that unlocks the chip, still to do when it did not. The read starts on Continue; it used to start the moment the step opened.

### Fixed

- **A used-up code no longer leaves the code field open.** Once a code has had its last wrong attempt (or the server refuses to check it again), the step says "Too many incorrect attempts. Request a new code.", the field stops taking input, paste and autofill, and the main button becomes "Send a new code". Sending a new code clears the field and opens it again. A wrong code with attempts left behaves as before.
- **Code errors are easier to see.** A wrong, expired or used-up code now shows in an alert box under the field, read out by screen readers.
- **A wrong code clears the field**, so the next try starts empty.
- **Code boxes stop growing.** The boxes stop at 56px wide, the same cap as the web and React Native SDKs, so a short code keeps phone-sized boxes, centred.
- **Android release builds scan again.** R8 removed the constructors ML Kit uses to start, so in a release build (not a debug one) ML Kit never started: the document was never detected, the code on the photo page never read, and no face found, while the camera ran. The keep rules the SDK ships now cover them, with nothing to change in your app. Release builds of 4.0.0 and 4.0.1 on Android have this problem.
- **A failed face check's message is never cut off.** "Time's up. Let's try again." and Try Again now rest on the bottom edge at their full height. They were squeezed into the strip under the camera window, which on a short screen cut off the top of the panel.
- **The photo-page scan's spinner is its normal size.** While the camera started, the spinner filled the screen.
- **A retaken document side is submitted with its own recording, or none.** A retake kept the recording uploaded for the earlier photo, so a retake with no recording of its own (a photo from the gallery, a clip that would not compress or upload) was submitted beside a recording of a different capture, which the server's injection check compares the photo with. Continue now clears the document's photos and recordings before uploading them again. A back captured for a two-sided ID picked earlier is no longer submitted with a one-sided one.

### Changed

- **Your organisation's logo by default, and a workflow's "None" wins.** With no `appearance.logo` from your app or the workflow, the flow shows your organisation's logo from the dashboard, as `'default'` does (it showed none). An empty `appearance.logo` (`''`) means no logo, and the workflow's value wins over the logo your app sets, as its theme does.
- **The code check names the session.** Checking an email or phone code now sends the session, as the web SDK does, so the step is charged when the check completes rather than at submission.
- **The flow follows the device's light or dark setting by default.** When neither the workflow nor your app sets a theme, the flow now opens in the applicant's device setting (`system`). It used to open light whenever your app passed an appearance. Set `appearance.theme` (or the workflow's theme) to `light` or `dark` to pin it.
- **The chip screen says each thing once.** The header says where to hold the document ("Hold your document flat against the back of your phone until it's read."), so the body no longer repeats it: it shows "Waiting for the chip", then "Chip found. Keep still until this finishes." with each step of the read. The builder preview now shows the same screen. New defaults, shared with the web and React Native SDKs: `nfc.description` as above, `nfc.waiting` "Waiting for the chip" (it was the placement instruction, and now also labels the waiting line, so your wording reaches it) and `nfc.skip` "Continue without the chip".


## 4.0.1

- iOS builds no longer fail with "The compiler is unable to type-check this expression in reasonable time" in `DocumentDetector.swift`. Some Xcode versions could not compile the check that a document lies wholly inside the frame; it is now written in a form every Xcode handles. Detection is unchanged.

## 4.0.0

The first release as `toden_flutter`, and the first release since `myaza_kyc_sdk_flutter` 3.7.0. 3.8.0 was never published; its changes are here too.

**This version needs a native rebuild** (new native code on iOS and Android).

### Upgrading from `myaza_kyc_sdk_flutter`

- The package is renamed from `myaza_kyc_sdk_flutter` to `toden_flutter`. Change the dependency in `pubspec.yaml` and your imports to `package:toden_flutter/toden_flutter.dart`; the API is unchanged. `myaza_kyc_sdk_flutter` receives no further releases.
- The Android package moves from `co.myazahq.kyc` to `co.toden.flutter`. If your `AndroidManifest.xml` declares the presence foreground service, change it to `co.toden.flutter.PresenceForegroundService`. The geofence and boot receivers are declared by the SDK and need no change.
- The iOS background task id (`co.myazahq.kyc.presence.checkin`) and the Keychain service holding the stable device id are unchanged, so your `Info.plist` stays as it is and devices keep their id.

### Toden names for the bundled ML Kit flag and the iOS check-in task

- Bundle the ML Kit models with `todenBundledMlKit=true` (in `android/gradle.properties`, or the root `ext`/`extra`). The old name, `myazaKycBundledMlKit`, still works when the new one is not set.
- The iOS background check-in id is now `co.toden.presence.checkin`. An `Info.plist` that lists the old `co.myazahq.kyc.presence.checkin` keeps working; if it lists both, the SDK schedules with the new one.

### API hosts

- Each environment now has its own host, as the docs list them: `pk_test_` keys go to `https://sandbox-api.toden.co` and `pk_live_` keys to `https://api.toden.co`. Both used to go to `https://trust.myaza.app`.

### Presence token and OTP settings from the session

- Presence: the `presenceToken` from `POST /verify` is stored beside the on-device pin and in the native background stores, and sent on every report, so reports from the phone that captured the address keep their full weight. Pins saved before this have no token and report at the foreground tier until the person verifies again.
- The contact step sends `sessionId` on `/contact/send` and sizes the code field from the `codeLength` the server returns.

### Document review and audio

- `documentReview` (default off): `true` shows the review screen after a document scan. Uploaded photos always get the review, and so does a scan that failed to upload or that the capture check could not read.
- `livenessAudio` (default off): records sound in the liveness video, and the consent screen says so. It needs the same microphone setup as `documentAudio`.
- `documentAudio` (default off): records sound in the document video, and the consent screen says so. Add `NSMicrophoneUsageDescription` on iOS and `RECORD_AUDIO` on Android to allow it. Without them, or if the person refuses, the video is silent and nothing fails.

### The Toden address book

- When the organisation has it on, the address flow opens with a choice: use an address the person saved with Toden (an email, a six-digit code, then a pick) or enter one. A picked address skips the map, the entrance photo and the review, and is sent as `addressBookReuse` instead of a pin.
- A flow with a presence check lists only saved addresses whose presence was confirmed in the last six months, and says why others are missing.
- If the server refuses the picked address (the code expired or the address can no longer be used), the flow returns to the address book step instead of ending on an error.
- The review step offers an unticked box to save the confirmed address to the person's own Toden address book, with the directions and the entrance photo each included only if they choose.
- Never offered on business verifications.

### Scoped business workflows

- A business workflow with the address, questionnaire or contact scope now runs that scope's own steps. It never opens the business application (company search, registry lookup, key people, documents or the applicant's own check).
- Those screens name the business: the welcome screen and its list of steps, the email and phone code steps, proof of address, the address screens, the questionnaire and the success screen. A workflow's own wording for the person's version of a text still applies to the business version. Presence checks for a business count days at the premises only.
- A business workflow with a face check scope shows "Unable to start verification" and never opens the camera. `onError` receives `invalid_workflow`.
- A submission the server refuses with `entity_type_mismatch` (the reference names a person on a business workflow, or the reverse) is reported as `invalid_workflow` with a clear message, not as something to retry.

### Business documents, one group at a time

- The business documents step groups what the organisation asks for (legal presence, company details, ownership structure, authority to represent the business, address, financial, tax, licences and permits). The applicant uploads one document per group, one group at a time, instead of facing a slot for every document.
- The applicant never says which document they uploaded: the group lists the documents it accepts, and the server recognises which one it is from its text. Uploads are sent as `{ group, mediaId }`. An upload saved in an earlier session before this change still fills its group and is sent by its type.
- Each accepted document shows how recent it must be ("From the last 3 months") when the workflow sets a validity window (`maxAgeMonths`). The date is checked after submission.
- A new screen: the groups are a vertical carousel. The open group's card is in front, the next group's card is tucked behind it at the top (showing its title and what it will ask for) and the previous group's card behind it at the bottom (its file, or Skipped, with Change to reopen it); a thin edge beyond each shows there are more groups that way. The open card shows its position ("2 of 5"), the documents the group accepts with how recent each must be on its own line, and a tall upload area that is itself the control: tap it to choose a photo, take one, or pick a file (there is no separate Choose or Take a photo button, so the button under the card is the only primary button). Once uploaded, a card shows the file with Replace and Remove. A new upload replaces the group's earlier one.
- Moving on brings the next card down into the middle; Back brings the previous one up. The tucked cards fade in, and when the system asks for less motion nothing slides. Screen readers hear which group has opened ("2 of 5: Ownership structure").
- The button reads Next on every group but the last and Continue on the last; an optional group with nothing uploaded reads Skip.
- A finished group keeps its number, with a small tick on it, so the count stays visible. A file name that is a random id (as phone cameras often give) shows as Uploaded instead.
- An optional group can be skipped with Skip. The back arrow walks back through the groups before leaving the step.
- A refused submission (`missing_documents`) names the missing groups when the server sends `missingGroups`, else the missing documents.
- Needs the matching server release, which accepts one document per group.

### The whole document, corners included

- A document is photographed only when all four of its corners are in view, with a little space past each one. Passports were captured with the bottom edge, where the machine-readable zone is, cut off. The hint says what to change: "Fit all four corners of your ID inside the frame" or "Move back a little so there is space around your ID".
- The shutter waits for the corners too, and the photo is cropped to the document plus that space rather than to the guide.
- Android now finds the document's corners itself. A device that cannot (the camera-plugin fallback) captures as before.
- Fixed: after a ready frame that was not used (the camera still settling, or the wrong document), auto-capture could fire on the next frame whatever was in view.

## 3.7.0

The entry point is now `Verification`, the flow carries the Toden brand, and Bricolage Grotesque ships inside the package. The package name is unchanged.

### New names

- The entry points are `Verification.show()`, `VerificationWidget`, `VerificationConfig` and `VerificationAppearance`.
- `KYC`-prefixed types are now `Verification`-prefixed: `VerificationError`, `VerificationSubmission`, `VerificationResult`, `VerificationStep`.
- The presence classes are `AddressPresence`, `BackgroundPresence` and `PresenceService`.
- The exported widgets and theme classes use a `Ui` prefix: `UiButton`, `UiInput`, `UiColors`, `UiSpacing`.

Every earlier name still works as a deprecated alias, so existing code compiles unchanged.

### Fonts

- Text at 16px and up is set in Bricolage Grotesque. Smaller text and anything typed into a field stays Geist. Headings are unchanged. An organisation's own body font still replaces both.
- Bricolage Grotesque is bundled. It was fetched from Google's font servers at first launch, which showed a fallback face first and left the flow in the system font with no connection.

### Brand

- The flow says Toden where it said Myaza: the footer logo, the consent notice (which now links to toden.co/legal) and the default wording.
- New default colours: a neutral grey scale in place of the purple-tinted one. Colours set through `VerificationAppearance` or a workflow are unchanged.
- The NFC step uses the phone-and-chip icon, matching the dashboard.

### API address

The SDK calls the verification API under `/api/v1` (for example `/api/v1/verify`). The earlier `/api/kyc` addresses keep working on the server, so older versions of the SDK are unaffected.

### Fixes

- The dark header uses the same surface colour as the cards. It was a pale purple band.

## 3.6.0

A full-screen liveness camera, signing on screen, and no selfie review by default.

**This version needs a native rebuild.** It adds native code on iOS (`pod install`) and Android.

### The SDK now asks for location all the time

On iPhone, and on Android 11 and later, the SDK never asked the person to allow location all the time. `MyazaBackgroundPresence.enable()` and `MyazaPresenceService.enable()` answered `backgroundDenied` unless the person had already chosen it in Settings, so background presence monitoring did not start and checks collected only app-open reports.

The SDK now asks itself, on both platforms:

- **iPhone** shows the "Change to Always Allow" prompt, once per install.
- **Android 11 and later** opens your app's location settings page, where the person picks "Allow all the time". After two refusals Android shows nothing.

After a refusal, send the person to Settings with `openLocationSettings()`.

### People already being checked get background monitoring

People who verified before this version were never asked for location all the time, and the SDK only asks right after a verification. `MyazaAddressPresence.report()`, the call your app already makes when it opens, now does it for them: when the person's check is still running (or their always-on monitoring is between two checks) and background monitoring is not on, the report switches it on.

- The person sees the system's "allow all the time" prompt once. The SDK never asks again from a report, whatever they answer.
- If they already allowed it in Settings, it is switched on with no prompt.
- Nothing happens when the check has finished, monitoring was stopped, the server cannot be reached, or the workflow has background monitoring off.
- The result carries `background` when the report tried, with the same reasons `enable()` gives.

Your app still needs the background location declarations, as before. To show your own explanation first, pass `autoBackground: false` to `report()` and call `MyazaBackgroundPresence.enable()` when you are ready.

### A stay is reported sooner

The background tier recorded a stay when the person left, or at a "still here" check-in once it had run three hours. Someone who came home and stayed in therefore showed nothing for three hours. The first check-in of a stay now comes after 35 minutes; later ones stay at three hours. Android schedules a check-in about 40 minutes after each arrival, and iOS asks for its background refresh at the same point when your app has opted in. The OS still decides when one runs.

`presenceStay()` returns the stay the phone has open (`since` and `nextReportAt`), or `null`, so your app can tell the person a report is on its way.

### Reading the check's status

`fetchPresenceWatchStatus(apiKey:, externalUserId:)` returns where the check stands on the server: its status, progress from 0 to 1, nights and days counted, and when it ends. It never throws; `null` means the server could not be reached.

### The liveness camera is full screen

While the liveness camera is live it now takes the whole screen. The camera runs edge to edge, sharp inside a tall window for the face and blurred around it, with the instruction above the window and the step count below. Back and close are drawn over the camera in the flow's own colours. The face is judged against the window, and a check that fails stays on the camera with the reason and Try Again.

A phone that cannot keep up with the blur gets a plain tint around the window instead.

The photo now waits for the person to face the camera and hold still, takes three frames and keeps the sharpest, and retakes by itself up to twice when the result is soft.

No change to your code.

### No selfie review unless you ask for one

**This changes existing integrations.** After the liveness capture the SDK used to show the selfie with Retake and Continue. It now hands straight on to the next step. A liveness selfie is evidence, not a portrait, and the capture already waits for a face that is in the window and still.

Switch the review back on with `selfieReview` on `MyazaKYCConfig`, or with the switch on the workflow's Presence Intelligence step. On a biometric workflow its own setting wins. A selfie that fails to upload still shows the review, which is where the retry is.

### Going back to a finished liveness step

Going back to the liveness step after the selfie is taken now shows "Selfie already taken" with the photo and Continue. There is no Retake, so the check runs once per session.

### Sign a supporting document on screen

A supporting document in a workflow can now be signed on screen. The workflow sets `capture` on the document: `upload` (the default, as before), `draw` (a signature drawn on screen) or `draw_or_upload` (either). The person signs in a box with Clear and an Expand button for more room, and "Use this signature" stays disabled until there is real ink. With `draw_or_upload` they can switch to "Upload a photo of your signature instead".

After saving, the card shows the signature with an Edit action that reopens the box with the signature in it. A session picked up later shows a mark that it was signed, not the drawing itself.

Existing workflows are unchanged: a document with no `capture` is uploaded as before. The server must be on a version that accepts drawn signatures.

### The SDK stands down when monitoring is stopped

When your organisation stops address monitoring for a user, the next `MyazaAddressPresence.report()` switches background location off and the Android foreground service, forgets the stored address and answers the new reason ``PresenceReportReason.stopped``. Before this the phone kept reporting to a check that no longer existed.

`standDownPresence(externalUserId)` does the same on request. **If your code switches over every `PresenceReportReason`, add a case for `stopped`.**

### The footer reads "Protected by"

The footer under every step now reads "Protected by" with the Myaza mark, as the web SDK does. It read "Powered by". A custom footer logo already read "Protected by".

### One spinner everywhere

Every loading state now shows the same spinner as the web SDK, in place of the platform's own. The pulsing loader is that spinner too.

### A natural smile passes on iPhone

The smile step on iPhone asked for a wider smile than most people give. It now accepts a natural one.

### The iPhone's own name on results

The device reported with a verification read "iPhone". It now reads the model's name, for example "iPhone 16 Pro Max". This raises `device_info_plus` to `^11.3.0`.

### The flash check tells the server when each colour came on

The submission now carries the time each flash colour came on, measured from the start of the recording, so the server's own check of the recording looks in the right place. No change to your code, and an older server ignores the new field.

### The hosted map gets longer to load

The SDK waited 8 seconds for the hosted map before falling back to the built-in one. It now waits 20 seconds, which a slow connection needs. A picture or script on the map page that fails to load no longer sends the person to the built-in map.

## 3.5.0

Device integrity and app attestation signals, and a screen for a cancelled verification.

**This version needs a native rebuild.** It adds a native device-intelligence channel on iOS and Android.

### Device integrity and app attestation

When the workflow's Device Intelligence is on, the SDK now sends:

- the same per-install device ID on every upload as in the submission's fingerprint;
- a stable device ID that survives a reinstall (a Keychain value on iOS, `ANDROID_ID` on Android);
- root, jailbreak and hooking checks, with no permission or prompt;
- an attestation of the app: App Attest on iOS and the Play Integrity Standard API on Android, against a single-use challenge from the server, given at most about five seconds and left out if anything fails.

Attestation needs one-off setup in your app: the App Attest capability on iOS, and linking your app to Myaza's Google Cloud project in Play Console on Android. See "Device attestation" in the README. Without it, attestation is simply left out and the rest of the flow is unchanged.

### A screen for a cancelled verification

An organisation or Myaza support can now cancel a verification session midway. When the server says a session is cancelled (on start, on a progress save, on submission, or in the result check), the flow stops on a screen reading "This verification was cancelled", with the server's message and a Close button. There is no Try again or Go back: the session cannot continue until it is reopened from the dashboard. `onError` fires once with the new code `session_cancelled`.

A failed session start used to be ignored so the flow could carry on. A cancelled session is the one exception: the flow now stops instead of walking the person through steps the server will refuse.

## 3.4.1

Fixes for business applications, and a way back after a refused submission. No native rebuild is needed.

### The applicant's own check reaches the server

In a business application, the applicant's own identity check was sent without the application's session. The server refuses that, the refusal went unnoticed, and the flow ended on success with the applicant never verified; reopening the app resumed at the applicant's ID step. The check is now sent with the session, as the web SDK does.

### Company documents survive a resume

An applicant who closed the app partway through a business application came back with no company documents, and the submission was refused as missing them. The uploaded documents are now saved with the rest of the progress and restored as uploaded.

### The success screen waits for the key-people list

The business success screen now stays on the loader until the server has settled the key-people list (for up to 15 seconds), so Done never shows beside a list that is still loading. The key-people cards also have space between them, and a long role no longer cuts off mid-word: role, share and country read as one line.

### Go back after a refused submission

When the server refused a submission, the error screen offered only Close, even when its message asked the person to fix something earlier in the flow. It now also offers Go back, which returns to the step that can fix the refusal: company documents, company details, key people, supporting documents, questionnaire, proof of address, address, or the photo a refused upload names. When the refusal doesn't point at one step, Go back returns to the step before submission. Coming back to the end submits again. Refusals that going back can't fix (not enough credits, an invalid API key) still show Close alone.

## 3.4.0

Background presence now records a stay while the person is still at home, a visible sheet handle in dark mode, the progress bar as the default indicator, and fixes on the address confirmation screens.

### The progress bar is now the default indicator

A workflow or config that doesn't choose a progress indicator now shows the thin bar on the header's bottom edge instead of the numbered step circles. To keep the circles, set `progressStyle: MyazaProgressStyle.steps` (or choose Steps in the workflow builder). Workflows that already chose a style are unchanged.

### "Edit" keeps clear of the entrance photo on the address review

On the "Confirm your address" card, the "Edit" link sat right against the entrance photo that hangs over the card. When a photo is there, "Edit" now sits under the address instead; without one it stays where it was.

### Sheet handles are visible in dark mode

The grab handle on the verification sheet and on the smaller sheets inside the flow (address details, country picker, key people) was drawn in a dark grey that nearly disappeared on dark themes. On dark themes it now uses the theme's own text colour at 40%, which stays visible on any dark palette an organisation brands. Light themes are unchanged.

### The address intro button now reads "Continue"

The button on the "Let's confirm your address" screen said "Got it, let's go". Google Play's guidance for the disclosure shown before a background location request asks for a clear accept button rather than a vague "Got it", and a reviewer can treat this screen as that disclosure. The default is now "Continue". If you set your own text for `address.intro.start`, nothing changes for you.

### "Still here" check-ins for background presence

A geofence only reports when the person crosses its edge, so a stay used to be recorded only when they left: someone who hardly leaves home earned little background evidence, and one exit the phone failed to report capped a multi-day stay at 24 hours. The plugin now records a stay while the person is still there, once it has run three hours: on every app open (an inside `MyazaAddressPresence.report()` reading, and each iOS launch), on each reading of the Android foreground service, every two hours or so on Android through WorkManager (no manifest change), and on iOS through background refresh if you add the identifier and the `fetch` mode to `Info.plist`. Rebuild your app after upgrading.

## 3.3.0

Passive Liveness, customisable texts, the organisation's own footer logo, silent capture and a bright screen during liveness.

This release changes the plugin's native code on Android and iOS, so rebuild your app after upgrading.

These features need the Myaza server release of 2026-09-28. Against an older server the flow still completes: the new settings are simply ignored, and silent frames are refused at upload and left out.

### Passive Liveness, and a head turn in every 3D Active Motion run

`livenessMode: 'passive'` asks the person to hold still for a moment while the SDK records a short clip and takes the selfie. There are no prompts: Myaza's liveness model decides from the capture. 3D Active Motion now always includes a head turn, and the SDK reports the prompts it ran.

### A bright screen during liveness

While the liveness camera is on, the flow shows its light theme and raises the screen to full brightness, then restores both. Android changes the brightness of the SDK's own window only and iOS uses `UIScreen.brightness`, so no permission is needed. A workflow turns this off with `livenessBrightScreen: false`.

### Customisable texts

A workflow can reword the main text of each screen through its `texts` setting, on the same keys as the web SDK.

### The organisation's own footer logo

When a workflow uses custom trust branding, its logo replaces the Myaza mark in the footer, and the consent notice names Myaza Trust as the processor for the organisation.

### Silent capture

On the document review, the SDK briefly opens the front camera with no prompt, flash or shutter sound and takes one frame of the person holding the ID. It is on by default; a workflow turns it off with `silentCapture: false`.

### Liveness is reported more honestly

A flash sequence that could not be measured no longer counts as passed, a recording that fails to upload is reported with its reason, and a resumed session asks for the selfie again rather than reusing one it cannot show.

### Selfie guidance

The selfie primer asks for a bright spot with no glare and an uncovered face (glasses off), and no longer states a duration.

### Fixes

A resumed KYB application picks up at the applicant's own verification. The consent screen discloses supporting documents the flow may ask for. In development, a workflow's own logo and the footer logos now load over a USB tunnel (`adb reverse`), like the organisation logo already did.

### Background monitoring is on by default, and the SDK turns it on

When a presence flow is submitted, the SDK now asks the person to allow location all the time and arms the background geofence itself, unless the workflow switches Background monitoring off (`presence.background: false`; a workflow that does not mention it is now on). You no longer call `MyazaBackgroundPresence.enable()` for it. It still needs the background-location entries in your own manifest and Info.plist; without them the request comes back refused and the foreground reporter is the only source of evidence.

### The SDK sends the first presence report itself

When a workflow enables presence verification, the SDK now reports presence on its own the moment the flow is submitted, so the watch gets its first day (and night, when submitted at night) without any code in your app. Until now every observation depended on your app calling `MyazaAddressPresence.report()`, and apps that had not added that call produced watches that collected nothing and lapsed as inconclusive.

Later days still come from your app: keep calling `MyazaAddressPresence.report()` on app open, or enable background monitoring. A call you already make at submit is harmless, since one day's reports merge into one. The pin is stored under your `userId`, so pass one: without it there is nothing to report against, and the server now starts no watch.

## 3.2.2

A multi-region workflow no longer has its ID types narrowed by the host app.

- **A consumer's `idTypes` prop can no longer narrow a multi-region flow.** Such
  a flow declares its offering inside `countries[]`, where a country pinning
  nothing already means "every granted ID for that country", and leaves the
  top-level list unset. The merge read that unset value as "the flow did not
  define it" and kept the prop, which the picker then falls back to for any
  country pinning none of its own, so a hardcoded `['bvn','nin','passport']`
  reduced a 58-country flow to three Nigerian types, on every country. The prop
  is now dropped at the merge, so a flow that sets its OWN top-level list still
  wins and single-country flows are unchanged.
- **Retake draws a circular arrow, not a rotating hand.** Lucide's `rotateCcw`
  is a circular arrow; Hugeicons reuses the name for a hand rotating an object,
  so every Retake and retry control drew a hand. The fourth name collision in
  this set found by comparing path data rather than names.

## 3.2.1

Icon and dark-mode corrections found after 3.2.0.

- **The back control draws a long arrow.** 3.2.0 mapped it to Hugeicons'
  `MoveLeft`, which is a move affordance (an arrow trailing a dot), so it drew
  a stray circle. The set has no long-tailed arrow (its longest spans 13.5 of
  the 24-unit viewBox against Lucide's 20), so the glyph is drawn locally in
  `widgets/icons/glyphs.dart`, path for path with the web SDK.
- **The fullscreen toggle draws a real expand icon.** `Maximize02` is a pinch
  gesture in this set, not corner arrows; it now uses `Expand`, the glyph the
  dashboard and the web SDK draw.
- **The supporting-documents card is the lifted surface.** The card and the
  wells inside it were the wrong way round against the web SDK, in both light
  and dark. Four surfaces are corrected: the card, the "what we read from it"
  well, the read chips and the Optional pill.
- **The restored-selfie note is readable in dark mode.** It was the only string
  styled from Flutter's ambient Material theme, whose `bodySmall` is a dark grey
  meant for light backgrounds.

## 3.2.0

### One icon set across the product

The SDK now draws Hugeicons Stroke Rounded, the set the dashboard and the web SDK
already use, so a step looks the same whichever surface renders it. Only React
Native is still on the old set.

Every icon comes through `lib/src/widgets/icons/`, the same shape of boundary the
web SDK uses, and `MyazaIcons` names each one as Lucide did, so the three SDKs
stay in lockstep by the NAME a step picks rather than by the glyph. Where the web
SDK already draws a name, the entry resolves to the *same* drawing: the mapping
goes through the icon set's own alias table rather than being guessed from the
name.

Nothing in the public API changes and an existing app needs no code edit.

- `lucide_icons_flutter` is replaced by `hugeicons`.
- `MyazaIcon` takes its icon positionally like Flutter's own `Icon`, inherits
  colour and size from `IconTheme`, and holds its space on a null icon, so a row
  of optional icons still does not shift.
- The theme toggle was the last Material icon and joins the set, so nothing is
  left drawing a second language.

### An icon keeps its own size inside a fixed-size parent

`MyazaIcon` draws an SVG, and an SVG fills the box it is given, where Flutter's
`Icon` draws a font glyph that stays its own size whatever box it is handed. A
`Container(width: 56, height: 56, child: MyazaIcon(..., size: 28))` passes tight
constraints, so the glyph silently grew to 56, about twice what the call site
asked for. Affected every fixed-size container in the SDK, the consent hero
among them.

The drawing is now pinned to the resolved size and centred, which is the
structure `Icon` already has.

## 3.1.0

### Supporting documents

A new step collects the artefacts an organisation holds **on file** (a NIN slip,
a signed mandate, a bank letter), as opposed to the identity evidence the
verification is decided on. It sits after the identity checks and before proof of
address, because the documents are resolved against the ID the person actually
verified with.

There is no catalogue. The organisation names each document it asks for, so the
SDK renders the title and guidance the workflow sent rather than captioning a key
it recognises. A document with no title is not asked for at all.

Entirely workflow-driven (`supportingDocuments` on the resolved config), so
nothing in the public API changes and an existing app needs no code edit to
receive it.

- One card per requested document, naming **what the document is being taken
  for**: the values the server will read off it appear as chips under the
  guidance, so a slot says more than a noun.
- Per-document **ID scoping**. A document scoped to `NG/nin` is never demanded of
  a passport holder, which is what stops the step being a dead end.
- **`alwaysAsk`** shows the slot to everyone while the scope decides only who
  must provide one, for an organisation that will take a document from anybody
  who has it.
- The **consent screen discloses the step**, a scoped document included. Consent
  runs before an ID is picked, so a disclosure gated on the resolved step order
  would leave every scoped document unmentioned.
- Where nothing is required, Continue reads **Skip**: pressing on is a deliberate
  choice to add nothing.
- Uploads survive a resumed session, carrying the document and its media id
  rather than preview bytes.

The number matches the web SDK's 3.1.0, so both platforms carry the same one for
the same release.

## 3.0.4

- **Backing out of the camera no longer strips the header.** Opening document
  capture, pressing back, then picking the ID again rendered the step with no
  header and its content tucked under the status bar. The layout flag that lets
  a full-bleed camera take the whole sheet outlived the screen that raised it,
  so returning applied it to a screen with no camera on it. It is now cleared
  whenever the flow changes step. No app change is needed to pick this up.
- **The country flag now sits beside the document and chip steps.** It already
  appeared on the ID-selection steps and then disappeared at exactly the point
  the applicant is holding the document it describes.

## 3.0.3

- **Workflow ID types on single-country flows.** Publishing a workflow stores
  its ID selection per country, and a flow offering a single country is stored
  that same way. The ID picker ignored that list whenever it held one entry and
  offered every ID type the organisation had been granted instead. Republishing
  a single-country workflow therefore changed every other setting and never the
  ID types. Multi-region flows were unaffected, and no app change is needed to
  pick this up.
- **The loader now follows your appearance.** The indicator shown while a
  `workflowId` mount resolves was always drawn in the built-in light theme, so a
  dark or brand-coloured flow repainted the moment it opened. It now uses the
  `appearance` passed to the SDK. Colours a workflow publishes still take
  precedence once it has loaded.

## 3.0.2

- Migrated invite-link sharing to the `share_plus` 12 `SharePlus` API.
- Requires `share_plus >=12.0.0 <13.0.0`, allowing host apps on
  `share_plus` 12.x to resolve cleanly.

## 3.0.1

- Relaxed the `share_plus` dependency constraint to allow host apps on
  `share_plus` 12.x.

## 3.0.0

Two changes in this release need action from some apps, which is what makes it
a major:

- **iOS dependency floor.** `device_info_plus` now needs 11.2.1 or later. An app
  that pins it to 10.x must move to 11. See "Swift Package Manager on iOS".
- **Android ML Kit models are fetched, not bundled.** This takes about 18.5 MB
  per device out of the APK, but the models now arrive through Google Play
  Services, so a build shipping to devices without it (Huawei, bare AOSP) must
  set `myazaKycBundledMlKit=true` to keep the offline models. See "A smaller
  Android app".

Everything else is additive. The version also matches the React Native SDK's
3.0.0, so the two platforms carry the same number for the same release.

### Opting out of the NFC permission

The SDK depends on `flutter_nfc_kit` for the eMRTD chip read, and that plugin's
own manifest declares `android.permission.NFC`. Android merges a plugin's
manifest into the host app's, so the permission appears in every build whether
or not the workflows in use touch the chip step, and there was nothing in the
README telling anyone how to remove it.

The platform-setup section now documents the removal:

```xml
<uses-permission android:name="android.permission.NFC" tools:node="remove" />
```

Nothing else changes. The chip step already checks for a radio at runtime and
skips itself when there is none, so a build without the permission behaves
exactly like a phone with no NFC hardware.

Documentation only, no code change, and no effect on apps that do read chips.
Unlike the React Native SDK, Dart has no conditional dependencies, so
`flutter_nfc_kit` still ships either way; the plugin carries no native library,
so what it costs is the permission rather than the download size.

### Swift Package Manager on iOS

The iOS plugin now ships a Swift package beside its podspec. Flutter no longer
warns that `myaza_kyc_sdk_flutter` does not support Swift Package Manager, and
an app that uses Swift Package Manager (the default from Flutter 3.44) builds
the plugin as a package instead of falling back to CocoaPods for it. Apps that
still use CocoaPods need no change.

`device_info_plus` now needs 11.2.1 or later (it was 10.1.0), the first release
that builds as a Swift package, so it drops off that warning too. An app that
pins `device_info_plus` to 10.x needs to move to 11. `flutter_tts` and
`video_compress` have no Swift Package Manager release yet, so Flutter still
lists them and builds them through CocoaPods.

### Document capture without the camera

A workflow can now set `allowDocumentScan: false` (also a `MyazaKYCConfig`
field). The document step then never opens the camera or asks for camera
permission: the person picks a photo of each side from their device, and the
usual preview, review and upload follow. At least one of `allowDocumentScan`
and `allowDocumentUpload` stays on, so a config with both off uses the camera.

### A smaller Android app

On Android the SDK now fetches its two ML Kit models, face detection and text
recognition, through Google Play Services instead of shipping them inside the
host app. Measured on the example app, an arm64 phone now downloads 32.00 MB
instead of 55.75 MB. Both are
requested the moment the flow opens, and the manifest names them, so a Play
Store install usually fetches them before the app first runs.

A model that has not arrived yet can no longer fail silently. The liveness step
waits for the face model and says so if it cannot be set up. The passport
scanner waits for the text model and lets the person continue without the chip
when it cannot. Document auto-capture asks for the model but never waits for it,
since the shutter works without it.

Apps that ship to phones without Google Play Services, such as Huawei devices,
can bring the bundled models back with `myazaKycBundledMlKit=true` in
`android/gradle.properties`.

### Release builds no longer fail on this plugin

The plugin now compiles against Android 36, which three of its dependencies
require. On 34 every host app's release build stopped before reaching app code.
Some third-party plugins in the tree still declare 34, so the README shows the
override a host app needs until they catch up.

## 2.7.0

### The address flow, complete

Address Intelligence on Flutter now walks the same four steps as the web SDK:
a search box (Google autocomplete where the org has it, an explicit search
otherwise), a satellite map with the pin to place, an entrance step that frames
the doorway in Street View imagery where coverage exists and falls back to a
photo where it does not, and a confirmation card. The details sheet edits every
part of the address, a workflow can require any of them, and the flow will not
confirm until the required ones are filled. On a development key the
confirmation card carries a test-result picker for the address verdict, and a
sandbox key gets placeholder maps and a canned device fix rather than live
vendor calls.

### Proof of address knows its market

The proof-of-address step names the document kinds the org accepts, per
country, and asks for the applicant's country on the address scope so the
right kinds are offered. Whether the applicant's name must appear on the
document is now the workflow's rule (required, optional, or not needed), and
the copy follows it.

### Presence that reports

The presence reporter waits for the server to mint its watch before posting
(a report made straight after submission used to land on nothing), and takes
the platform's last known position when a fresh fix does not arrive in time.
The session start now sends the device block, so the dashboard knows the phone
and SDK from the moment the flow opens rather than after it submits.

### Biometric flows

The face check and enrolment screens are one design with the React Native SDK:
a selfie review that a workflow can switch off, one loading screen from the
shutter to the verdict when the workflow delivers it in the app, the org's own
words on the waiting and verdict screens, and a `show()` that takes the flash
sequence length. The liveness ring builds in the workflow's brand colour
rather than the default purple.

### Smaller fixes

A workflow can skip the opening consent screen, and a flow with no consent
opens on its first real step (an address flow used to open on the pin instead
of the search). The confirmation card falls back from the static picture to the
framed Google map before the built-in tiles, without a second pin, and its
address band fits a 360dp phone. Android map gestures no longer fight the page,
and a review whose entrance image never arrives drops the empty frame.

## 2.6.0

### Several IDs in one run

A workflow can now ask for two or three IDs and get back one verification. The
applicant picks each in turn, an ID already used disappears from the later
choices, and one selfie covers the whole run: every ID is matched against it
rather than asking for a new one each time. A position strip above the steps
says which check they are on, because without it a three-ID run is three visits
to the same-looking screen with nothing distinguishing them.

### The KYB application catches up

Business flows on Flutter collected a registration number and stopped. They now
run the whole application: company documents requested by type before the people
step, key people sectioned into beneficial owners, shareholders, and directors
and representatives, corporate shareholders recognised as companies rather than
filed as people, and the registry check running at the moment the applicant
picks their company so the register's own list of officers is on screen before
the form asks who they are.

A KYB submission is also no longer described as an identity check. It is a
company being verified, and calling it "identity verification" told the
applicant they were doing something other than what they were doing.

### Coming back to where you left off

Closing the app used to mean starting again. A remount now restores the step,
the captures and what was typed, and an anonymous mount sends a device id so a
session can be found again without an account. A partial or older snapshot
restores less rather than breaking: the flow never fails because progress was
saved by a different build.

### The links the applicant still needs

A KYB applicant's job is not over when they submit: every director and owner
still has to verify, and those invites outlive the session by days. The success
screen now shows the server's reconciled list rather than the draft the
applicant typed, so people the register added appear and roles it corrected are
right. Tapping Done with checks outstanding offers a way back to the links
instead of closing over them.

### A refused contact code no longer loops

Contact proofs are single-use and expire about half an hour after the code is
checked, but they are saved with session progress and restored on resume. A
returning applicant therefore carried a dead proof while the step still read
"verified", the submission was refused, and Try Again resubmitted the same dead
token forever. The SDK now reads which channels were refused, clears exactly
those, and returns the applicant to that step with an explanation. Verifying
goes straight back to the submission. Nothing else they entered is touched.

### Redo only what was asked for

When a reviewer sends an application back for one document, the applicant walks
that step and no others. Previously the narrowing was collected and then
ignored, so a request to retake one photo restarted the entire flow.

### Smaller things

A name that matches nobody on the register preselects "I'm not one of these
people" rather than leaving the choice blank, which made claiming to be a
stranger the easiest way forward. The wait while the register is read shows the
roster it is about to become instead of a spinner. Sheets take the system's own
corner radius and sit at the system's height, every one has a handle and a close
button, and their corners run concentric with the device's display. Text that
could not be read against its background is fixed, and a sheet no longer runs
under the Dynamic Island.

Two fixes worth naming: the register's answers were being discarded after the
lookup that paid for them, and a wrong type on the poll response stopped Flutter
polling for results at all.

## 2.5.0

### Non-production flows say so

A sandbox flow is pixel-identical to a live one. That is the point (you are
testing the real thing), and also the hazard: screenshots get mistaken for
production incidents, testers wonder why a real passport was rejected, and a
`pk_test_` key shipped to production looks like it works right up until nobody
is actually verified.

A strip above the header now names the environment. It reads from the
**server's** config rather than sniffing the API key prefix, because a hosted
handoff session authenticates with an `hs_` token that carries no environment
slot: key-sniffing would leave exactly the surface an end user sees unlabelled.
Development is labelled too, and differently: it runs the real pipeline against
staging provider credentials, so "test data only" would be untrue there.

Production flows are unaffected: nothing is drawn.

### `progressStyle: none`

A third option alongside `steps` and `bar`: no progress element in the header at
all. For hosts whose own surface already communicates progress, or short flows
where a step count is more noise than reassurance. The brand row and controls
stay; only the progress element is dropped.

An unrecognised value still falls back to `steps` rather than throwing, so a
newer server adding a fourth style will not break this SDK.

## 2.4.0

### PACE chip access

The eMRTD reader spoke Basic Access Control only, so passports issued with PACE
as their sole access protocol, standard across the EU since roughly 2014, and
spreading, could not be read at all. PACE is now implemented alongside BAC, and
the session negotiates: PACE where the chip offers it, BAC where it does not.

Which protocol a read used is reported back rather than inferred. A chip that
falls back to BAC because it offers nothing else is healthy; one that falls back
because our PACE attempt broke is a bug, and the protocol alone cannot tell the
two apart, so the outcome travels with the submission as a diagnostic.

### The chip's printed details are parsed, and its photo renders on Android

DG1, the data page as the chip stores it, is now parsed and shown on the
success screen, so the read confirms what it actually recovered instead of
asserting that something was read.

DG2 portraits encoded as JPEG 2000 now decode on Android, which has no
JPEG 2000 support of its own. Previously those chips produced a portrait the
platform could not render.

### `progressStyle`

The header's progress indicator is now configurable:

* `MyazaProgressStyle.steps` (default): numbered circles, one per step. When a
  flow has more steps than fit, they collapse to a moving window rather than
  shrinking past legibility.
* `MyazaProgressStyle.bar`: a single thin bar on the header's bottom edge.
  Quieter, and unaffected by step count, so it suits long flows.

Both convey the same fraction; the choice is how much room it takes. A published
workflow can carry the setting, and an unrecognised value falls back to `steps`
rather than throwing, a newer server adding a third style must not break an
older SDK. Mirrors the React Native SDK's `progressStyle`.

### Also

Document capture handling and the dropdown anchoring were reworked.

## 2.3.0

### The full business (KYB) application

The business flow previously stopped at the registry lookup. It now runs the
whole application section, each part appearing only when the resolved workflow
configures it:

* **Directors & owners**: name, role, ownership percentage, country and email
  per person, with `minEntries` gating Continue.
* **Supporting documents**: one upload slot per configured document type; every
  required slot must be filled before the step will pass.
* **Applicant verification**: the submitter declares their role, and can
  identify themselves as one of the people they just listed. Picking themselves
  links the two records, so one person is verified once rather than being both a
  key person and a separate applicant. Their own capture leg then runs as an
  ordinary individual verification.
* **Invite links**: where a director or owner needs their own check, the
  success screen hands back their invite links, shareable through the native
  share sheet.

### Contact verification and proof of address, rebuilt

The email/phone OTP steps were split into composable parts (channel picker,
entry, verified state) and gained a WhatsApp delivery channel alongside SMS.
Proof of address accepts a wider range of documents and states its own recency
window.

### Also

* An NFC scan illustration that animates the document against the phone, so the
  chip step stops looking like a hang.
* `PoweredBy` and brand-mark widgets, and a shared dashed-border painter.

## 2.2.0

### `country` is optional when you launch from a workflow

`MyazaKYCConfig.country` was `required` while its own documentation said a
`workflowId` mount could omit it, so the documented usage did not compile. A
workflow user had to invent a country purely to satisfy the constructor, then
watch the resolved flow overwrite it.

It is now optional. Passing one is unchanged; omitting it is only valid
alongside a `workflowId`, and `MyazaKYC.show` refuses to mount a config that
reaches it without a country from either source, reporting `onError` with a
stated reason rather than silently rendering an empty ID-type list.

Everything country-sensitive already read `effectiveCountry(config, state)`;
the remaining direct reads (business details, contact defaults, the business
verify payload) now go through it too.

> Existing code is unaffected: `country:` is still accepted exactly as before.
> The field's type widened from `String` to `String?`, so the rare caller that
> reads `config.country` back into a non-nullable `String` will need a `?? ''`
> or a null check.

## 2.1.0

### Android document capture rebuilt on native CameraX

The document step no longer drives the camera through the Flutter camera
plugin on Android. It now runs a single native CameraX session (preview,
frame analysis and still capture), which fixes the four problems the plugin
path had on devices like the Galaxy S24:

* **Faster to open**, and no longer re-initialises the camera between the front
  and back of a two-sided document, or on a retake.
* **Sharper preview.** The plugin needed a use-case combination many devices
  cannot serve, so CameraX quietly downgraded the streams.
* **Smooth capture.** A still no longer tears down the video recording and
  reconfigures the camera surface.
* **No rotation drift.** The preview no longer re-rotates itself off the
  accelerometer when the phone is held flat over a document.

iOS is unchanged; it keeps the plugin path, which was already stable.

### Chip reading is now our own implementation

The eMRTD reader no longer depends on the `dmrtd` package, whose licence does
not permit redistribution inside a commercial SDK. The Basic Access Control
handshake, secure messaging and file reading are implemented in the SDK and
checked against the worked example published in ICAO 9303 Part 11 Appendix D:
session keys, send-sequence counter and the protected command bytes all match
the standard exactly.

Reading adapts to the document rather than assuming a fixed chunk size: chips
disagree about how many bytes they will serve per read and about how to refuse,
so the reader backs off on a wrong-length error, adopts a length the chip names
for itself, keeps the data from a short read, and switches to extended reads for
files past 32 KB. Nothing about the submitted data changed.

**PACE support.** Chips that have retired Basic Access Control can now be read.
PACE uses the passport's printed details only to unlock a fresh random value and
then agrees new session keys each time, so recording a session no longer reveals
anything to someone who later photographs the page. Generic Mapping over
elliptic curves is implemented, with 3DES and AES at 128, 192 and 256 bits.

BAC is still tried first and PACE only when a chip refuses it. That is the
opposite of the standard's preference and deliberately so for this release: BAC
has read real documents here for a long time and PACE has read none, so in this
order PACE can only add documents that can be read, never take away one that
already worked. The order flips once PACE is confirmed on real passports.

Two variants are not implemented and fall back to BAC rather than failing:
Integrated Mapping, and PACE over finite-field Diffie-Hellman. Virtually all
issued passports offer the elliptic-curve variants.

### Full-screen document capture

The camera fills the screen instead of sitting in a fixed box, so the guide,
and therefore the document, occupies far more of the sensor. Controls moved
in-frame: a back button, the document being captured (flag + type), the live
framing hint, "upload a photo instead", and the shutter, with the torch beside
it.

### New

* **Torch**, on both platforms, for capturing documents in poor light.
* **Auto-capture now verifies the document.** It checks that the recognised
  text identifies the document you asked for, so it no longer fires at anything
  text-dense (a screen, a book, another ID). Passports additionally require the
  machine-readable zone in frame, which also means the chip step no longer has
  to scan the document a second time.
* **Chip-read progress on Android.** iOS gets a system NFC sheet from the OS;
  Android had nothing, so the SDK now shows an equivalent sheet with per-step
  detail, including that the security-data step is the long one.
* **Automatic chip retry.** The first read attempt routinely failed on Android
  and an immediate retry succeeded with the phone untouched; the reader now
  does that itself instead of asking the user to.

### Fixed

* Side videos that recorded correctly could be uploaded as zero bytes, when a
  late frame reconstructed the encoder over the finished file.
* The back button and side badge overlapped the status bar in the full-screen
  camera.
* The capture hint could sit behind the shutter button.

## 2.0.1

* **Sandbox and production now share one base URL** (`https://trust.myaza.app`).
  The environment is still derived solely from the API key prefix (`pk_test_…` →
  sandbox, `pk_live_…` → production); only the host the sandbox keys resolve to
  changed. No integration code changes are required.

## 2.0.0

First release on pub.dev, under the package's final name.

* **Package renamed** to `myaza_kyc_sdk_flutter` (import
  `package:myaza_kyc_sdk_flutter/myaza_kyc_sdk_flutter.dart`).
* **Environment is derived from the API key prefix**: the `environment` config
  field is gone. `pk_test_…` → sandbox (`sandbox.trust.myaza.app`),
  `pk_live_…` → production.
* **Flutter 3.27+ / Dart 3.6+** is now the minimum supported toolchain.
* Docs: added a Requirements section (iOS 13.0, Android minSdk 21, camera
  permission setup).

## 1.0.0

Initial public release of the Myaza KYC Flutter SDK: ID capture, document scan,
and on-device active liveness (Apple Vision on iOS, Google ML Kit on Android),
talking to the Myaza KYC API.

Robustness & UX:

* **Typed errors.** `onError` receives a `KYCError` with a stable `code`
  (`network_error`, `invalid_api_key`, `insufficient_credits`, `upload_failed`,
  `camera_permission_denied`, `feature_disabled`, `unknown`), identical to the
  React SDK.
* **Camera permission.** A denied camera shows a dedicated screen with an
  *Open Settings* action and reports `camera_permission_denied`; document
  capture keeps a gallery-upload fallback there.
* **Network resilience.** Uploads + verify retry transient failures
  (network / timeout / 5xx) with exponential backoff + jitter; `onError` fires
  only after retries are exhausted, with "retrying (n/3)…" feedback.
* **Multiple faces.** Liveness pauses ("Make sure only your face is visible")
  when more than one face is in frame and resumes automatically.
* **Lighting.** Live too-dark / too-bright detection during liveness, with
  guidance; auto-capture is discouraged until lighting is acceptable.
* **Voice guidance.** Spoken liveness instructions (TTS output, no microphone)
  via `VoiceGuidanceConfig`: toggle with `VoiceGuidanceConfig.off`, or set a
  voice `language` (e.g. `fr-FR`).
* **`allowDocumentUpload`.** Hide the device-gallery document option when set to
  `false` (still offered on the permission screen as an escape hatch).
