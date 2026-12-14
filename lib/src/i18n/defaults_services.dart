// Fixed texts built in lib/src/services, providers, nfc, presence and utils (error messages shown on screen, chip-reading stages, validation).
//
// Not customisable: resolveText reads them as fixed defaults, and each other
// language takes their translation from its pack. Where the web SDK's catalogue
// (packages/sdk-react/src/i18n/groups) shows the same text, the key is its key.

const Map<String, String> kServiceTexts = {
  // The chip read's steps, on the page and the Android sheet
  // (services/nfc_reader.dart). The waiting step reads `nfc.waiting`.
  'nfc.stage.reposition': 'Place the document again',
  'nfc.stage.unlocking': 'Unlocking the chip',
  'nfc.stage.readingData': 'Reading document details',
  'nfc.stage.readingSecurity': 'Reading security data',
  'nfc.stage.readingPhoto': 'Reading photo',
  'nfc.stage.done': 'Chip read complete',
  'nfc.stage.waiting.detail':
      'Hold the top edge of your document flat against the back of your phone.',
  'nfc.stage.reposition.detail':
      'Lift your document away from the phone, then place it back against the top edge.',
  'nfc.stage.unlocking.detail':
      'Opening a secure session using the code printed on your photo page.',
  'nfc.stage.readingData.detail': 'Copying the details stored on the chip.',
  'nfc.stage.readingSecurity.detail':
      'Downloading the chip’s digital signature. This is the largest part and takes the longest. Keep holding.',
  'nfc.stage.readingPhoto.detail': 'Copying the photo stored on the chip.',
  'nfc.stage.done.detail': 'Everything was read successfully.',

  // The iOS system sheet's lines during a chip read (services/nfc_reader.dart).
  'nfc.sheet.waiting.passport':
      'Hold the top of your phone flat against your passport',
  'nfc.sheet.waiting.card':
      'Hold the top of your phone flat against your ID card',
  'nfc.sheet.reposition':
      'Lift your document away, then place it back against your phone',
  'nfc.sheet.unlocking': 'Chip found. Unlocking it…',
  'nfc.sheet.readingData': 'Reading your details…',
  'nfc.sheet.readingSecurity': 'Checking the security data. Keep holding…',
  'nfc.sheet.readingPhoto': 'Reading your photo. Keep holding…',
  'nfc.sheet.progress': '{percent}% done',
  'nfc.sheet.finishing':
      'Almost done. Keep your document against your phone to finish',
  'nfc.sheet.done': 'Chip read',
  'nfc.sheet.failed': 'Chip read failed',

  // The errors a submission or upload can end on, shown on screen and handed
  // to the app's onError (services/verification_error_mapper.dart). The keys
  // are the web SDK's (general-errors.ts); the wording is this SDK's own.
  // `general.error.unknown` is held with the screens' texts.
  'general.error.workflowNotFound':
      'This verification workflow is unavailable. It may have been unpublished. Please try again later.',
  'general.error.workflowSubjectMismatch':
      'This workflow cannot accept a business submission. Contact the organization that sent you here.',
  'general.error.entityTypeMismatch':
      'This verification is set up for a different kind of record. Contact the organisation that sent it.',
  'general.error.businessVerificationsDisabled':
      'Business verification is not enabled for this organization. Contact your administrator to request access.',
  'general.error.countryMismatch':
      "The submitted country doesn't match this workflow's configuration. Please try again.",
  'general.error.productUnsupported':
      'The selected verification product is not offered by this workflow. Please try again.',
  'general.error.registrationNameRequired':
      'Please enter the registered business name to continue.',
  'general.error.onlyTestIdsAllowed':
      'Sandbox mode accepts only published test registration numbers (e.g. RC0000001 or RC0000002).',
  'general.error.pricingNotConfigured':
      'Verification pricing has not been configured for this organization. Please contact support.',
  'general.error.missingCompanyInfo':
      'Some required company details are missing. Please go back and complete them.',
  'general.error.keyPeopleRequired':
      'Please go back and list the required directors/owners to continue.',
  'general.error.insufficientCredits':
      'Organization credits exhausted. Contact your administrator.',
  'general.error.invalidApiKey': 'Invalid or revoked API key.',
  'general.error.idTypeNotAllowed':
      "This ID type isn't enabled for your organization. Contact your administrator to request access.",
  'general.error.documentVerificationDisabled':
      'Document verification is currently disabled for your organization.',
  'general.error.govDbCheckDisabled':
      'Government database verification is currently disabled for your organization.',
  'general.error.featureDisabled':
      'This verification feature is currently disabled for your organization.',
  'general.error.invalidState': 'Something is missing. Please try again.',
  'general.error.uploadFailed': 'A file failed to upload. Please try again.',
  // services/upload_refusal.dart: an uploaded PDF that needs a password to open.
  'general.error.pdfPasswordProtected':
      'This PDF is locked with a password. Upload a copy without the password, or a photo or screenshot of the page.',
  'general.error.network': 'Connection failed. Please try again.',
  'general.error.unreachable':
      "Couldn't reach the server. Check your connection and try again.",
  'general.error.server':
      'A server error occurred. Please try again in a moment.',

  // A failed contact code send or check (services/contact_errors.dart). The
  // keys are the web SDK's (contact-code.ts).
  'contact.error.corporateEmailRequired':
      'Use your work email address. Personal email services such as Gmail are not accepted here.',
  'contact.error.invalidDestination':
      'That does not look valid. Please check and try again.',
  'contact.error.rateLimited':
      "We can't send a code right now. Please wait a moment and try again.",
  'contact.error.sendFailed': 'We could not send the code. Please try again.',
  'contact.error.network':
      'Network error. Check your connection and try again.',
  'contact.error.generic': 'Something went wrong. Please try again.',
  'contact.error.tooManyAttempts':
      'Too many incorrect attempts. Request a new code.',
  'contact.error.invalidCode': 'That code is not correct. Please try again.',
  'contact.error.codeExpired': 'This code has expired. Request a new one.',
  'contact.error.codeInvalid':
      'This code is no longer valid. Request a new one.',

  // Why the phone's location could not be taken (services/location_failure.dart).
  // The keys are the web SDK's (address-search.ts).
  'address.location.denied':
      "Location access is blocked for this app. Allow it in your phone's Settings, then try again, or place the pin yourself.",
  'address.location.unavailable':
      'Your phone could not work out where it is right now. Check that location is switched on, then try again, or place the pin yourself.',
  'address.location.timeout':
      'Finding your location took too long. Try again, or place the pin yourself.',
  'address.location.unsupported':
      'This device cannot share its location. Place the pin yourself.',

  // What is wrong with a typed ID number (services/validators.dart).
  'idNumber.error.bvnRequired': 'BVN is required',
  'idNumber.error.bvnFormat': 'BVN must be exactly 11 digits',
  'idNumber.error.ninRequired': 'NIN is required',
  'idNumber.error.ninFormat': 'NIN must be exactly 11 digits',
  'idNumber.error.vninRequired': 'vNIN is required',
  'idNumber.error.vninFormat':
      'vNIN must be exactly 16 alphanumeric characters',
  'idNumber.error.phoneRequired': 'Phone number is required',
  'idNumber.error.phoneDigits': 'Phone number must contain only digits',
  'idNumber.error.ngPhoneFormat':
      'Enter a Nigerian mobile number, for example 08031234567',
  'idNumber.error.passportRequired': 'Passport number is required',
  'idNumber.error.ngPassportFormat':
      'Passport number must be a letter followed by 8 digits (e.g. A12345678)',
  'idNumber.error.driversLicenseRequired':
      "Driver's Licence number is required",
  'idNumber.error.ngDriversLicenseFormat':
      "Enter a valid Driver's Licence number (e.g. FKJ-B123456A)",
  'idNumber.error.votersCardRequired': "Voter's Card number is required",
  'idNumber.error.ngPvcFormat':
      "Voter's Card number must be 19 alphanumeric characters",
  'idNumber.error.ghanaCardRequired': 'Ghana Card number is required',
  'idNumber.error.ghanaCardFormat':
      'Ghana Card must be in the format GHA-123456789-0',
  'idNumber.error.ghVotersFormat':
      "Voter's Card number must be exactly 10 digits",
  'idNumber.error.ghDriversLicenseFormat':
      "Driver's Licence must be 8–12 alphanumeric characters",
  'idNumber.error.ssnitRequired': 'SSNIT number is required',
  'idNumber.error.ssnitFormat':
      'Enter a valid SSNIT number (e.g. C0123456789012)',
  'idNumber.error.ghPassportFormat':
      'Ghana Passport must start with G followed by 7 digits (e.g. G0123456)',
  'idNumber.error.nationalIdRequired': 'National ID number is required',
  'idNumber.error.keNationalIdFormat': 'Kenya National ID must be 1–8 digits',
  'idNumber.error.kePassportFormat':
      'Kenya Passport must be a letter followed by 7 digits (e.g. A1234567)',
  'idNumber.error.zaNationalIdFormat':
      'South African National ID must be exactly 13 digits',
  'idNumber.error.zaNationalIdDate':
      'National ID number contains an invalid date of birth',
  'idNumber.error.cniRequired': 'CNI number is required',
  'idNumber.error.cniFormat': 'CNI number must be 9–11 alphanumeric characters',
  'idNumber.error.residenceCardRequired': 'Residence Card number is required',
  'idNumber.error.residenceCardFormat':
      'Residence Card number must be 9–13 alphanumeric characters',
  'idNumber.error.required': 'ID number is required',

  // Loading the flow's settings failed (providers/verification_provider.dart).
  'general.error.config.invalidApiKey':
      'Invalid API key. Please check the API key configured in the SDK.',
  'general.error.config.forbidden':
      'This API key is not permitted to use the verification SDK.',
  'general.error.config.server':
      'A server error occurred while loading verification settings. Please try again.',

  // The SDK caught its own gap before submitting (providers/verification_provider.dart).
  'general.error.noRegistrationNumber': 'No registration number provided',
  'general.error.noIdType': 'No ID type selected',
  'general.error.noIdNumber': 'No ID number provided',
  'general.error.invalidIdNumber': 'Invalid ID number',
  'general.error.sessionUnavailable':
      'We could not start your verification. Check your connection and try again.',

  // The camera could not start or capture (providers/camera_provider.dart).
  'camera.error.noCamera': 'No camera available on this device.',
  'camera.error.permission':
      'Camera access is required. Please allow camera access to continue.',
  'camera.error.initFailed': 'Camera initialisation failed',
  'camera.error.initFailedDetail': 'Camera initialisation failed: {detail}',
  'camera.error.recordStart': 'Video recording failed to start',
  'camera.error.recordStop': 'Video recording failed to stop',
  'camera.error.captureFailed': 'Capture failed',

  // The ask for background location checks (presence/presence_background_*.dart).
  // The options to tap name the phone's own prompt.
  'presence.background.allow.willAsk': 'Next, your phone will ask. Tap:',
  'presence.background.allow.iosTwice':
      'Your phone will ask twice. First tap “Allow While Using App”, then:',
  'presence.background.allow.iosAlways': 'Change to Always Allow',
  'presence.background.allow.allow': 'Allow',
  'presence.background.allow.android10Twice':
      'Your phone will ask twice. First tap “Allow only while using the app”, then:',
  'presence.background.allow.allTheTime': 'Allow all the time',
  'presence.background.allow.settings':
      'Next, your phone opens its location settings. Choose:',
  'presence.background.allow.settingsAfterFirst':
      'First tap “While using the app”. Your phone then opens its location settings. Choose:',
  'presence.background.allow.didNotAsk':
      'If your phone didn’t ask, open Settings and set Location to:',
  'presence.background.allow.always': 'Always',
  'presence.background.effort.home.evening':
      'Otherwise, open the app at home on {count} evening.',
  'presence.background.effort.home.evenings':
      'Otherwise, open the app at home on {count} different evenings.',
  'presence.background.effort.home.day':
      'Otherwise, open the app at home on {count} day.',
  'presence.background.effort.home.days':
      'Otherwise, open the app at home on {count} different days.',
  'presence.background.effort.premises.evening':
      'Otherwise, open the app at the premises on {count} evening.',
  'presence.background.effort.premises.evenings':
      'Otherwise, open the app at the premises on {count} different evenings.',
  'presence.background.effort.premises.day':
      'Otherwise, open the app at the premises on {count} day.',
  'presence.background.effort.premises.days':
      'Otherwise, open the app at the premises on {count} different days.',
  'presence.background.within.day': 'Usually confirmed within {days} day.',
  'presence.background.within.days': 'Usually confirmed within {days} days.',
  'presence.background.finish.home.evening':
      'Open the app at home on {count} evening to finish, or continue with automatic checks.',
  'presence.background.finish.home.evenings':
      'Open the app at home on {count} evenings to finish, or continue with automatic checks.',
  'presence.background.finish.home.day':
      'Open the app at home on {count} day to finish, or continue with automatic checks.',
  'presence.background.finish.home.days':
      'Open the app at home on {count} days to finish, or continue with automatic checks.',
  'presence.background.finish.premises.evening':
      'Open the app at the premises on {count} evening to finish, or continue with automatic checks.',
  'presence.background.finish.premises.evenings':
      'Open the app at the premises on {count} evenings to finish, or continue with automatic checks.',
  'presence.background.finish.premises.day':
      'Open the app at the premises on {count} day to finish, or continue with automatic checks.',
  'presence.background.finish.premises.days':
      'Open the app at the premises on {count} days to finish, or continue with automatic checks.',

  // A request that never got an answer (services/api_service.dart).
  'general.error.timeout':
      'The request timed out. Please check your connection.',
  'general.error.cannotConnect': 'Unable to connect to the server.',
};
