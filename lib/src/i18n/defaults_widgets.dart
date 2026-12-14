// Fixed texts shown by the shared widgets in lib/src/widgets.
//
// Not customisable: resolveText reads them as fixed defaults, and each other
// language takes their translation from its pack. Where the web SDK's catalogue
// (packages/sdk-react/src/i18n/groups) shows the same text, the key is its key.

const Map<String, String> kWidgetTexts = {
  // Key people: the awaiting list on the KYB success screen.
  'keyPeople.await.group.ubos': 'UBOs',
  'keyPeople.await.group.directors': 'Directors',
  'keyPeople.await.group.signatories': 'Signatories',
  'keyPeople.await.group.shareholders': 'Shareholders',
  'keyPeople.await.group.representatives': 'Representatives',
  'keyPeople.await.group.other': 'Other people',
  'keyPeople.await.you': '(you)',
  'keyPeople.await.company': 'Company',
  'keyPeople.await.foundInDocuments': 'Found in your company documents',
  'keyPeople.await.roleFallback': 'Key person',
  'keyPeople.await.status.verified': 'Verified',
  'keyPeople.await.status.submitted': 'Submitted',
  'keyPeople.await.status.kycPending': 'KYC pending',
  'keyPeople.await.status.kybPending': 'KYB pending',
  'keyPeople.await.status.notNeeded': 'Not needed',
  'keyPeople.await.status.failed': 'Check failed',
  'keyPeople.await.copyShort': 'Copy link',
  'keyPeople.await.copied': 'Copied',
  'keyPeople.await.share': 'Share',
  'keyPeople.role.authorizedRepresentative': 'Authorised representative',
  // Key people: the sheet that hands over the page of links.
  'keyPeople.keepLinks.title': 'Keep a way back to these links',
  'keyPeople.keepLinks.note':
      "This screen will not be shown again. Your key people's links live on a web page made for you. Open it in your browser or copy the address somewhere safe, then check who has finished and share the links from there at any time.",
  'keyPeople.keepLinks.open': 'Open in my browser',
  'keyPeople.keepLinks.copied': 'Link copied',
  'keyPeople.keepLinks.copy': 'Copy the page link',
  'keyPeople.keepLinks.done': "I'm done here",
  // Camera permission refused.
  'camera.permission.title': 'Camera access needed',
  'camera.permission.openSettings': 'Open Settings',
  'camera.permission.tryAgain': 'Try Again',
  // Chip reading (the Android sheet and the read ring).
  'nfc.sheet.holdToPhone': 'Hold your document to the phone',
  'nfc.ring.keepStill': 'Keep still until this finishes.',
  'nfc.ring.reading': 'Reading the chip',
  'nfc.illustration.label': 'A phone held close to the chip in your document',
  // Sandbox banner (web keys; drawn in capitals).
  'general.sandboxBanner.sandbox': 'Sandbox',
  'general.sandboxBanner.sandboxNote': 'Test data only, no real checks run',
  'general.sandboxBanner.development': 'Development',
  'general.sandboxBanner.developmentNote':
      'Test environment, results are not live',
  // Shared bits.
  'general.spinner.loading': 'Loading',
  'address.presence.autoOn':
      'Automatic checks are on. Nothing else for you to do.',
  // The captured document's review.
  'uploadDocument.review.front': 'Front',
  'uploadDocument.review.back': 'Back',
  'uploadDocument.review.photoCaptured': 'Photo captured',
  'uploadDocument.review.photoAdded': 'Photo added',
  'uploadDocument.review.bothCaptured': 'Both sides captured',
  'uploadDocument.review.bothAdded': 'Both sides added',
  'uploadDocument.review.retakeFront': 'Retake front',
  'uploadDocument.review.retakeBack': 'Retake back',
  'uploadDocument.review.retakeSide': 'Retake {side}',
  // A tab whose side the capture check has doubts about, to a screen reader.
  'uploadDocument.review.sideProblem': '{side}, needs a new photo',
  // The document viewer, opened by tapping a captured document (the web
  // SDK's keys and wording; its close is common.close).
  'uploadDocument.sides.viewFront': 'View the front larger',
  'uploadDocument.sides.viewBack': 'View the back larger',
  'uploadDocument.viewer.viewNamed': 'View {document} larger',
  'uploadDocument.viewer.photoNamed': '{document}, enlarged',
  'uploadDocument.viewer.zoomIn': 'Zoom in',
  'uploadDocument.viewer.zoomOut': 'Zoom out',
  'uploadDocument.viewer.rotate': 'Rotate',
  'uploadDocument.viewer.rotateHint':
      'Turns the picture a quarter turn clockwise. The photo you send does not change.',
  'uploadDocument.viewer.fit': 'Fit',
  'uploadDocument.viewer.fitLabel': 'Fit to screen',
  'uploadDocument.viewer.sides': 'Side of the document',
  'uploadDocument.viewer.helpTouch':
      'Pinch or double-tap to zoom. Swipe down to close.',
  // Upload-only document side.
  'uploadDocument.upload.preparingLabel': 'Preparing your photo',
  'uploadDocument.upload.preparing': 'Preparing your photo…',
  'uploadDocument.upload.chooseFront': 'Choose a photo of the front',
  'uploadDocument.upload.chooseBack': 'Choose a photo of the back',
  'uploadDocument.upload.frontOf': 'Front of your {document}',
  'uploadDocument.upload.backOf': 'Back of your {document}',
  'uploadDocument.upload.errorTitle': "Couldn't use that photo",
  // Where a photo or file comes from.
  'uploadDocument.source.library': 'Photo Library',
  'uploadDocument.source.libraryCaption': 'Pick an existing photo',
  'uploadDocument.source.camera': 'Take Photo',
  'uploadDocument.source.cameraCaption': 'Use the camera',
  'uploadDocument.source.files': 'Choose a file',
  'uploadDocument.source.filesCaption': 'PDF or image from Files',
  'common.cancel': 'Cancel',
  'address.presence.reasonDone': 'Done.',
  // A required field's spoken name ends with it (widgets/ui_field.dart): the
  // label itself carries no marker.
  'general.field.required': 'Required',
  // The select field and its sheet.
  'general.select.placeholder': 'Select an option',
  'general.select.search': 'Search',
  'general.select.clearSearch': 'Clear search',
  'general.select.noMatches': 'No matches',
  // The map under an address pin.
  'address.map.zoomIn': 'Zoom in',
  'address.map.zoomOut': 'Zoom out',
  'address.map.dragLabel': 'Map. Drag to position the pin on your address.',
  'address.map.staticLabel': 'Map showing the pinned address.',
  // Country and dialling-code pickers (region headers are the web's keys).
  'contact.phone.search': 'Search country or code',
  'contact.phone.yourLocation': 'Your location',
  'general.countryPicker.search': 'Search country',
  'general.countryPicker.noMatches': 'No countries match your search.',
  'general.countryPicker.clear': 'Clear',
  'general.countryPicker.selected': 'Selected',
  'general.countryPicker.placeholder': 'Select a country',
  // The full-screen document camera.
  'uploadDocument.pill.passport': 'Passport',
  'uploadDocument.pill.frontLabel': '{document}, front of the document',
  'uploadDocument.pill.backLabel': '{document}, back of the document',
  'uploadDocument.hint.documentFallback': 'document',
  'uploadDocument.camera.frontCaptured': 'Front captured',
  'uploadDocument.camera.backCaptured': 'Back captured',
  'uploadDocument.camera.goBack': 'Go back',
  // The document camera's "Select camera" button and sheet
  // (widgets/camera_chooser.dart, config/camera_choice.dart).
  'general.camera.switch': 'Switch camera',
  'general.camera.select': 'Select camera',
  'general.camera.inUse': 'In use',
  'general.camera.back': 'Back camera',
  'general.camera.backUltraWide': 'Back ultra wide camera',
  'general.camera.backTelephoto': 'Back telephoto camera',
  // The combined back cameras: the iPhone's (services/combined_cameras.dart)
  // and Android's logical cameras (services/native_document_camera.dart).
  'general.camera.backQuad': 'Back quad camera',
  'general.camera.backTriple': 'Back triple camera',
  'general.camera.backDualWide': 'Back dual wide camera',
  'general.camera.backDual': 'Back dual camera',
  'general.camera.front': 'Front camera',
  'general.camera.external': 'External camera',
  'general.camera.numberedKind': '{camera} {n}',
  'uploadDocument.camera.uploadCaption': 'Upload',
  'uploadDocument.camera.uploadHint':
      'Choose a photo of your document instead of using the camera.',
  'uploadDocument.photo.uploadHint':
      'Choose a photo instead of using the camera.',
  'uploadDocument.camera.torchCaptionOff': 'Light',
  'uploadDocument.camera.torchCaptionOn': 'Light on',
  'uploadDocument.camera.torchOn': 'Turn on the torch',
  'uploadDocument.camera.torchOff': 'Turn off the torch',
  'uploadDocument.camera.capture': 'Capture photo',
  'uploadDocument.camera.captureBlocked': 'Capture photo. {reason}',
  'uploadDocument.camera.unavailable': 'Camera unavailable',
  // The flow's progress, read out.
  'general.progress.step': 'Step {step} of {count}',
  'general.progress.value': '{step} of {count}',
  // The signature pad.
  'supportingDocuments.signature.shrink': 'Collapse',
  'supportingDocuments.signature.expand': 'Expand',
  'supportingDocuments.signature.shrinkLabel': 'Collapse the signature box',
  'supportingDocuments.signature.expandLabel': 'Expand the signature box',
  'general.alert.dismiss': 'Dismiss',
  'supportingDocuments.signature.preview': 'Your signature',
  'supportingDocuments.signature.redo': 'Edit',
  'supportingDocuments.signature.editLabel': 'Edit {document}',
  'supportingDocuments.signature.removeLabel': 'Remove {document}',
  // The cropper.
  'uploadDocument.crop.fitTitle': 'Fit your ID in the frame',
  'uploadDocument.crop.fitTitleNamed': 'Fit your {document} in the frame',
  'uploadDocument.crop.help': 'Drag the corners to the edges of your ID',
  'uploadDocument.crop.rotateHint': 'Turns the photo a quarter turn clockwise.',
  // The code countdown (the web's keys).
  'general.codeExpiry.countdown': 'The code expires in {time}',
  'general.codeExpiry.expired': 'The code has expired. Request a new one.',
  // The details read before and after the chip.
  'nfc.summary.name': 'Name',
  'nfc.summary.nameOnChip': 'Name on the chip',
  'nfc.summary.documentNumber': 'Document number',
  // The footer's attribution.
  'general.attribution.label': 'Protected by',
  'general.attribution.logo': 'Organisation logo',
  'general.attribution.namedLogo': '{name} logo',
  // The selfie review's soft notice.
  'presence.selfieSoft.title': 'This photo looks blurry',
  'presence.selfieSoft.message':
      'For the best chance of a match, retake it holding the phone steady until your face is sharp.',
  // The workflow gate (before the flow mounts).
  'general.workflowGate.title': 'Verification unavailable',
  'general.workflowGate.failed':
      'This verification workflow could not be loaded.',
  'general.workflowGate.failedContactSupport':
      'This verification workflow could not be loaded. Please contact support.',
  // The blocking error screen (the web's keys; session texts live in defaults_config.dart).
  'general.configError.title': 'Unable to start verification',
  'general.configError.description':
      'Unable to start verification. Please try again.',
  'general.datePicker.title': 'Pick a date',
  // The sheet header's lines (widgets/flow_step_meta.dart).
  'uploadDocument.stepTitle': 'Capture Document',
  'uploadDocument.documentFallback': 'Document',
  'selectDocument.idInput.titleGeneric': 'Enter your ID number',
  'selectDocument.idInput.title': 'Enter your {idLabel}',
  'contact.phone.intro':
      "We'll send a one-time code by {channel}.",
  'contact.phone.introNoChannel':
      "We'll send a one-time code.",
  'contact.phone.introNoChannel.business':
      "We'll send a one-time code.",
  'contact.email.codeSent':
      'Enter the {codeLength}-digit code we sent to {destination}.',
  'contact.email.codeSentAlphanumeric':
      'Enter the {codeLength}-character code we sent to {destination}.',
  'contact.phone.codeSent':
      'Enter the {codeLength}-digit code we sent to {destination} by {channel}.',
  'contact.phone.codeSentAlphanumeric':
      'Enter the {codeLength}-character code we sent to {destination} by {channel}.',
  'contact.phone.codeSentNoChannel':
      'Enter the {codeLength}-digit code we sent to {destination}.',
  'contact.phone.codeSentNoChannelAlphanumeric':
      'Enter the {codeLength}-character code we sent to {destination}.',
  // Several IDs in one flow.
  'selectDocument.multiId.slot': 'ID {number}',
  'selectDocument.multiId.progress': 'ID {number} of {count}',
  // "Use a sample document", Sandbox only (widgets/sample_document_action.dart).
  // The samples' own names come from the server.
  'uploadDocument.sample.use': 'Use a sample document',
  'uploadDocument.sample.pickerTitle': 'Choose a sample document',
  'uploadDocument.sample.pickerBody':
      'Made-up test documents for Sandbox. Nothing is uploaded from your device.',
  'uploadDocument.sample.failed':
      'The sample could not be loaded. Try again, or capture a document instead.',
};
