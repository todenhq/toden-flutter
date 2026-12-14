// ─── Photo mode: the full-screen document camera's look without the scan ────
//
// The decisions the in-SDK "take a photo" camera (screens/photo_camera.dart)
// makes, kept free of widgets so they can be tested on their own. Photo mode
// has no auto-capture, no corner, framing or text gate and no live
// instruction: the shutter is always enabled and takes the photo as it is.
//
// Mirrors the React Native SDK's components/viewfinder/photoMode.ts.

import 'dart:typed_data' show Uint8List;

import 'package:flutter/foundation.dart' show TargetPlatform;

/// Photo mode's own words, in English. Shown through their text keys
/// ([PhotoCopyKeys]), so they read in the flow's language.
abstract final class PhotoCopy {
  /// The upload button's screen-reader hint: the photo may not be of a
  /// document.
  static const String uploadHint =
      'Choose a photo instead of using the camera.';

  /// The instruction for a document photo.
  static const String fitDocument = 'Fit the whole document in view';

  /// The entrance photo's title and instruction.
  static const String entranceTitle = 'Entrance photo';
  static const String fitEntrance =
      'Fit the door and the house number in the frame';

  /// Shown when the camera permission was refused.
  static const String permissionDenied =
      'Camera access is required to take this photo. Please allow camera access, or upload a photo instead.';
  static const String permissionDeniedNoUpload =
      'Camera access is required to take this photo. Please allow camera access to continue.';

  /// Over the frozen photo, once the camera has the picture.
  static const String taken = 'Got it. You can put the document down.';

  /// On the step's Continue while the photo is saved behind its preview.
  static const String saving = 'Saving…';
}

/// The text keys of [PhotoCopy] (i18n/defaults_config.dart).
abstract final class PhotoCopyKeys {
  static const String uploadHint = 'photo.uploadHint';
  static const String fitDocument = 'photo.fitDocument';
  static const String entranceTitle = 'address.photo.badge';
  static const String fitEntrance = 'photo.fitEntrance';
  static const String permissionDenied = 'photo.permissionDenied';
  static const String permissionDeniedNoUpload =
      'photo.permissionDeniedNoUpload';
  static const String taken = 'photo.taken';
  static const String saving = 'photo.saving';

  /// The scan's own "Hold still…", while a slow still is still being taken.
  static const String holdStill = 'uploadDocument.hint.holdStill';

  /// The preview's two ways on after a failed save.
  static const String retry = 'uploadDocument.tryAgain';
  static const String retake = 'common.retake';
}

// ─── The moment after the shutter ────────────────────────────────────────────
//
// A press is answered in the same frame: the success haptic, a short white
// flash (a fade of the dim veil instead under reduced motion) and the feed
// dimmed, so nobody wonders whether the photo was taken. The frame is then
// frozen as soon as the camera has the picture (iOS pauses its preview; the
// Android camera's still is drawn over the feed) and the pill says the
// document can be put down. Only a still that is slow to come says "Hold
// still…" first. The caller gets the still at once and saves it behind its
// own preview (photo_save.dart).

/// Where a press of the shutter is.
enum PhotoShotPhase {
  /// The live feed, nothing pressed.
  live,

  /// Pressed: the camera is taking the picture.
  taking,

  /// The camera has the picture; the frame is frozen.
  taken,
}

/// How long a still may take before the pill asks to hold still. Shorter
/// stills go straight to "Got it", without a flicker of text in between.
const Duration kPhotoHoldStillAfter = Duration(milliseconds: 150);

/// The white flash's length, from bright to gone.
const Duration kPhotoFlashDuration = Duration(milliseconds: 250);

/// What the viewfinder draws over the feed for a press of the shutter.
class PhotoShotState {
  final PhotoShotPhase phase;

  /// Bumped on every press, so each press flashes once.
  final int flash;

  /// The still has not come within [kPhotoHoldStillAfter].
  final bool slow;

  /// The still as the camera wrote it, drawn over the feed once it exists
  /// (Android's camera, whose preview cannot be paused). Null while taking,
  /// and on iOS, whose paused preview is the frozen frame.
  final Uint8List? frozen;

  const PhotoShotState({
    this.phase = PhotoShotPhase.live,
    this.flash = 0,
    this.slow = false,
    this.frozen,
  });

  static const live = PhotoShotState();

  /// A press: the flash, and the veil over the feed.
  PhotoShotState pressed() =>
      PhotoShotState(phase: PhotoShotPhase.taking, flash: flash + 1);

  /// The still is late: say "Hold still…".
  PhotoShotState late() => phase == PhotoShotPhase.taking
      ? PhotoShotState(phase: phase, flash: flash, slow: true)
      : this;

  /// The camera has the picture: freeze, with the still when there is one.
  PhotoShotState taken({Uint8List? frozen}) => PhotoShotState(
      phase: PhotoShotPhase.taken, flash: flash, frozen: frozen ?? this.frozen);

  /// The capture failed: back to the live feed (the flash count is kept so a
  /// new press flashes again).
  PhotoShotState failed() => PhotoShotState(flash: flash);

  /// The feed is dimmed while the picture is taken.
  bool get veiled => phase == PhotoShotPhase.taking;

  /// The text key of the pill in the hint slot, or null for the caller's own
  /// instruction.
  String? get statusKey => switch (phase) {
        PhotoShotPhase.live => null,
        PhotoShotPhase.taking => slow ? PhotoCopyKeys.holdStill : null,
        PhotoShotPhase.taken => PhotoCopyKeys.taken,
      };
}

/// What photo mode hands the bottom row for the shutter: nothing ever holds
/// it. No gate (disabledReason), no dwell ring (progress), never shown busy.
/// A second tap while a capture is in flight is dropped by the camera's own
/// guard, not by disabling the button.
abstract final class PhotoShutter {
  static const bool busy = false;
  static const double progress = 0;
  static const String? disabledReason = null;
}

/// What is drawn over the preview besides the top bar and the bottom row.
class PhotoOverlayParts {
  /// The caller's optional instruction, shown as a neutral pill.
  final String? hint;

  /// A plain frame of this aspect (width / height), only when asked for.
  final double? guideAspect;

  const PhotoOverlayParts({this.hint, this.guideAspect});

  factory PhotoOverlayParts.of({String? instruction, double? guideAspect}) {
    final trimmed = instruction?.trim();
    return PhotoOverlayParts(
      hint: trimmed == null || trimmed.isEmpty ? null : trimmed,
      guideAspect: guideAspect != null && guideAspect > 0 ? guideAspect : null,
    );
  }
}

/// JPEG quality of the photo handed back, the `imageQuality: 90` the callers
/// gave image_picker, so what they size-check and upload reads as it did.
const int kPhotoJpegQuality = 90;

/// Which camera drives photo mode's feed and still.
enum PhotoCameraSource {
  /// The SDK's own CameraX camera, the one the scan uses on Android, started
  /// with its frame analysis off (services/native_document_camera.dart). Its
  /// preview texture is upright and cover-fit from the first frame.
  native,

  /// The Flutter camera plugin. iOS's camera, and Android's fallback when the
  /// native camera cannot start.
  plugin,
}

/// Android takes the native camera: the plugin's preview there is drawn from
/// the raw texture on the assumption that the engine has turned it upright,
/// which some phones (the Galaxy S24) never do, so the feed showed sideways and
/// stretched while the photo came out right. iOS keeps the plugin, which is
/// stable there.
PhotoCameraSource photoCameraSourceFor(TargetPlatform platform) =>
    platform == TargetPlatform.android
        ? PhotoCameraSource.native
        : PhotoCameraSource.plugin;
