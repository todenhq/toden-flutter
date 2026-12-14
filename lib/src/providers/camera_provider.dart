import 'dart:io';
import 'dart:ui' show Offset;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../config/camera_choice.dart'
    show CombinedCameraDescription, cameraToOpen, cameraWireName;
import '../config/capture_cameras.dart';
import '../i18n/translate.dart';
import '../liveness/depth_frame.dart';
import '../liveness/flash_timeline.dart';
import '../services/combined_cameras.dart';
import '../utils/journey_client.dart';

part 'camera_provider.g.dart';

// ─── Camera status ────────────────────────────────────────────────────────────

enum CameraStatus { uninitialized, loading, ready, error, permissionDenied }

// ─── Camera state ─────────────────────────────────────────────────────────────

class CameraState {
  final CameraStatus status;

  /// What went wrong, in English (or as the platform said it).
  final String? error;

  /// The text key of [error] when it is the SDK's own words
  /// (i18n/defaults_services.dart), with its [errorVars].
  final String? errorKey;
  final TextVars? errorVars;
  final CameraLensDirection? lensDirection;
  final ResolutionPreset? resolution;

  /// The plugin's name of the camera open now (CameraDescription.name).
  final String? cameraName;

  const CameraState({
    this.status = CameraStatus.uninitialized,
    this.error,
    this.errorKey,
    this.errorVars,
    this.lensDirection,
    this.resolution,
    this.cameraName,
  });

  /// [error] in the flow's language ([t]) when it is the SDK's own words;
  /// the platform's own description passes through as it came.
  String? errorIn(TextFn t) =>
      errorKey == null ? error : t(errorKey!, vars: errorVars);

  bool get isReady => status == CameraStatus.ready;
  bool get isLoading => status == CameraStatus.loading;

  /// True when the camera couldn't start because the OS camera permission was
  /// denied (or is blocked at the OS level). The UI shows a dedicated
  /// "allow camera access" screen for this case.
  bool get isPermissionDenied => status == CameraStatus.permissionDenied;

  CameraState copyWith({
    CameraStatus? status,
    String? error,
    String? errorKey,
    TextVars? errorVars,
    CameraLensDirection? lensDirection,
    ResolutionPreset? resolution,
    String? cameraName,
  }) =>
      CameraState(
        status: status ?? this.status,
        // An error not passed is cleared, with its key: the error is always
        // the latest one, never a stale one carried over.
        error: error ??
            (errorKey == null ? null : defaultText(errorKey, vars: errorVars)),
        errorKey: errorKey,
        errorVars: errorVars,
        lensDirection: lensDirection ?? this.lensDirection,
        resolution: resolution ?? this.resolution,
        cameraName: cameraName ?? this.cameraName,
      );
}

// ─── Camera notifier ──────────────────────────────────────────────────────────

@riverpod
class CameraNotifier extends _$CameraNotifier {
  CameraController? _controller;

  /// True while the camera is actively delivering frames to an `onImage`
  /// callback — either from [startStream] or [startVideoRecording] with an
  /// onImage callback. We track this ourselves because the plugin's
  /// `value.isStreamingImages` stays true even after [stopVideoRecording]
  /// has torn down the underlying stream surface, and a second
  /// `stopImageStream` call against an abandoned surface throws
  /// "Surface was abandoned" which then crashes the plugin's onCameraError
  /// listener with "controller used after disposed".
  bool _imageStreamActive = false;

  /// True when the active stream is part of a video recording (started via
  /// [startVideoRecording] with an onImage callback). The recording's stop
  /// tears the stream down — `stopImageStream` must not be called separately.
  bool _streamingViaRecording = false;

  /// The last plugin camera's close, across every notifier: the provider is
  /// auto-disposed, so the close that matters may belong to one already gone.
  static Future<void> _lastClose = Future.value();

  /// Resolves once the camera plugin has let the camera go. The iPhone depth
  /// frame opens the front camera natively and must not start before
  /// (liveness/depth_frame.dart).
  static Future<void> get closed => _lastClose;

  @override
  CameraState build() {
    // Dispose the controller when the provider is auto-disposed (screen exit).
    ref.onDispose(_disposeController);
    return const CameraState();
  }

  /// The underlying [CameraController]. Null until [initialize] completes.
  /// Access via `ref.read(cameraNotifierProvider.notifier).controller`.
  CameraController? get controller => _controller;

  /// Every camera the plugin listed at the last [initialize].
  List<CameraDescription> get cameras => List.unmodifiable(_cameras);
  List<CameraDescription> _cameras = const [];

