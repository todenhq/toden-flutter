// This SDK's own defaults for the customisable texts on the capture screens:
// the document, the chip and the selfie. Each is the wording the screen showed
// before the texts became customisable (an em dash rewritten as a full stop),
// so a workflow that sets nothing sees the same words. `{document}` is the
// picked ID's name.

const Map<String, String> kCaptureTextDefaults = {
  'uploadDocument.title.scanFront': 'Scan Front of Your {document}',
  // One-sided documents (a passport page, a one-sided card) are scanned.
  'uploadDocument.title.capture': 'Scan Your {document}',
  'uploadDocument.title.uploadFront': 'Upload Your {document}',
  'uploadDocument.title.upload': 'Upload Your {document}',
  'uploadDocument.title.frontCaptured': 'Front Side Captured',
  'uploadDocument.title.frontAdded': 'Front Side Added',
  'uploadDocument.title.scanBack': 'Scan Back Side',
  'uploadDocument.title.uploadBack': 'Upload Back Side',
  'uploadDocument.title.review': 'Review Your {document}',
  'uploadDocument.description.scanFront':
      'Photograph your {document}. Position it within the frame and hold steady.',
  'uploadDocument.description.capture': 'Place your {document} within the frame.',
  'uploadDocument.description.uploadFront': 'Choose a clear photo of your {document} from your device.',
  'uploadDocument.description.upload': 'Choose a clear photo of your {document} from your device.',
  'uploadDocument.description.frontCaptured': 'Looks good? Tap Next to flip the card and scan the back side.',
  'uploadDocument.description.frontAdded': 'Looks good? Tap Next to add a photo of the back.',
  'uploadDocument.description.scanBack': 'Now place the BACK of your {document} within the frame.',
  'uploadDocument.description.uploadBack': 'Now choose a clear photo of the back of your {document}.',
  'uploadDocument.description.reviewBoth': 'Tap Continue to upload and submit your document.',
  'uploadDocument.description.reviewBothAdded': 'Tap Continue to upload and submit your document.',
  'uploadDocument.description.review': 'Tap Continue to upload and submit your document.',
  'uploadDocument.camera.uploadInstead': 'Upload a photo instead',
  // The turn-over between the two sides of a card, in the camera's hint line
  // while the sample in the frame turns over.
  'uploadDocument.flipBanner': 'Good. Now flip your card over to scan the back.',
  'uploadDocument.upload.hint': 'A clear, well-lit photo from your device',
  'uploadDocument.upload.tapToChoose': 'Tap to choose a photo',
  'uploadDocument.upload.tip1': 'All four corners are in the photo',
  'uploadDocument.upload.tip2': 'No glare, shadows or blur',
  'uploadDocument.upload.tip3': 'Every word is easy to read',
  'uploadDocument.crop.title': 'Crop to ID Card',
  'uploadDocument.crop.description': 'Drag to reposition · handles to resize',
  'uploadDocument.crop.confirm': 'Use photo',
  'uploadDocument.crop.rotate': 'Rotate',
  'uploadDocument.review.tapToEnlarge': 'Tap a photo to see it larger.',
  'uploadDocument.check.title': 'Check your photos',
  'nfc.title': 'Scan {document} Chip',
  'nfc.description': 'Hold your {document} flat against the back of your phone until it’s read.',
  'nfc.waiting': 'Waiting for the chip',
  'nfc.skip': 'Continue without the chip',
  'presence.title': 'Face check',
  'presence.camera.description': 'Follow the on-screen instructions',
  'presence.position.placeFace': 'Position your face in the circle',
  'presence.challenge.nod': 'Nod your head',
  'presence.challenge.turn': 'Turn your head',
  'presence.challenge.blink': 'Blink your eyes',
  'presence.challenge.smile': 'Smile',
  'presence.challenge.hold': 'Hold still and look at the camera',
  'presence.review.title': 'Selfie Captured',
  'presence.review.description': 'Review your selfie before continuing.',
};
