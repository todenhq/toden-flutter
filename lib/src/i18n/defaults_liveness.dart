// Fixed texts of the selfie and liveness step (lib/src/screens/liveness_screen.dart and lib/src/liveness).
//
// Not customisable: resolveText reads them as fixed defaults, and each other
// language takes their translation from its pack. Where the web SDK's catalogue
// (packages/sdk-react/src/i18n/groups) shows the same text, the key is its key.

const Map<String, String> kLivenessTexts = {
  // The guidance and instruction lines the liveness notifier sets in English.
  // The screen and the voice swap each for its key at display (and speech)
  // time (liveness_types.dart kPresenceInstructionKeys).
  'presence.position.moveAway': 'Move further away',
  'presence.position.centerFace': 'Centre your face',
  'presence.position.multipleFaces': 'Make sure only your face is visible',
  'presence.lighting.tooDark': 'Move to a brighter area',
  'presence.lighting.tooBright': 'Too bright. Reduce the glare',
  'presence.lighting.flashRetry': 'Move away from bright light and hold still',
  'presence.challenge.flash': 'Hold still. The screen will flash briefly',
  'presence.challenge.passed': 'Good.',
  'presence.capture.holdStill': 'Hold still…',
  'presence.capture.complete': 'Capture complete',
  'presence.capture.retake': 'Hold still, taking that again',
  'presence.failed.timeout': "Time's up. Please try again.",
  'presence.failed.startOver': "Let's start over. Please stay in frame.",
  'presence.failed.flashUnconfirmed':
      "We couldn't confirm the check. Let's try again.",

  // The camera: status over the window, its notices and the full-screen chrome
  'presence.camera.noFace': 'No face detected',
  'presence.challenge.wrongGesture': 'Wrong gesture',
  'presence.lighting.brightNotice':
      'Too bright. Reduce glare or move away from direct light for better detection.',
  'presence.lighting.darkNotice':
      'It looks dark here. Move to a brighter area or near a light source for better detection.',
  'presence.camera.settingUp': 'Setting up…',
  'presence.camera.loading': 'Loading…',
  'presence.camera.gettingReady': 'Getting the camera ready…',
  'presence.camera.stepCount': 'Step {step} of {total}',
  'presence.camera.secure': 'Your selfie is sent over a secure connection',
  'presence.camera.backLabel': 'Back',
  // The camera shows no colour (liveness/camera_colour.dart): said before the
  // liveness starts and in the document camera. kNoColourLine is its English.
  'general.camera.noColour':
      'Your camera is showing a black and white picture. Turn on a light, or switch to another camera.',
  'presence.capture.taken': 'Selfie taken',
  'presence.failed.timeoutRetry': "Time's up. Let's try again.",
  'presence.tryAgainButton': 'Try Again',

  // The camera or the face model could not start
  'presence.camera.unavailableTitle': 'Camera unavailable',
  'presence.permissionDenied.bodyDevice':
      'Camera access is required for the liveness check. Please allow camera access and try again.',
  'presence.faceModel.unavailableTitle': 'Face check unavailable',
  'presence.faceModel.unavailableDescription':
      "Face verification couldn't start on this device. Check your connection and try again, or use a different device.",

  // The selfie review, and the check while it is sent
  'presence.review.captured': 'Selfie captured',
  'presence.review.saving': 'Saving your selfie…',
  'presence.review.retrying': 'Upload failed. Retrying ({attempt}/{total})…',
  'presence.upload.failedTitle': 'Upload failed',
  'presence.review.doneTitle': 'Selfie already taken',
  'presence.review.doneDescription':
      'You have completed this step. There is nothing more to do here.',
  'presence.review.doneLabel':
      'Selfie already taken. You have completed this step. There is nothing more to do here.',
  'presence.check.handoverTitle': 'Checking your selfie',
  'presence.check.handoverDescription': 'This only takes a moment.',
  // Once the check passed, with the tick: done, not still checking.
  'presence.check.passedTitle': 'Your selfie looks good',
  'presence.check.passedDescription': 'Your selfie is uploaded and checked.',
};
