// Fixed texts shown by the screens in lib/src/screens (outside the liveness screen and the address screens).
//
// Not customisable: resolveText reads them as fixed defaults, and each other
// language takes their translation from its pack. Where the web SDK's catalogue
// (packages/sdk-react/src/i18n/groups) shows the same text, the key is its key.

const Map<String, String> kScreenTexts = {
  // Submitted: the line for what a scoped workflow submitted, and the error view
  'result.success.description.address':
      "Your address verification has been submitted. You'll be notified of the result.",
  'result.success.description.faceCheck':
      "Your face check has been submitted. You'll be notified of the result.",
  'result.success.description.faceEnrolment':
      "Your face enrolment has been submitted. You'll be notified of the result.",
  'result.success.description.questionnaire':
      "Your answers have been submitted. You'll be notified of the result.",
  'result.success.description.contact':
      "Your contact verification has been submitted. You'll be notified of the result.",
  'general.error.unknown': 'Something went wrong. Please try again.',
  'result.error.title': 'Submission Failed',
  'result.error.title.creditsExhausted': 'Credits Exhausted',
  'result.error.title.authenticationFailed': 'Authentication Failed',
  'result.error.title.unavailable': 'Verification Unavailable',
  'uploadDocument.review.uploadFailed': 'Upload Failed',
  'result.error.title.connectionFailed': 'Connection Failed',
  'result.error.title.incomplete': 'Submission Incomplete',
  'result.error.whatHappened': 'What happened',
  'result.error.tryAgainButton': 'Try Again',
  'common.close': 'Close',
  'result.error.goBackButton': 'Go back',
  // Key people: cards, the person sheet, role chips
  'keyPeople.card.unnamedPerson': 'Unnamed person',
  'keyPeople.card.ownershipRequired': 'Ownership % required, tap to add',
  'keyPeople.card.emailRequired': 'Email required, tap to add',
  'keyPeople.card.incomplete': 'Incomplete, tap to finish',
  'keyPeople.card.ownership': '{pct}% ownership',
  'keyPeople.card.remove': 'Remove from this section',
  'keyPeople.sheet.editPerson': 'Edit person',
  'keyPeople.sheet.addAPerson': 'Add a person',
  'keyPeople.form.ownership.combinedError':
      'Combined ownership would be {total}%, over by {over}%.',
  'keyPeople.sheet.save': 'Save changes',
  'keyPeople.sheet.addPerson': 'Add person',
  'keyPeople.sheet.removePerson': 'Remove this person',
  'keyPeople.form.role.label': 'Role',
  'keyPeople.form.kind.label': 'Who is this?',
  'keyPeople.form.kind.person': 'A person',
  'keyPeople.form.kind.company': 'A company',
  // Key people: the person form
  'keyPeople.form.name.labelCompany': 'Company name',
  'keyPeople.form.name.labelPerson': 'Full name',
  'keyPeople.form.name.placeholderCompany': 'e.g. Acme Holdings Ltd',
  'keyPeople.form.name.placeholderPerson': 'e.g. Bola Owner',
  'keyPeople.form.name.errorCompany': 'Enter the registered company name.',
  'keyPeople.form.name.errorPerson': "Enter the person's full name.",
  'keyPeople.form.title.label': 'Position or title',
  'keyPeople.form.title.placeholder': 'e.g. CFO, Board Member',
  'keyPeople.form.ownership.label': 'Ownership %',
  'keyPeople.form.ownership.placeholder': 'e.g. 60',
  'keyPeople.form.ownership.errorRange': 'Enter a value between 0 and 100.',
  'keyPeople.form.ownership.uboHint':
      'At {threshold}% or more, this person counts as a beneficial owner.',
  'keyPeople.form.corporate.kyb':
      'A company is never a beneficial owner. This one will need its own KYB verification: it receives a link to a business application of its own, where the people who own it are identified.',
  'keyPeople.form.corporate.screening':
      'A company is never a beneficial owner. We check it against sanctions lists, and the people who own it are reviewed separately.',
  'keyPeople.form.ownership.required':
      'Required. The percentage decides who is a beneficial owner and must verify their identity.',
  'keyPeople.form.registrationNumber.label': 'Registration number',
  'keyPeople.form.registrationNumber.placeholder': 'e.g. RC123456',
  'keyPeople.form.country.label': 'Country',
  'keyPeople.form.country.hintCompany': '(where it is registered)',
  'keyPeople.form.country.hintPerson': '(where their ID was issued)',
  'keyPeople.form.email.label': 'Email',
  // Under an optional person's email, whose label carries the "Optional" pill.
  'keyPeople.form.email.hintPerson': 'Used to send their verification link.',
  'keyPeople.form.email.placeholder': 'name@company.com',
  'keyPeople.form.email.invalid': 'Enter a valid email address.',
  'keyPeople.form.email.requiredHint':
      'Required: this is how they receive their own verification link.',
  // Key people: a company's owners, totals, the step
  // The heading carries the "Optional" pill, so no "(optional)" (the web
  // SDK's words for the same keys).
  'keyPeople.form.owners.title': 'Who owns {company}?',
  'keyPeople.form.owners.titleUnnamed': 'Who owns this company?',
  'keyPeople.form.owners.description':
      'A company cannot verify an identity, so tell us the people behind it if you know them.',
  'keyPeople.form.owners.namePlaceholder': 'Full name',
  'keyPeople.form.owners.sharePlaceholder': 'Their share, e.g. 75',
  'keyPeople.form.owners.remove': 'Remove',
  'keyPeople.form.owners.add': 'Add an owner',
  'keyPeople.form.owners.addAnother': 'Add another',
  'keyPeople.totals.label': 'Total ownership listed',
  'keyPeople.totals.overError':
      "Together the percentages can't exceed 100%, so reduce them by {over}%.",
  'keyPeople.section.quickAdd': 'Quick add from people you already entered',
  'keyPeople.hints.minimumOne': 'List at least {count} person to continue.',
  'keyPeople.hints.minimumOneProgress':
      'List at least {count} person to continue ({added} of {count} added).',
  'keyPeople.hints.minimumMany': 'List at least {count} people to continue.',
  'keyPeople.hints.minimumManyProgress':
      'List at least {count} people to continue ({added} of {count} added).',
  'keyPeople.limit': 'You can list up to {count} people here.',
  // Key people: the UBO exemption
  'keyPeople.exemption.label':
      'UBOs cannot be identified due to public share structures, complex trusts or nominee arrangements.',
  'keyPeople.exemption.note':
      "We will record this with the application; a senior person is still identified through the applicant's own verification.",
  // Business details: the register check, search, picked card and fields
  'business.check.notFoundTitle':
      'We could not find this business on the register',
  'business.check.notFoundBody': 'Check the registration number and try again.',
  'business.check.registerGapTitle':
      'We could not find this business on the register',
  'business.check.registerGapBody':
      "You can still continue. Enter your company's details as they appear on its incorporation documents.",
  'business.check.limitTitle': 'We have stopped looking this up for now',
  'business.check.limitBody':
      'This application has searched the register several times. Check the registration number is right; your details will still be verified when you submit.',
  'business.check.unavailableTitle': 'The register is temporarily unavailable',
  'business.check.unavailableBody':
      'You can continue, and we will check it shortly.',
  'business.error.invalidEmail': 'Enter a valid email address.',
  'business.error.invalidWebsite':
      'Enter a valid website, for example company.com',
  // The pill beside an optional field's label (widgets/ui_field.dart
  // UiOptionalTag); the web SDK's key and words.
  'business.optional': 'Optional',
  'business.contactEmail.placeholder': 'admin@company.com',
  'business.details.productLabel': 'Verification type',
  'business.details.checking': 'Checking…',
  'business.documents.removeNamed': 'Remove {document}',
  'business.documents.uploadNamed': 'Upload {document}',
  'business.documents.row.doneLabel': '{title}. {detail}. {change}',
  'business.documents.row.nextLabel': '{next}: {title}. {detail}',
  'business.documents.drop.label': '{action}: {title}',
  'business.details.numberEntryTitle': 'Enter the registration number',
  'business.details.invalidTin':
      'Enter a valid tax identification number (tin).',
  'business.details.invalidRegistrationNumber':
      'Enter a valid registration number.',
  'business.details.namePlaceholder': 'Enter the registered business name',
  'business.details.pickedLabel': 'Business',
  'business.details.pickedNamePending':
      'We will confirm the name with the register',
  'business.details.change': 'Change',
  'business.search.regionLabel': 'State or region of registration',
  'business.search.regionHint':
      'Companies here are registered by state or region, not nationally. Choose the one your company was registered in so we check the right register.',
  'business.search.regionSheetTitle': 'State or region',
  'business.search.regionNotListed': "My state or region isn't listed",
  'business.search.regionFederalHint': 'Federally incorporated? Choose {name}.',
  'business.sandbox.verified': 'Verified',
  'business.sandbox.notFound': 'Not found',
  'business.sandbox.label': 'Test result',
  'business.sandbox.hint': 'Returned instead of calling the register.',
  'business.search.placeholder': 'Search by business name or registration number',
  'business.search.searching': 'Searching…',
  'business.search.button': 'Search',
  'business.search.noResults':
      'Nothing found under that name. Try a shorter version of it, or enter the details yourself.',
  'business.search.unavailableTitle': 'Search is unavailable',
  'business.search.unavailableBody':
      'We could not reach the company register just now. Try again, or enter the details yourself and we will check them when you submit.',
  'business.search.resultCount': '{count} results',
  'business.search.resultCountFiltered': '{shown} of {count} results',
  'business.search.filterLabel': 'Filter',
  'business.search.filterPlaceholder': 'Name or number',
  'business.search.noFilterMatch':
      'Nothing here matches "{filter}". Clear the filter to see all {count}.',
  'business.search.truncated':
      'Showing the first {count}. Add more of the name to narrow it down.',
  // Consent: the legal notice and the chip step
  'welcome.legal.providedByMyaza': 'Verification is processed by Toden.',
  'welcome.legal.providedFor': 'Verification is processed by Toden for {org}.',
  'welcome.legal':
      'By tapping Continue, you agree to the {terms} and {privacy}, and consent to your personal data being processed to verify your identity.',
  'welcome.legal.business':
      'By tapping Continue, you agree to the {terms} and {privacy}, and consent to your business and personal data being processed to verify your identity.',
  'welcome.legal.myaza':
      'By tapping Continue, you agree to Toden’s {terms} and {privacy}, and consent to your personal data being processed to verify your identity.',
  'welcome.legal.myaza.business':
      'By tapping Continue, you agree to Toden’s {terms} and {privacy}, and consent to your business and personal data being processed to verify your identity.',
  'welcome.legal.termsLink': 'End User Terms',
  'welcome.legal.privacyLink': 'Privacy Policy',
  'welcome.legal.faceAndRecording':
      'This includes facial recognition and recording this session.',
  'welcome.legal.recording': 'This includes recording this session.',
  'welcome.process.nfcChip': 'Scan your document’s security chip (NFC)',
  // Contact verification
  'contact.channel.sms': 'SMS',
  'contact.channel.whatsapp': 'WhatsApp',
  'contact.channel.smsHint': 'Text message',
  'contact.channel.whatsappHint': 'Needs WhatsApp',
  'contact.email.placeholder': 'you@example.com',
  'contact.code.expiresSoon': 'The code expires in 5 minutes.',
  'contact.code.otherChannel': "Didn't get it? Send by {channel} instead",
  'contact.recovery.title': 'Please verify again',
  'contact.email.recovery':
      'Your earlier confirmation has expired, so please verify your email once more. Everything else is saved, and we will submit again straight after.',
  'contact.phone.recovery':
      'Your earlier confirmation has expired, so please verify your number once more. Everything else is saved, and we will submit again straight after.',
  'contact.verified': '{destination} is verified.',
  'contact.verified.phone': 'Your phone number is verified.',
  'contact.verified.email': 'Your email is verified.',
  // Business applicant
  'business.applicant.ownership': '{pct}% ownership',
  'business.applicant.rolePlaceholder': 'Select your role',
  'business.applicant.roleSheetTitle': 'Your role',
  'business.applicant.nameLabel': 'Full name',
  'business.applicant.namePlaceholder': 'Enter your full name',
  // Chip reading (NFC) screen and the printed-code scan
  'nfc.screen.error.authFailed':
      "Couldn't unlock the chip with this document's details. Make sure you scanned the photo page of the same document.",
  'nfc.screen.error.tagLost':
      'The chip moved out of range. Hold the document still against the back of your phone.',
  'nfc.screen.error.generic': "Couldn't read the chip. Please try again.",
  'nfc.screen.scanPrompt':
      'Point your camera at the photo page of your document. We’ll read the printed code that unlocks its chip.',
  'nfc.screen.chipClosed':
      'We read your document’s details, but the chip didn’t open.',
  'nfc.screen.retry': 'Try the chip again',
  'nfc.screen.read.title': 'Chip read',
  'nfc.screen.read.detailsFromChip':
      'These details come from your {document}’s secure chip.',
  'nfc.screen.read.chipRead': 'The secure chip in your {document} was read.',
  'nfc.screen.read.scanAgain': 'Scan again',
  'nfc.screen.read.photoLabel': 'Photo from the document’s chip',
  'nfc.screen.read.missingSecurity':
      'The document’s security file could not be read, so the chip data cannot be fully verified. You can scan again or continue.',
  'nfc.mrz.lineUp':
      'Line up the two rows of letters and « symbols at the bottom of the photo page.',
  'nfc.mrz.readerUnavailable':
      'The text reader could not be set up on this device, so the printed code cannot be read. You can still continue without the chip.',
  'nfc.mrz.readerPreparing':
      'Getting the text reader ready. This only happens once.',
  'nfc.mrz.cameraUnavailable': 'Camera unavailable.',
  // ID type and number
  'selectDocument.idInput.placeholderGeneric': 'Enter your ID number',
  'selectDocument.idInput.placeholderDigits': 'Enter {digits}-digit {idLabel}',
  'selectDocument.idInput.placeholder': 'Enter your {idLabel}',
  'selectDocument.idType.empty':
      'No ID types are enabled for your organization. Contact your administrator to request access.',
  // Document capture and picking
  'uploadDocument.pick.photoUnreadable':
      'Could not read that photo. Please try another.',
  'uploadDocument.pick.fileUnreadable':
      'Could not read that file. Please try another.',
  'uploadDocument.pick.photoUnreadableCapture':
      'We could not read that photo. Please try another.',
  'uploadDocument.handover.title': 'Checking your {document}',
  'uploadDocument.handover.description': 'This only takes a moment.',
  // Once the check passed, with the tick: done, not still checking.
  'uploadDocument.handover.passedTitle': 'Your {document} looks good',
  'uploadDocument.handover.passedDescription': 'Your photos are uploaded and checked.',
  'uploadDocument.review.retrying':
      'Upload failed. Retrying ({attempt}/{total})…',
  'uploadDocument.camera.deniedDocument':
      'Camera access is required to photograph your document. Please allow camera access, or upload a photo instead.',
  'uploadDocument.frontPreview.nextBackSide': 'Next: Back Side',
  'uploadDocument.frontPreview.nextScanBack': 'Next: Scan Back',
  'uploadDocument.replace': 'Replace',
  'uploadDocument.review.uploadFailedAlert': 'Upload failed',
  'uploadDocument.tryAgain': 'Try Again',
  // Supporting documents and proof of address
  'uploadDocument.error.uploadRetry': 'Upload failed. Please try again.',
  'proofOfAddress.previewLabel': 'Preview {document}',
  'supportingDocuments.error.signatureEmpty': 'Please sign in the box first.',
  'supportingDocuments.error.signatureFailed':
      'Your signature could not be saved. Please check your connection and try again.',
  'supportingDocuments.signature.saved': 'Signed on screen',
  'supportingDocuments.signature.drawInstead': 'Sign on screen instead',
  'supportingDocuments.signature.padLabel': 'Sign here: {document}',
  'supportingDocuments.signature.hint': 'Sign here with your index finger',
  'supportingDocuments.signature.clear': 'Clear',
  'supportingDocuments.signature.saving': 'Saving…',
  'supportingDocuments.signature.save': 'Use this signature',
  'supportingDocuments.signature.uploadInstead':
      'Upload a photo of your signature instead',
  // Questionnaire: this SDK's own validation and placeholders (the questions are the org's)
  'questionnaire.error.required': 'This field is required.',
  'questionnaire.error.detailRequired': 'Tell us more about "{option}".',
  'questionnaire.error.invalidNumber': 'Enter a valid number.',
  'questionnaire.error.negativeAmount': 'Amount cannot be negative.',
  'questionnaire.error.min': 'Must be at least {min}.',
  'questionnaire.error.max': 'Must be at most {max}.',
  'questionnaire.detailPlaceholder': 'Tell us more about "{option}"',
  'questionnaire.textPlaceholder': 'Enter {label}',
  'questionnaire.currency': 'Currency',
  'questionnaire.selectPlaceholder': 'Select an option',
  'questionnaire.datePlaceholder': 'Select a date',
  // Background location ask (address presence)
  'address.background.ask.nothingMore': 'Nothing more to do',
  'address.background.ask.sooner': 'Done sooner',
  'address.background.ask.onlyAddress': 'Only this address',
  'address.background.ask.onlyAddressBody':
      'We only check whether your phone is at this address. We never see where else you go.',
  'address.background.ask.onlyAddressBody.business':
      'We only check whether your phone is at the premises. We never see where else you go.',
  'address.background.ask.openSettings': 'Open Settings',
  'keyPeople.form.ownership.sliderLabel': 'Ownership percentage',
};