  /// Freezes/unfreezes auto-exposure.
  ///
  /// Used around a flash-liveness sequence: with AE running, the extra light
  /// from each flash makes the sensor drop its gain, shrinking the very shift
  /// being measured. Locking holds the ambient exposure so baseline and lit
  /// frames are comparable.
  ///
  /// Best-effort — point metering and mode locking aren't universally
  /// supported, and a device that refuses just yields a weaker signal.
  Future<void> setExposureLocked(bool locked) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      await controller
          .setExposureMode(locked ? ExposureMode.locked : ExposureMode.auto);
    } catch (_) {/* unsupported on this device — ignore */}
  }

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  /// Initialises the camera facing [direction] at the given [resolution].
  ///
  /// For liveness/selfie use [CameraLensDirection.front] with
  /// [ResolutionPreset.medium] (720p, per CLAUDE.md).
  /// For document capture use [CameraLensDirection.back].
  ///
  /// [cameraName] opens that camera instead, while the device still lists it
  /// (the document camera's "Select camera", config/camera_choice.dart).
  Future<void> initialize({
    CameraLensDirection direction = CameraLensDirection.front,
    ResolutionPreset resolution = ResolutionPreset.medium,
    bool enableAudio = false,
    String? cameraName,
  }) async {
    if (state.isLoading) return; // already initialising

    state = state.copyWith(status: CameraStatus.loading);
    await _disposeController();
    // An iPhone depth frame may hold the front camera for a moment after the
    // selfie; opening it under that capture would interrupt one of the two.
    await depthCameraFree();

    try {
      // A back camera may be one of an iPhone's combined cameras, which the
      // plugin does not list (services/combined_cameras.dart). The face
      // camera never is, so it skips the extra look. Either way the upload
      // names its camera as iOS does (config/camera_system_names.dart).
      await loadSystemCameraNames();
      final cameras = direction == CameraLensDirection.front
          ? await availableCameras()
          : await availableCamerasWithCombined();
      _cameras = cameras;

      // No camera on the device (e.g. an iOS Simulator). Surface a clean,
      // user-facing message rather than letting `cameras.first` throw a raw
      // "Bad state: No element" into the error UI.
      if (cameras.isEmpty) {
        recordJourneyEvent('camera_unavailable', detail: 'not_found');
        state = state.copyWith(
          status: CameraStatus.error,
          errorKey: 'camera.error.noCamera',
        );
        return;
      }

      final description = cameraToOpen(cameras,
          chosenName: cameraName, direction: direction)!;

      final controller = CameraController(
        description,
        resolution,
        enableAudio: enableAudio,
        // ML Kit requires nv21 on Android and bgra8888 on iOS.
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );

      await controller.initialize();
      await _frameAsWideLens(controller, description);
      // The camera's name, for the uploads it takes (config/capture_cameras.dart):
      // by what it was opened for, the face check (front) or a document.
      noteCameraOpened(
          direction == CameraLensDirection.front
              ? CameraRole.face
              : CameraRole.document,
          cameraWireName(description));

      // NOTE: do NOT call controller.lockCaptureOrientation() here. On Android's
      // camerax backend the preview is two nested RotatedBoxes — CameraPreview's
      // outer box (device-orientation driven) and the plugin's inner
      // SurfaceTextureRotatedPreview (= displayRotation − preappliedRotation).
      // Left alone they CANCEL to a net rotation equal to the DISPLAY rotation.
      // lockCaptureOrientation freezes only the OUTER box, desyncing the pair so
      // the net rotation starts following the accelerometer — which is exactly
      // the "feed rotates after a second" bug. Portrait is instead pinned at the
      // display level (the PortraitLock mixin every flow host mounts with, see
      // utils/portrait_lock.dart), which keeps displayRotation — and thus the
      // canceled net — at 0/upright.

      // Meter exposure + focus on the centre of the frame. The subject (face or
      // document) is always centred, so this stops a bright background (e.g. a
      // ceiling light or window behind the user) from underexposing it. Best-
      // effort: not all devices support point metering.
      try {
        await controller.setExposureMode(ExposureMode.auto);
        await controller.setExposurePoint(const Offset(0.5, 0.5));
        await controller.setFocusPoint(const Offset(0.5, 0.5));
      } catch (_) {/* unsupported on this device — ignore */}

      _controller = controller;

      state = state.copyWith(
        status: CameraStatus.ready,
        lensDirection: direction,
        resolution: resolution,
        cameraName: description.name,
      );
    } on CameraException catch (e) {
      // The camera plugin surfaces a denied/blocked OS permission via these
      // codes. Map them to a dedicated permissionDenied status so the UI can
      // show "allow camera access" guidance + an Open Settings action.
      const deniedCodes = {
        'CameraAccessDenied',
        'CameraAccessDeniedWithoutPrompt',
        'CameraAccessRestricted',
      };
      if (deniedCodes.contains(e.code)) {
        recordJourneyEvent('camera_denied');
        state = state.copyWith(
          status: CameraStatus.permissionDenied,
          errorKey: 'camera.error.permission',
        );
      } else {
        recordJourneyEvent('camera_unavailable',
            detail: cameraFailureDetail(e.code, e.description));
        state = state.copyWith(
          status: CameraStatus.error,
          error: e.description,
          errorKey: e.description == null ? 'camera.error.initFailed' : null,
        );
      }
    } catch (e) {
      recordJourneyEvent('camera_unavailable', detail: 'other');
      state = state.copyWith(
        status: CameraStatus.error,
        errorKey: 'camera.error.initFailedDetail',
        errorVars: {'detail': '$e'},
      );
    }
  }

  /// A combined camera opens at its widest lens (zoom 1, the ultra wide on a
  /// triple or dual wide); this frames it as the wide lens does, as every
  /// other back camera opens. Best-effort: a refusal leaves it zoomed out.
  static Future<void> _frameAsWideLens(
      CameraController controller, CameraDescription description) async {
    if (description is! CombinedCameraDescription ||
        description.neutralZoom <= 1) {
      return;
    }
    try {
      await controller.setZoomLevel(description.neutralZoom);
    } catch (_) {/* out of range or refused: keep zoom 1 */}
  }

  /// Switches between front and back cameras, re-initialising the controller.
  Future<void> switchCamera() async {
    final current = state.lensDirection ?? CameraLensDirection.front;
    final next = current == CameraLensDirection.front
        ? CameraLensDirection.back
        : CameraLensDirection.front;
    await initialize(
      direction: next,
      resolution: state.resolution ?? ResolutionPreset.medium,
    );
  }

  /// Whether this camera can act as a torch. The plugin exposes no capability
  /// query, so this is "there is a controller" — [setTorch] tolerates a device
  /// that refuses.
  bool get hasTorch => _controller?.value.isInitialized == true;

  /// Switches the torch on/off. Best-effort: not every device or lens supports
  /// it, and a refusal must never break capture.
  Future<void> setTorch(bool enabled) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      await controller.setFlashMode(enabled ? FlashMode.torch : FlashMode.off);
    } catch (_) {/* unsupported on this device — ignore */}
  }

  // ── Image stream ───────────────────────────────────────────────────────────

  /// Starts the camera image stream, calling [onImage] for every frame.
  /// Used by document auto-capture (without recording).
  Future<void> startStream(void Function(CameraImage image) onImage) async {
    if (!state.isReady) return;
    if (_imageStreamActive) return;
    await _controller?.startImageStream(onImage);
    _imageStreamActive = true;
    _streamingViaRecording = false;
  }

  /// Stops the camera image stream. No-op when there is no active stream
  /// or when the stream was started via [startVideoRecording] with an
  /// onImage callback (the recording's stop tears that surface down, and
  /// a second stop hits an abandoned surface — which surfaces as
  /// "Surface was abandoned" and crashes the plugin's onCameraError
  /// listener with "controller used after disposed").
  Future<void> stopStream() async {
    if (!_imageStreamActive) return;
    if (_streamingViaRecording) {
      // Will be torn down by stopVideoRecording — don't double-stop.
      return;
    }
    _imageStreamActive = false;
    try {
      await _controller?.stopImageStream();
    } catch (_) {/* ignore — stream was already torn down */}
  }

  // ── Video recording ────────────────────────────────────────────────────────

  /// Whether the controller is currently recording video.
  bool get isRecordingVideo => _controller?.value.isRecordingVideo == true;

  /// Starts recording video. Optionally also streams frames to [onImage] —
  /// passing a callback runs video recording and image streaming
  /// concurrently (used by liveness, where ML Kit needs the frames).
  ///
  /// Output is an MP4 file on both iOS and Android.
  Future<void> startVideoRecording({
    void Function(CameraImage image)? onImage,
  }) async {
    if (!state.isReady || _controller == null) return;
    if (_controller!.value.isRecordingVideo) return;
    try {
      await _controller!.startVideoRecording(onAvailable: onImage);
      // The flash reports its colours' times from here (flash_timeline.dart).
      markRecordingStart(flashClockNow());
      _streamingViaRecording = onImage != null;
      _imageStreamActive = onImage != null;
    } on CameraException catch (e) {
      // Don't abort the whole flow — recording is best-effort. Log into state
      // so callers can decide whether to surface a warning.
      state = state.copyWith(
        error: e.description,
        errorKey: e.description == null ? 'camera.error.recordStart' : null,
      );
    }
  }

  /// Stops video recording and returns the recorded MP4 file path.
  /// Returns null if no recording is in progress or the stop fails.
  ///
  /// The path (rather than bytes) is returned so callers can hand it straight
  /// to `VideoCompress.compressVideo` before reading the (smaller) bytes for
  /// upload.
  ///
  /// Always tears down the image stream — the camera plugin couples the
  /// stream surface to the recording when started via
  /// `startVideoRecording(onAvailable:)`, so callers must not call
  /// [stopStream] separately after this returns.
  Future<String?> stopVideoRecording() async {
    if (_controller == null || !_controller!.value.isRecordingVideo) {
      _streamingViaRecording = false;
      _imageStreamActive = false;
      return null;
    }
    try {
      final xFile = await _controller!.stopVideoRecording();
      _streamingViaRecording = false;
      _imageStreamActive = false;
      return xFile.path;
    } on CameraException catch (e) {
      _streamingViaRecording = false;
      _imageStreamActive = false;
      state = state.copyWith(
        error: e.description,
        errorKey: e.description == null ? 'camera.error.recordStop' : null,
      );
      return null;
    } catch (_) {
      _streamingViaRecording = false;
      _imageStreamActive = false;
      return null;
    }
  }

  // ── Capture ────────────────────────────────────────────────────────────────

  /// Takes a still photo. Returns the image bytes, or null if the camera
  /// is not ready. Stops any running stream first (required on some platforms).
  ///
  /// If a video recording is in progress, the caller is expected to have
  /// stopped it via [stopVideoRecording] beforehand — `takePicture` cannot
  /// run concurrently with recording on Android.
  Future<Uint8List?> captureImage() async {
    if (!state.isReady || _controller == null) return null;

    // Stop the image stream before takePicture — required on some Android
    // devices. [stopStream] is a no-op when the stream was started via
    // startVideoRecording (the recording's stop already tore it down).
    if (_imageStreamActive) await stopStream();

    try {
      final xFile = await _controller!.takePicture();
      final bytes = await xFile.readAsBytes();
      // The image stream is left stopped — callers re-register via
      // startStream() if they need it again.
      return bytes;
    } on CameraException catch (e) {
      state = state.copyWith(
        status: CameraStatus.error,
        error: e.description,
        errorKey: e.description == null ? 'camera.error.captureFailed' : null,
      );
      return null;
    }
  }

  /// Closes the camera without leaving the screen: the document review
  /// releases the rear camera so silent capture can open the front one. The
  /// next [initialize] opens it again.
  Future<void> release() async {
    await _disposeController();
    // A camera opened while this one closed keeps its own state.
    if (_controller == null && !state.isLoading) state = const CameraState();
  }

  // ── Internal ───────────────────────────────────────────────────────────────

  Future<void> _disposeController() async {
    final ctrl = _controller;
    final hadStandaloneStream = _imageStreamActive && !_streamingViaRecording;
    _controller = null;
    _streamingViaRecording = false;
    _imageStreamActive = false;
    if (ctrl == null) return;
    final closing = _close(ctrl, hadStandaloneStream: hadStandaloneStream);
    // Kept with any close still running, so [closed] waits for both.
    _lastClose = Future.wait([_lastClose, closing]).then((_) {});
    await closing;
  }

  /// Stops and disposes [ctrl]. Never throws.
  static Future<void> _close(
    CameraController ctrl, {
    required bool hadStandaloneStream,
  }) async {
    if (ctrl.value.isRecordingVideo) {
      try {
        await ctrl.stopVideoRecording();
      } catch (_) {/* ignore — controller is being torn down */}
    }
    // Only stop the standalone image stream — `stopVideoRecording` already
    // tore down the stream surface when recording was started with an
    // onImage callback, and a second stop hits an abandoned surface.
    if (hadStandaloneStream) {
      try {
        await ctrl.stopImageStream();
      } catch (_) {/* ignore */}
    }
    try {
      await ctrl.dispose();
    } catch (_) {/* ignore */}
  }
}
