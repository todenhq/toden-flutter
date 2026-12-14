// Fixed texts built in lib/src/config (document names, capture hints, business and chip-reading wording).
//
// Not customisable: resolveText reads them as fixed defaults, and each other
// language takes their translation from its pack. Where the web SDK's catalogue
// (packages/sdk-react/src/i18n/groups) shows the same text, the key is its key.
//
// Literal English only, and no imports: tool/dump_english_texts.dart reads
// this map with plain `dart`, which cannot load Flutter. Where config keeps the
// same English as a public constant (read by callers and pinned by tests),
// test/config_texts_test.dart holds the two equal.

const Map<String, String> kConfigTexts = {
  // ── Document names (config/id_types.dart). Acronyms (BVN, NIN, vNIN,
  // SSNIT, CNI) are names, not words, and are not texts.
  'document.name.bvnPremium': 'BVN Premium',
  'document.name.bankVerificationNumber': 'Bank Verification Number (BVN)',
  'document.name.nationalIdentificationNumber': 'National Identification Number (NIN)',
  'document.name.taxIdentificationNumber': 'Tax Identification Number (Tax ID)',
  'document.name.voterIdEpic': 'Voter ID (EPIC)',
  'document.name.permanentAccountNumber': 'PAN (Permanent Account Number)',
  'document.name.taxId': 'Tax ID',
  'document.name.phoneNumber': 'Phone Number',
  'document.input.phoneNumber': 'Phone number',
  'document.name.ninPhoneNumber': 'NIN (phone number)',
  'document.name.ninSlip': 'NIN (Slip)',
  'document.name.internationalPassport': 'International Passport',
  'document.name.driversLicense': "Driver's Licence",
  'document.name.votersCard': "Voter's Card",
  'document.name.ghanaCard': 'Ghana Card',
  'document.name.passport': 'Passport',
  'document.name.nationalId': 'National ID',
  'document.name.residenceCard': 'Residence Card',
  // The sample document's name when the ID has none (config/document_specimen.dart).
  'document.specimen.document': 'Document',

  // ── The document camera's instructions (config/capture_hints.dart).
  // {document} is the ID's name.
  'uploadDocument.hint.searching': 'Point the camera at your {document}',
  'uploadDocument.hint.tooDark': 'Too dark. Move somewhere brighter',
  'uploadDocument.hint.wrongDocument': "That doesn't look like your {document}",
  'uploadDocument.hint.includeCodeStrip':
      'Include the code strip along the bottom of the page',
  'uploadDocument.hint.moveCloser': 'Move closer',
  'uploadDocument.hint.moveBackFit':
      'Move back a little. Fit the whole {document} in view',
  'uploadDocument.hint.centreDocument': 'Centre your {document} in the frame',
  'uploadDocument.hint.placeDocument': 'Place your ID inside the frame',
  'uploadDocument.hint.fitCorners':
      'Fit all four corners of your ID inside the frame',
  'uploadDocument.hint.spaceAround':
      'Move back a little so there is space around your ID',
  'uploadDocument.hint.turnOver':
      "That's still the front. Turn your {document} over",
  'uploadDocument.hint.holdStill': 'Hold still…',
  'uploadDocument.hint.gotIt': 'Got it',

  // ── The capture check (config/document_capture_check.dart). {country} and
  // {picked} are country names; {doc} is one of the uploadDocument.check.doc.*.
  'uploadDocument.check.wrongCountry':
      "This document isn't from {country}. Use a document issued in {country}, or change the country you picked.",
  'uploadDocument.check.notComplete':
      "We couldn't see the whole of your ID. Retake it with all four corners inside the frame and a little space around the edges.",
  'uploadDocument.check.blurry':
      'Your photo is blurry. Hold your ID still, in good light, and retake it so the writing is sharp.',
  'uploadDocument.check.noFace':
      "We couldn't see the face in the photo on the front of your ID. Retake it in good light, with the ID out of any plastic cover and no glare over the photo.",
  'uploadDocument.check.noBarcode':
      "We couldn't read the barcode on the back of your ID. Retake it with the ID out of any plastic cover, flat, filling the frame and with no glare over the barcode.",
  'uploadDocument.check.changeCountry': 'Change country',
  'uploadDocument.check.chooseCountry': 'Choose another country',
  'uploadDocument.check.youChose': 'You chose',
  'uploadDocument.check.seeOptions': 'See options',
  'uploadDocument.retakeFront': 'Retake front',
  'uploadDocument.retakeBack': 'Retake back',
  'uploadDocument.replaceFront': 'Replace front',
  'uploadDocument.replaceBack': 'Replace back',
  'uploadDocument.check.doc.passport': 'passport',
  'uploadDocument.check.doc.driversLicence': "driver's licence",
  'uploadDocument.check.doc.id': 'ID',
  'uploadDocument.check.issuedIn.unknownTitle':
      "This document isn't from {picked}",
  'uploadDocument.check.issuedIn.title': 'This {doc} is from {country}',
  'uploadDocument.check.issuedIn.picked': 'You chose {picked}.',
  'uploadDocument.check.issuedIn.switchBody':
      'Switch to {country} to continue with this {doc}.',
  'uploadDocument.check.issuedIn.notOffered':
      "{country} isn't offered in this verification. Use a document issued in {picked}.",
  'uploadDocument.check.issuedIn.useOrChoose':
      'Use a document issued in {picked}, or choose another country.',
  'uploadDocument.check.issuedIn.useOnly': 'Use a document issued in {picked}.',
  'uploadDocument.check.switchCountry': 'Switch to {country}',
  'uploadDocument.check.yourDoc': 'Your {doc}',
  'uploadDocument.check.scanFrom': 'Scan another document',
  'uploadDocument.check.uploadFrom': 'Upload another document',

  // ── The chip step's intro (config/nfc_intro.dart).
  'nfc.intro.title.passport': 'Your passport has a chip',
  'nfc.intro.title.card': 'Your card has a chip',
  'nfc.intro.description.passport':
      'Your phone can read it to confirm your passport is genuine. Here is how.',
  'nfc.intro.description.card':
      'Your phone can read it to confirm your card is genuine. Here is how.',
  'nfc.intro.scanPhotoPage': 'Scan the photo page',
  'nfc.intro.photoPageScanned': 'Photo page scanned',
  'nfc.intro.codeUnlocksChip': 'Its printed code unlocks the chip.',
  'nfc.intro.closePassport': 'Close your passport',
  'nfc.intro.layFlat': 'Lay it on a flat surface.',
  'nfc.intro.layCardFlat': 'Lay your card flat',
  'nfc.intro.flatSurface': 'On a table or another flat surface.',
  'nfc.intro.placeOnCover': 'Place your phone on the front cover',
  'nfc.intro.placeOnCard': 'Place your phone on the card',
  'nfc.intro.restIphone': 'Rest the top of your iPhone on it.',
  'nfc.intro.restAndroid': 'Rest the middle of the back of your phone on it.',
  'nfc.intro.restPhone': 'Rest the back of your phone on it.',
  'nfc.intro.holdStill': 'Hold still for a few seconds',
  'nfc.intro.tryBackCover': 'If nothing happens, try the back cover.',
  'nfc.intro.keepStill': 'Keep both still until the read finishes.',
  'nfc.intro.beforeLead': 'Before you start',
  'nfc.intro.beforeTap': 'Take off a thick phone case',

  // ── Business products, fields and roles (config/business.dart).
  'business.product.business': 'Business',
  'business.product.businessAddress': 'Business Address',
  'business.product.businessFilings': 'Company Filings',
  'business.product.businessTax': 'Business + Tax ID',
  'business.product.businessTaxid': 'Tax ID',
  'business.product.businessTin': 'TIN',
  'business.details.tinInputLabel': 'Tax Identification Number (TIN)',
  'business.registration.placeholderExample': 'e.g. {example}',
  'business.companyInfo.address.label': 'Registered address',
  'business.companyInfo.address.placeholder': 'e.g. 12 Marina Road, Lagos',
  'business.companyInfo.email.label': 'Business email',
  'business.companyInfo.email.placeholder': 'hello@company.com',
  'business.companyInfo.phone.label': 'Business phone',
  'business.companyInfo.website.label': 'Website',
  'business.companyInfo.website.placeholder': 'company.com',
  'business.companyInfo.dateOfIncorporation.label': 'Date of incorporation',
  'business.companyInfo.dateOfIncorporation.placeholder': 'YYYY-MM-DD',
  'business.companyInfo.taxId.label': 'Tax ID',
  'business.companyInfo.taxId.placeholder': 'e.g. 01234567-0001',
  'business.companyInfo.vatNumber.label': 'VAT number',
  'business.companyInfo.vatNumber.placeholder': 'e.g. NG123456789',
  'business.companyInfo.companyType.label': 'Company type',
  'business.companyInfo.companyType.placeholder':
      'e.g. Private Limited Company',
  'business.companyInfo.companyType.other': 'Other type',
  'business.companyInfo.natureOfBusiness.label': 'Nature of business',
  'business.companyInfo.natureOfBusiness.placeholder': 'What the company does',
  'keyPeople.role.director': 'Director',
  'keyPeople.role.beneficialOwner': 'Beneficial owner (UBO)',
  'keyPeople.role.signatory': 'Signatory',
  'keyPeople.role.shareholder': 'Shareholder',
  'business.applicant.role.authorizedRepresentative':
      'Authorized representative',
  'business.documents.type.incorporationCertificate':
      'Certificate of incorporation',
  'business.documents.type.memart':
      'Memorandum and articles / company constitution',
  'business.documents.type.proofOfAddress': 'Proof of business address',
  'business.documents.type.taxDocument':
      'Tax registration or clearance certificate',
  'business.documents.type.regulatoryLicense': 'Regulatory licence or permit',
  'business.documents.type.boardResolution': 'Board resolution',
  'business.documents.type.other': 'Other document',
  'business.documents.type.businessRegistration':
      'Business registration certificate',
  'business.documents.type.goodStandingCertificate':
      'Certificate of good standing',
  'business.documents.type.registryExtract':
      'Official company extract or profile from the registrar',
  'business.documents.type.annualReturn': 'Latest annual return',
  'business.documents.type.registerOfDirectors': 'Register of directors',
  'business.documents.type.shareholderRegister': 'Register of shareholders',
  'business.documents.type.shareCertificate': 'Share certificate',
  'business.documents.type.uboDeclaration': 'Beneficial ownership declaration',
  'business.documents.type.powerOfAttorney': 'Power of attorney',
  'business.documents.type.authorizationLetter': 'Letter of authorisation',
  'business.documents.type.financialStatements':
      'Financial statements or audited accounts',
  'business.search.refused':
      'Search by name is not available for this verification. Enter the registration number.',

  // ── Registration-number guidance (config/registration_hint.dart). The
  // Nigeria and South Africa tips keep this SDK's wording.
  'business.registration.placeholderNigeria': 'e.g. RC0000000',
  'business.registration.placeholderGeneric': 'Enter your registration number',
  'business.registration.tipTin':
      'Your tax identification number as issued by the tax authority, e.g. 01234567-0001.',
  'business.registration.tipNigeria':
      'Prefix your registration number with RC for private companies limited by '
          'shares, BN for business names, IT for incorporated trustees, LP for '
          'limited partnerships or LLP for limited liability partnerships, with no '
          'space or character between the prefix and the number, e.g. RC0000000.',
  'business.registration.errorNigeria':
      'Start with RC, BN, IT, LP or LLP followed by the number, no spaces, e.g. RC0000000.',
  'business.registration.tipGhana':
      'Your registration number from the Office of the Registrar of Companies: CS for a company, BN for a business name or PL for a public company, followed by the digits, e.g. CS043840225.',
  'business.registration.tipKenya':
      'Your registration number as it appears on your certificate of incorporation, e.g. PVT-JZUA6Z663.',
  'business.registration.tipSouthAfrica':
      'Your CIPC registration number is printed as 2011/333333/23 on your '
          'documents; enter it without the slashes, e.g. 201133333323.',
  'business.registration.tipGeneric':
      'Your official company registration number, exactly as issued by the business registry in {country}.',

  // ── Key people: the documents' people and the register's shareholders
  // (config/document_people.dart, config/ownership_pending.dart,
  // config/key_people_section_defs.dart).
  'keyPeople.hints.readingDocuments':
      'We are reading your company documents for the people they name. You can add people now, or they will be filled in when we finish.',
  'keyPeople.hints.fromDocumentsOne':
      'We filled in 1 person from your company documents. Check the details and add their email so we can send their verification link.',
  'keyPeople.hints.fromDocumentsMany':
      "We filled in {count} people from your company documents. Check the details and add each person's email so we can send their verification link.",
  'keyPeople.hints.keptFromRemovedOne':
      '1 person came from a document you removed. We kept them because you had changed their details. Check they still belong.',
  'keyPeople.hints.keptFromRemovedMany':
      '{count} people came from a document you removed. We kept them because you had changed their details. Check they still belong.',
  'keyPeople.card.documentRemoved':
      'From a document you removed. Check they belong.',
  'keyPeople.reading.title': 'Reading your company documents',
  'keyPeople.reading.description':
      "We're finding the people your documents name, so you only need to check them and add their emails.",
  'keyPeople.reading.stage1': 'Looking for the directors',
  'keyPeople.reading.stage2': 'Looking for the shareholders and their stakes',
  'keyPeople.reading.stage3': 'Checking the names belong to your company',
  'keyPeople.reading.slow':
      'Long documents take a little longer. If it runs on, the list opens in a moment and the people are added when we finish.',
  'keyPeople.reading.foundOne': 'Found 1 person',
  'keyPeople.reading.foundMany': 'Found {count} people',
  'keyPeople.hints.ownershipPending':
      'We are still getting the shareholders from the register. You can add them now, or they will be added when they arrive.',
  'keyPeople.await.ownershipPending':
      'Shareholders from the register are still on their way. Their invite links will appear here when they arrive.',
  'keyPeople.section.ubos.title': 'Beneficial owners',
  'keyPeople.section.ubos.description':
      'Individuals who own {threshold}% or more of the company.',
  'keyPeople.section.shareholders.title': 'Shareholders',
  'keyPeople.section.shareholders.description':
      'People or companies holding under {threshold}%.',
  'keyPeople.section.representatives.title': 'Directors & representatives',

  // ── Supporting documents' intro (config/supporting_documents.dart).
  'supportingDocuments.intro.required.all':
      'We need all {total} of these documents to continue. Upload one for each item below.',
  'supportingDocuments.intro.mixed':
      'We need {required} of these {total} documents to continue. Upload the ones marked Optional if you have them.',

  // ── Uploads (config/upload_limits.dart).
  'upload.limits.hint': 'PDF, JPG, PNG · PDF max 15 MB, images max 5 MB',
  'upload.limits.pdfTooLarge': 'PDF is too large (max 15 MB).',
  'upload.limits.imageTooLarge': 'Image is too large (max 5 MB).',

  // ── The photo camera (config/photo_mode.dart).
  'photo.uploadHint': 'Choose a photo instead of using the camera.',
  'photo.fitDocument': 'Fit the whole document in view',
  'address.photo.badge': 'Entrance photo',
  'photo.fitEntrance': 'Fit the door and the house number in the frame',
  'photo.permissionDenied':
      'Camera access is required to take this photo. Please allow camera access, or upload a photo instead.',
  'photo.permissionDeniedNoUpload':
      'Camera access is required to take this photo. Please allow camera access to continue.',
  'photo.taken': 'Got it. You can put the document down.',
  'photo.saving': 'Saving…',

  // ── The selfie: its check and its upload (config/selfie_capture_check.dart,
  // config/selfie_upload_wait.dart, config/liveness_attempts.dart).
  'presence.check.noFace':
      'We could not see your face clearly enough to match it. Take the selfie again, facing the camera in good light.',
  'presence.check.blurry':
      'Your selfie is blurry, so it may not match. Take it again, holding the phone steady until your face is sharp.',
  'presence.check.dark':
      'Your selfie is too dark, so it may not match. Take it again somewhere brighter, with the light on your face.',
  'presence.check.small':
      'Your face is too far from the camera, so it may not match. Take it again, holding the phone closer.',
  'presence.check.retake': 'Take it again',
  'presence.check.checking': 'Checking your selfie…',
  'presence.upload.failed':
      'Your selfie could not be sent. Check your connection and try again.',
  'presence.failed.attemptsLeft.one': '{count} attempt left.',
  'presence.failed.attemptsLeft.other': '{count} attempts left.',

  // ── Ending screens (config/result_copy.dart, config/session_cancelled.dart,
  // config/scope.dart, config/repeat_refusal.dart).
  'result.submitting.retrying':
      'Connection issue, retrying ({attempt}/{total}).',
  'result.faceCheck.error.title': 'Something went wrong',
  'result.faceCheck.error.description':
      "We couldn't complete your check. Please try again in a moment.",
  'general.sessionCancelled.title': 'This verification was cancelled',
  'general.sessionCancelled.description':
      'This verification was cancelled. Contact the organisation that sent it if you think this is a mistake.',
  'general.configError.unsupportedScope':
      'This verification is set up as a face check for a business, which is not supported. Contact the organisation that sent it.',
  'result.pendingTrack.received.stage': 'Done',
  'result.pendingTrack.received.title': 'Details received',
  'result.pendingTrack.received.caption':
      'We have everything we need from you.',
  'result.pendingTrack.checking.stage': 'Now',
  'result.pendingTrack.checking.title': 'Being checked',
  'result.pendingTrack.checking.caption': 'This can take a little while.',
  'result.pendingTrack.result.stage': 'Next',
  'result.pendingTrack.result.title': "You'll hear back",
  'result.pendingTrack.result.caption': "We'll let you know the result.",

  // ── Address (config/address_field_modes.dart, config/address_flow.dart).
  // Each field's name as listed mid-sentence in the nudge.
  'address.missingFields': 'This flow needs: {fields}.',
  'address.missingField.propertyName': 'building name',
  'address.missingField.propertyNumber': 'house or flat number',
  'address.missingField.street': 'street name',
  'address.missingField.unit': 'unit',
  'address.missingField.neighbourhood': 'neighbourhood',
  'address.missingField.city': 'city',
  'address.missingField.state': 'state',
  'address.missingField.postcode': 'area code',
  'address.line.pending': 'Finding the address…',
  'address.line.unavailable': 'No address found for this spot',

  // ── Region headers in the country pickers (config/regions.dart).
  'selectDocument.region.africa': 'Africa',
  'selectDocument.region.europe': 'Europe',
  'selectDocument.region.americas': 'Americas',
  'selectDocument.region.middleEast': 'Middle East',
  'selectDocument.region.asiaPacific': 'Asia & Pacific',
  'selectDocument.region.other': 'Other',
};
