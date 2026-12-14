import 'dart:io' show Platform;
import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../services/file_metadata/file_metadata.dart' show originalFileMetadata, rememberFileMetadata;
import '../config/capture_config.dart';
import '../config/check_passed_hold.dart';
import '../config/capture_hints.dart';
import '../config/document_capture_check.dart';
import '../config/document_capture_preview.dart';
import '../config/document_country_switch.dart';
import '../config/document_capture_methods.dart';
import '../config/document_recordings.dart';
import '../config/document_guide.dart';
import '../config/nfc_intro.dart' show isPassportId;
import '../config/document_specimen.dart';
import '../config/document_turn.dart' show screenGuideAspect;
import '../config/id_types.dart';
import '../config/verification_config.dart';
import '../config/silent_capture.dart';
import '../config/theme.dart';
import '../config/upload_capture.dart';
import '../config/sample_documents.dart';
import '../widgets/sample_document_action.dart';
import '../providers/camera_provider.dart';
import '../providers/step_order.dart' show countryChangeStep, effectiveCountry;
import '../providers/verification_state.dart' show VerificationStep;
import '../services/document_corner_gate.dart';
import '../services/document_corners.dart';
import '../services/document_detection.dart';
import '../services/document_quad_crop.dart';
import '../services/document_framing_gate.dart';
import '../services/document_identity.dart';
import '../services/document_open_passport.dart';
import '../services/document_text_gate.dart';
import '../services/mrz_extract.dart';
import '../services/native_document_camera.dart';
import '../services/text_recognition.dart';
import '../providers/verification_provider.dart';
import '../services/api_service.dart';
import '../services/image_service.dart';
import '../services/verification_error_mapper.dart';
import '../services/media_compress_service.dart';
import '../services/restored_media.dart';
import '../services/retry.dart';
import '../services/silent_front_camera.dart';
import '../config/biometric_consent_flow.dart' show hasAgreedInFlow;
import '../config/silent_capture_consent.dart';
import '../utils/permissions.dart';
import 'document_capture_restored.dart';
import 'document_handover.dart';
import 'document_turn_reading.dart';
import '../widgets/document_capture_check_notice.dart';
import '../widgets/wrong_country_sheet.dart';
import '../widgets/captured_tick.dart' show kCapturedTickDuration;
import '../widgets/document_ghost.dart'
    show DocumentSpecimenSubject, kTurnOverHold;
import '../widgets/document_info_pill.dart' show shortDocumentLabel;
import '../widgets/document_review.dart';
import '../widgets/document_fitted_card.dart';
import '../widgets/document_upload_only_view.dart';
import '../widgets/camera_permission_view.dart';
import '../widgets/camera_permission_priming_view.dart';
import '../widgets/ready_primer.dart';
import '../widgets/ready_primer_content.dart';
import '../widgets/ui_alert.dart';
import '../widgets/document_cropper.dart';
import '../widgets/document_viewfinder.dart';
import '../widgets/camera_chooser.dart' show CameraChoice;
import '../config/camera_choice.dart'
    show cameraOptions, cameraWireName, chosenCameraName, rememberCamera;
import '../config/capture_cameras.dart' show CameraRole, noteCameraOpened;
import '../config/same_face.dart';
import '../widgets/ui_button.dart';
import '../services/model_readiness.dart';
import '../widgets/icons/icons.dart';
import '../i18n/text_scope.dart';
import '../utils/click_log.dart';
import '../widgets/ui_spinner.dart';
import '../widgets/upload_error_sheet.dart';
import '../config/scope.dart';
import '../utils/journey_client.dart'
    show recordCountryChoice, recordJourneyEvent, captureRejectionDetail;
import '../liveness/camera_colour.dart';
import '../liveness/camera_colour_switch.dart';
import '../liveness/camera_image_colour.dart';

// ─── Scan phase ───────────────────────────────────────────────────────────────
//
// cameraFront   → camera open, scanning front side
// frontPreview  → front captured; user reviews before scanning back
// cameraBack    → camera open, scanning back side (two-sided IDs only)
// review        → both (or all) sides captured; upload runs from Continue

enum _ScanPhase { cameraFront, frontPreview, cameraBack, review }

/// Thrown to skip a side clip that recorded no frames. Caught by the same
/// best-effort handler that already tolerates a failed video upload.
class _EmptyClip implements Exception {
  const _EmptyClip();
}

// ─── Document capture screen ──────────────────────────────────────────────────

class DocumentCaptureScreen extends ConsumerStatefulWidget {
  /// Fires for technical errors raised on this screen (camera permission
  /// denied, document upload failed after retries).
  final void Function(VerificationError error)? onError;

  const DocumentCaptureScreen({super.key, this.onError});

  @override
  ConsumerState<DocumentCaptureScreen> createState() =>
      _DocumentCaptureScreenState();
}

class _DocumentCaptureScreenState extends ConsumerState<DocumentCaptureScreen>
    with WidgetsBindingObserver {
  _ScanPhase _phase = _ScanPhase.cameraFront;

  // True while the camera is (re)initialising — ignores the inactive→resumed
  // bounce from the OS permission prompt (the in-flight init handles it).
  bool _initializing = false;
  // Set when the explicit camera-permission check fails.
  bool _permissionDenied = false;
  // Show the "Allow camera access" primer before the OS prompt (Stripe-style),
  // unless the camera is already granted. The camera (and therefore the OS
  // prompt) only starts once the user taps "Grant access".
  /// Whether the user has acknowledged the "here's what happens next"
  /// screen. Gates the camera so it never opens unannounced.
  bool _ready = false;
  bool _showPrimer = false;

  // Locally held captures — only uploaded + committed to verificationProvider on Continue.
  Uint8List? _frontBytes;
  Uint8List? _backBytes;

  // Locally held video recording file paths — captured during the camera
  // phase and compressed + uploaded alongside the still images on Continue.
  // Best-effort: if the device or permissions don't support recording, the
  // still image still proceeds. Paths (not bytes) so they can be handed to
  // VideoCompress before reading the smaller bytes for upload.
  String? _frontVideoPath;
  String? _backVideoPath;

  // How each side's photo came to be: the review can only be skipped for a
  // camera scan (config/document_capture_methods.dart).
  DocumentSideSource? _frontSource;
  DocumentSideSource? _backSource;

  // How the photo in hand was taken, which its upload tells the server. Unlike
  // the two above, a restored review brings it back: the review switch must
  // not take a restored side for a fresh one, but its upload still says what
  // it was when the other side is retaken.
  UploadCapture? _frontCapture;
  UploadCapture? _backCapture;

  // A scan moving straight on: the upload runs behind a loading screen, and a
  // problem drops back to the review.
  bool _handingOver = false;

  // A pass on that loading screen shows its tick before the step moves on.
  final CheckPassedHold _checkPassed = CheckPassedHold();

  // Reopened on a review kept from earlier (multi-ID Back, see
  // config/document_capture_preview.dart): its sides are already uploaded, so
  // Continue moves on without sending them again. Any retake ends it.
  bool _restored = false;

  // A resumed session's sides being fetched back for that review
  // (screens/document_capture_restored.dart): the card's skeleton meanwhile.
  bool _fetchingRestored = false;

  // Asked once for the screen: a retake or the next side reuses the answer.
  bool _microphoneAsked = false;
  bool _recordAudio = false;

  bool _isCapturing = false;

  /// The side was just taken by the camera: its tick shows in the frame for
  /// [kCapturedTickDuration] before the flow moves on (2026-12-02). Auto-capture
  /// and the shutter stay held meanwhile, as [_isCapturing] is still set.
  bool _sideCaptured = false;

  // Android's native CameraX camera (see NativeDocumentCamera). Null on iOS and
  // on the Android fallback, where the Flutter camera plugin drives the feed.
  NativeDocumentCamera? _nativeCamera;
  int? _nativeTextureId;
  int _nativePreviewW = 0;
  int _nativePreviewH = 0;

  // Set when the native camera failed to start, so the fallback sticks for the
  // rest of the screen instead of retrying native on every side/retake.
  bool _nativeFailed = false;

  // Latest identity verdict from text recognition (iOS path). Null means it
  // could not be established this frame — never a reason to block a capture.
  DocumentIdentity? _identity;

  // When a check-digit-valid MRZ was last read on the front (iOS path): it is
  // what lets an open passport's data page stand in the guide while the
  // detector finds the whole booklet (services/document_open_passport.dart).
  DateTime? _mrzReadAt;

  // The viewfinder's actual laid-out size, recorded during build. The crop maps
  // the guide rect back into the still against exactly this box, and in
  // full-screen mode it is the whole display rather than anything derivable
  // from a constant — so it is measured, not assumed.
  Size? _viewfinderSize;

  // Torch state + whether this camera has a flash unit at all.
  bool _torchOn = false;
  bool _hasTorch = false;

  // True while the side clip is being restarted — auto-capture must not fire
  // into that window (see _resumeCaptureForSide).
  bool _restartingClip = false;

  /// When the side's clip went live; null while nothing is recording. No photo
  /// is taken until it has run [kMinRecorded] (config/document_recordings.dart).
  DateTime? _clipStartedAt;

  // Auto-capture: native detector + the framing/stability policy.
  final _detector = DocumentDetectionService();
  late final DocumentFramingGate _gate = DocumentFramingGate(
    // Shape is what stops auto-capture firing on a book or a receipt, so the
    // gate is built per ID type: a card is 1.586, a passport page 1.42, a NIN
    // slip 2.07. The card aspect is the fallback, and
    // the guide the user is aiming at already shows which.
    expectedAspect: () {
      final idType = ref.read(kYCNotifierProvider).selectedIdType;
      return idType == null ? kCardGuideAspect : documentGuideAspect(idType);
    }(),
  );
  // Android has no rectangle detector, so it auto-captures off on-device text
  // recognition instead (see _detectFrameText / DocumentTextGate).
  final _textRecognizer = TextRecognitionService();
  final _textGate = DocumentTextGate();

  // A NIN slip framed upright on a phone held upright, read with an extra
  // quarter turn and turned back after the shutter (config/document_turn.dart).
  final _turn = DocumentTurnReading();

  // The free band between the top controls and the bottom bar, which an
  // upright guide fills. Recorded during build beside _viewfinderSize, so the
  // crop uses exactly the band the overlay drew.
  DocumentGuideBand? _guideBand;

  // All four corners must be in view, with space past each, before a photo is
  // taken (auto or manual): a passport captured with its bottom edge cut loses
  // the MRZ. Only blocks once the device has shown it can find corners.
  final _corners = DocumentCornerGate();

  DocumentFraming _framing = DocumentFraming.none;
  DocumentHint _hint = DocumentHint.searching;

  // Whether the camera shows colour (liveness/camera_colour.dart). A feed with
  // none (an infrared or night-vision camera) captures nothing, auto or by the
  // shutter, until it does. Read from the Dart frame stream (iOS, and the
  // Android camera-plugin fallback); the Android native camera sends text,
  // not pixels, so there it is never judged and never holds. While the
  // platform has the check off (liveness/camera_colour_switch.dart) nothing
  // is read and nothing holds.
  final CameraColourWatch _colourWatch = CameraColourWatch();
  bool get _colourCheckOn => ref.read(cameraColourCheckProvider);
  bool get _colourHolds =>
      colourCheckHolds(on: _colourCheckOn, state: _colourWatch.state);
  bool get _noColour =>
      colourCheckSaysNoColour(on: _colourCheckOn, state: _colourWatch.state);
  DateTime _lastDetect =
      DateTime.fromMillisecondsSinceEpoch(0); // still-photo in progress
  bool _isUploading = false; // upload in progress

  String? _uploadError;
  ({int attempt, int total})? _uploadRetryInfo;

  // What the server's capture check could not read on the uploaded sides (see
  // config/document_capture_check.dart). Non-empty = the review footer offers
  // retakes and "Continue anyway" instead of Continue. The sides are already
  // uploaded and their mediaIds committed, so continuing anyway just advances.
  // Cleared by any retake: the next Continue uploads and checks again.
  List<CaptureProblem> _captureProblems = const [];

  /// The country the document names, when the check said it is from another
  /// one (config/document_country_switch.dart). Read only with
  /// [_captureProblems].
  String? _detectedCountry;

  // Ensures the camera_permission_denied error is reported to onError once.
  bool _cameraPermissionReported = false;

  // Silent capture (config/silent_capture.dart): the front-camera grab running
  // behind the review, and whether it has been told to stop (a retake needs
  // the camera back, or the screen is going).
  Future<void>? _silentGrab;
  bool _silentCancelled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restoreReview();
    if (!_restored) _fetchRestoredReview();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybePrime());
  }

  /// Opens on the review this ID already finished, when one was kept for it:
  /// Back on a multi-ID flow returns to the photos, exactly as they were left,
  /// rather than to the camera. Nothing opens the camera until a retake.
  void _restoreReview() {
    final preview = documentPreviewToRestore(ref.read(kYCNotifierProvider));
    if (preview == null) return;
    _frontBytes = preview.front;
    _backBytes = preview.back;
    _frontVideoPath = preview.frontRecording;
    _backVideoPath = preview.backRecording;
    _frontCapture = preview.frontSource;
    _backCapture = preview.backSource;
    _phase = _ScanPhase.review;
    _ready = true;
    _restored = true;
    // The header follows the phase; a provider write must wait for the frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(kYCNotifierProvider.notifier).setDocReviewPhase('review');
      }
    });
  }

  /// Opens on the review of sides a resumed session uploaded before it was
  /// closed: their ids came back with its progress, their photos are fetched
  /// back. Until they come nothing opens the camera (`_ready` stays false); if
  /// either cannot be had, the screen carries on to the camera as before.
  void _fetchRestoredReview() {
    final media = ref.read(restoredMediaProvider);
    final sides = restoredReviewSides(
      ref.read(kYCNotifierProvider),
      isRestored: media.isRestored,
      needsBack: _needsBack,
    );
    if (sides == null) return;
    final load = RestoredReviewLoad.start(media, sides);
    if (load == null) return;
    if (load.isDone) {
      _openRestoredReview(load.photos);
      return;
    }
    _fetchingRestored = true;
    load.settled.then((_) {
      if (!mounted || !_fetchingRestored) return;
      setState(() {
        _fetchingRestored = false;
        _openRestoredReview(load.photos);
      });
    });
  }

  void _openRestoredReview(({Uint8List front, Uint8List? back})? photos) {
    if (photos == null) return;
    _frontBytes = photos.front;
    _backBytes = photos.back;
    _phase = _ScanPhase.review;
    _ready = true;
    _restored = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(kYCNotifierProvider.notifier).setDocReviewPhase('review');
      }
    });
  }

  /// True while a capture phase is on screen — the phases that need the camera.
  bool get _inCameraPhase =>
      _phase == _ScanPhase.cameraFront || _phase == _ScanPhase.cameraBack;

  /// The workflow turned the camera off (`allowDocumentScan: false`): each
  /// side is a picked photo. The capture phases then render the upload view,
  /// and nothing on this screen may ask for camera permission, open a camera
  /// or record a side clip.
  bool get _uploadOnly =>
      documentCaptureMethodsFor(ref.read(verificationConfigProvider))
          .uploadOnly;

  /// Show the "Allow camera access" primer before requesting permission, unless
  /// the camera is already granted (in which case we open it straight away).
  ///
  /// Re-invoked when the user acknowledges the ready screen: opening the camera
  /// behind that screen is precisely what it exists to prevent, so while it is
  /// up this is a no-op.
  Future<void> _maybePrime() async {
    if (_uploadOnly) return;
    // Only a camera phase needs the camera: a restored review opens it on a
    // retake.
    if (!_inCameraPhase) return;
    if (!_ready) return;
    if (await hasCameraPermission()) {
      if (!mounted) return;
      _init();
    } else {
      if (!mounted) return;
      setState(() => _showPrimer = true);
    }
  }

  @override
  void dispose() {
    _turnOverTimer?.cancel();
    _checkPassed.cancel();
    _silentCancelled = true;
    WidgetsBinding.instance.removeObserver(this);
    // The plugin controller is released by the camera provider's onDispose; the
    // native camera is ours to tear down.
    final native = _nativeCamera;
    _nativeCamera = null;
    if (native != null) unawaited(native.dispose());
    super.dispose();
  }

  // ── App lifecycle ──────────────────────────────────────────────────────────
  //
  // The camera is released when the app is backgrounded (e.g. leaving to
  // Settings to change the camera permission, or while the OS permission prompt
  // is up). On return the old CameraController is dead, so the viewfinder would
  // freeze — re-initialise it on resume, but only while a live camera phase is
  // showing (preview/review render static images).

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted || state != AppLifecycleState.resumed) return;
    // iOS only — see LivenessScreen. On Android nothing is re-initialised on
    // resume: the native camera holds its own CameraX session, which reopens the
    // device by itself once it's free again (same as the native liveness
    // recorder), and on the plugin fallback a manual reinit races CameraX's
    // video recorder teardown (fatal "onConfigured in STOPPING state").
    if (!Platform.isIOS) return;
    // Upload-only: there is no camera to restore.
    if (_uploadOnly) return;
    // A pre-camera screen is up — restoring here would open the camera behind
    // it, which is what those screens exist to prevent. See LivenessScreen.
    if (!_ready || _showPrimer) return;
    if (_initializing) return;
    if (_phase == _ScanPhase.cameraFront || _phase == _ScanPhase.cameraBack) {
      _restartCamera();
    }
  }

  // ── Camera lifecycle ───────────────────────────────────────────────────────

  Future<void> _init() => _restartCamera();

  Future<void> _restartCamera() async {
    // Belt and braces: no path may open the camera on an upload-only flow.
    if (_initializing || !mounted || _uploadOnly) return;
    _initializing = true;
    // Start the settle window here, not only after a capture: on the FIRST
    // camera open there is no previous shot to reset from, and an unset window
    // would leave auto-capture disarmed forever.
    _armedAt = DateTime.now();
    try {
      // Android: explicit permission gate before opening the camera. iOS is
      // left to the camera controller's own denial signal (and avoids needing
      // permission_handler Podfile macros).
      if (Platform.isAndroid) {
        final granted = await requestCameraPermission();
        if (!mounted) return;
        if (!granted) {
          _reportCameraPermissionDenied(null);
          setState(() => _permissionDenied = true);
          return;
        }
        if (_permissionDenied) setState(() => _permissionDenied = false);
        await _askForMicrophone();
        if (!mounted) return;

        // The native camera is Android's normal path; the plugin below is the
        // fallback if it can't start.
        if (!_nativeFailed && await _startNativeCamera()) return;
      }

      // Before the camera opens: the plugin fails to start with sound on and
      // the microphone refused, and the answer sets how it is configured.
      await _askForMicrophone();
      if (!mounted) return;
      await ref.read(cameraNotifierProvider.notifier).initialize(
            direction: CameraLensDirection.back,
            // Kept high (not medium) so the OCR still stays sharp — the document
            // video is shrunk by VideoCompress at encode time instead.
            resolution: CaptureConfig.documentResolution,
            enableAudio: _recordAudio,
            // The camera picked from "Select camera" this session, if any.
            cameraName: chosenCameraName(),
          );
      if (!mounted) return;
      setState(
          () => _hasTorch = ref.read(cameraNotifierProvider.notifier).hasTorch);
      await _startVideoRecording();
    } finally {
      _initializing = false;
    }
  }

  /// Asks for the microphone when the workflow records sound. A refusal leaves
  /// the clips silent, and nothing else changes.
  Future<void> _askForMicrophone() async {
    if (_microphoneAsked) return;
    _microphoneAsked = true;
    if (!recordsDocumentAudio(ref.read(verificationConfigProvider))) return;
    _recordAudio = await requestDocumentMicrophone();
  }

  /// Starts the Android native camera + its first side clip. Returns false when
  /// it couldn't start, which latches [_nativeFailed] so the caller falls back
  /// to the Flutter camera plugin for the rest of the screen.
  Future<bool> _startNativeCamera() async {
    // Auto-capture reads text off each frame, and on Android the text model is
    // fetched rather than bundled. Asked for here but NOT waited on: auto-capture
    // is an accelerator and the shutter stays live, so a missing model costs a
    // tap, never the step.
    primeTextModel();
    final camera = NativeDocumentCamera();
    try {
      // The camera picked from "Select camera" this session, if any.
      final textureId = await camera.start(
          onText: _onNativeText, cameraId: chosenCameraName());
      if (!mounted) {
        unawaited(camera.dispose());
        return true; // screen is gone; nothing to fall back to
      }
      if (textureId < 0) {
        // Bound without producing a texture — nothing to render, so fall back
        // rather than showing a dead preview.
        unawaited(camera.dispose());
        _nativeFailed = true;
        return false;
      }
      await camera.startRecording(audio: _recordAudio);
      _clipStartedAt = DateTime.now();
      if (!mounted) {
        unawaited(camera.dispose());
        return true;
      }
      final hasTorch = await camera.hasTorch();
      if (!mounted) {
        unawaited(camera.dispose());
        return true;
      }
      setState(() {
        _hasTorch = hasTorch;
        _nativeCamera = camera;
        _nativeTextureId = textureId;
        _nativePreviewW = camera.previewWidth;
        _nativePreviewH = camera.previewHeight;
      });
      // The camera's name, for the uploads it takes (config/capture_cameras.dart).
      noteCameraOpened(CameraRole.document, cameraWireName(camera.currentCamera));
      // A new camera reads upright until told otherwise.
      _turn.forgetNativeTurns();
      _turn.syncNative(camera);
      return true;
    } catch (_) {
      unawaited(camera.dispose());
      _nativeFailed = true;
      return false;
    }
  }

  /// Tells the shell whether the full-bleed camera is on screen. Deferred to
  /// after the frame because it is decided during build, and a provider write
  /// mid-build would rebuild the tree underneath us.
  void _syncImmersive(bool wanted) {
    // Compare against the SHELL's value, not a local cache. The flag lives on
    // the shell and outlives this screen, while any local cache of it is
    // reborn false with every new State. Backing out of the camera unmounts this
    // screen before the post-frame write lands (it is guarded on `mounted`),
    // so the shell stays raised; the step gate hides that while another step
    // is showing, and re-entering this one applied a chrome-free layout to a
    // screen with no camera on it — no header, content under the status bar.
    // Reading the live value makes the re-entry a mismatch, so it corrects.
    if (ref.read(kYCNotifierProvider).immersiveCapture == wanted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(kYCNotifierProvider.notifier).setImmersiveCapture(wanted);
    });
  }

  /// The "Select camera" list for the top bar (widgets/camera_chooser.dart):
  /// Android's native camera lists its own cameras, the plugin (iOS, and the
  /// Android fallback) the plugin's.
  CameraChoice? _cameraChoice({required bool pluginLive}) {
    final native = _nativeCamera;
    if (native != null && _nativeTextureId != null) {
      return CameraChoice(
        options: cameraOptions(native.cameras, context.verificationText),
        currentName: native.cameraId,
        onChoose: (id) => unawaited(_chooseCamera(id)),
      );
    }
    if (!pluginLive || _nativeTextureId != null) return null;
    final notifier = ref.read(cameraNotifierProvider.notifier);
    return CameraChoice(
      options: cameraOptions(notifier.cameras, context.verificationText),
      currentName: ref.read(cameraNotifierProvider).cameraName,
      onChoose: (name) => unawaited(_chooseCamera(name)),
    );
  }

  /// Reopens the preview on the camera picked, and remembers it for the rest
  /// of the session. The side's clip starts again on the new camera. On
  /// Android the native session is closed (its clip with it) and started
  /// again on the pick; the plugin is never opened for it.
  Future<void> _chooseCamera(String name) async {
    if (!mounted || _initializing || _isCapturing) return;
    rememberCamera(name);
    final native = _nativeCamera;
    setState(() {
      _torchOn = false;
      if (native != null) {
        _nativeCamera = null;
        _nativeTextureId = null;
      }
    });
    if (native != null) {
      _clipStartedAt = null;
      await native.dispose();
      if (!mounted) return;
    }
    await _restartCamera();
  }

  /// Toggles the torch on whichever camera is driving the feed. Best-effort:
  /// a device that refuses simply stays dark.
  Future<void> _toggleTorch() async {
    final next = !_torchOn;
    setState(() => _torchOn = next);
    final native = _nativeCamera;
    if (native != null) {
      await native.setTorch(next);
    } else {
      await ref.read(cameraNotifierProvider.notifier).setTorch(next);
    }
  }

  /// Readies the camera for the next side (or a retake).
  ///
  /// On the native path the session stays up and only the clip restarts — that
  /// is what removes the visible camera reload between front and back, which a
  /// full re-initialisation used to cost on every side change.
  Future<void> _resumeCaptureForSide() async {
    // Upload-only: the next side is another pick, never a camera.
    if (_uploadOnly) return;
    // A silent front-camera grab still running from the review holds the
    // camera: stop it and wait for it to close before the rear one reopens.
    final grab = _silentGrab;
    if (grab != null) {
      _silentCancelled = true;
      await grab;
      if (!mounted) return;
    }
    final native = _nativeCamera;
    if (native == null) {
      // The plugin's camera is still open from the side just taken (a front
      // to back turn-over, or a retake without the review): start the next
      // side's clip on it rather than closing and reopening the camera, which
      // read as the camera ending and starting again.
      final plugin = ref.read(cameraNotifierProvider.notifier).controller;
      if (plugin != null &&
          plugin.value.isInitialized &&
          !plugin.value.isRecordingVideo) {
        _restartingClip = true;
        try {
          await _startVideoRecording();
        } catch (_) {
          // Could not record on the open camera: open it afresh.
          if (mounted) await _restartCamera();
        } finally {
          _restartingClip = false;
        }
        return;
      }
      await _restartCamera();
      return;
    }
    // Hold auto-capture off until the new clip is live. Without this the gate
    // can fire in the gap below and stop a clip that has not recorded a single
    // frame — which is how a fast retake produced an empty side video.
    _restartingClip = true;
    try {
      // A clip may still be open if the user backed out of a side without
      // capturing; stopping first is a no-op when there isn't one.
      _clipStartedAt = null;
      await native.stopRecording();
      if (!mounted) return;
      await native.startRecording(audio: _recordAudio);
      _clipStartedAt = DateTime.now();
    } finally {
      _restartingClip = false;
    }
  }

  /// Best-effort start: records a side-specific MP4 capturing how the user
  /// presented the document. If recording fails (e.g. unsupported device),
  /// the still capture flow still works.
  Future<void> _startVideoRecording() async {
    final cameraNotifier = ref.read(cameraNotifierProvider.notifier);
    if (cameraNotifier.isRecordingVideo) return;
    // Frames ride the RECORDING's stream — the camera can't serve a separate
    // image stream while recording, and the side video is not optional.
    // A camera (re)started is judged afresh.
    _colourWatch.reset();
    await cameraNotifier.startVideoRecording(onImage: _onDetectionFrame);
    _clipStartedAt = DateTime.now();
  }

  // ── Auto-capture ───────────────────────────────────────────────────────────
  //
  // Detection is an accelerator, never the only route: the manual shutter stays
  // live. iOS auto-captures off Apple Vision's rectangle detector; Android off
  // on-device text recognition (ML Kit) via the text gate — a document is
  // text-dense, and a valid MRZ is an even stronger signal. If a platform can't
  // detect, nothing below fires and the manual flow is exactly as it was.

  void _onDetectionFrame(CameraImage image) {
    if (!mounted || _isCapturing || _isUploading) return;
    if (_phase != _ScanPhase.cameraFront && _phase != _ScanPhase.cameraBack) {
      return;
    }
    _checkColour(image);
    final now = DateTime.now();
    if (now.difference(_lastDetect) < const Duration(milliseconds: 250)) return;
    _lastDetect = now;
    // iOS: Apple Vision rectangle detector. Android: no rectangle detector in ML
    // Kit, so auto-capture rides on-device TEXT recognition instead — a KYC
    // document is text-dense, and a check-digit-valid MRZ is an even stronger
    // "framed & readable" signal (see _detectFrameText).
    if (Platform.isAndroid) {
      if (_textRecognizer.isBusy) return;
      _detectFrameText(image);
    } else {
      // iOS runs BOTH checks, so a capture clears the same bar as Android:
      // Apple Vision's rectangle detector answers "is it framed like a
      // document", and text recognition answers "is it the RIGHT document" —
      // which geometry alone cannot, since an aspect ratio cannot tell a
      // passport from a driver's licence. It also reads the MRZ ahead of the
      // shutter, so the chip step needs no second scan here either.
      if (!_textRecognizer.isBusy) unawaited(_updateIdentity(image));
      if (_detector.isUnsupported || _detector.isBusy) return;
      _detectFrame(image);
    }
  }

  /// One colour reading, at most every [CameraColourRules.sampleIntervalMs].
  /// Redraws only when what the camera says or allows changes; tells the
  /// journey once, when the feed is found colourless. Reads nothing while the
  /// platform has the check off, and lets go of a reading kept from before.
  void _checkColour(CameraImage image) {
    if (!_colourCheckOn) {
      if (_colourWatch.state != kInitialColourState) {
        _colourWatch.reset();
        setState(() {});
      }
      return;
    }
    if (!_colourWatch.due()) return;
    final held = _colourHolds, none = _noColour;
    final tripped = _colourWatch.add(measureCameraImage(image).reading);
    if (tripped) recordJourneyEvent('camera_no_colour');
    if (held != _colourHolds || none != _noColour) setState(() {});
  }

  /// iOS: recognize text purely to establish identity (and bank the MRZ). The
  /// verdict is consumed by [_detectFrame], which owns the framing decision.
  Future<void> _updateIdentity(CameraImage image) async {
    final controller = ref.read(cameraNotifierProvider.notifier).controller;
    final sensor = controller?.description.sensorOrientation ?? 0;
    final read =
        await _turn.read(_textRecognizer, image, sensorOrientation: sensor);
    final lines = read.lines;
    if (!mounted) return;

    // Nothing readable this frame — leave the verdict UNKNOWN rather than
    // "unidentified". A glossy or badly-lit document that OCR can't read must
    // not become a document iOS refuses to ever capture.
    if (lines.isEmpty) {
      _identity = null;
      return;
    }

    final state = ref.read(kYCNotifierProvider);
    final mrz = extractMrz(lines);
    final wantsMrz = _wantsMrz;
    if (mrz != null && wantsMrz && state.mrzScan == null) {
      ref.read(kYCNotifierProvider.notifier).setMrzScan(mrz, side: _liveSide);
    }
    if (mrz != null && _phase == _ScanPhase.cameraFront) {
      _mrzReadAt = DateTime.now();
    }
    final idType = state.selectedIdType;
    if (idType == null) return;
    final identity = verifyDocumentIdentity(
      lines,
      country: effectiveCountry(ref.read(verificationConfigProvider), state),
      idType: idType.key,
      // The back carries no branding to identify itself by — demanding the
      // front's keywords there meant a PVC back could never auto-capture.
      isBack: _phase == _ScanPhase.cameraBack,
      requireValidMrz: wantsMrz,
      hasValidMrz: mrz != null,
      mrzAlreadyCaptured: state.mrzScan != null,
    );
    _identity = identity;
    _turn.observe(read.turn, identified: identity.identified);
  }

  /// Whether a turned read's [lines] identify the document, for the turn
  /// reader (null when nothing was readable). Same bar as the text gate's.
  bool? _identifiedBy(List<String> lines) {
    if (lines.isEmpty) return null;
    final state = ref.read(kYCNotifierProvider);
    final idType = state.selectedIdType;
    if (idType == null) return null;
    return verifyDocumentIdentity(
      lines,
      country: effectiveCountry(ref.read(verificationConfigProvider), state),
      idType: idType.key,
      isBack: _phase == _ScanPhase.cameraBack,
    ).identified;
  }

  /// Android auto-capture: recognize text on the frame, read the MRZ live (for
  /// passports — it both stores the chip key and triggers capture), and let the
  /// text gate decide when a document is framed steadily enough to shoot.
  Future<void> _detectFrameText(CameraImage image) async {
    // The camera-plugin fallback has no corner detector (only the native
    // camera runs one), so capture keeps its old rules here.
    if (_corners.markUnavailable()) setState(() {});
    final controller = ref.read(cameraNotifierProvider.notifier).controller;
    final sensor = controller?.description.sensorOrientation ?? 0;
    final read =
        await _turn.read(_textRecognizer, image, sensorOrientation: sensor);
    if (!mounted || _isCapturing) return;
    if (read.turn != 0) {
      _turn.observe(read.turn, identified: _identifiedBy(read.lines));
    }
    await _applyTextLines(read.lines);
  }

  /// Same auto-capture decision, fed by the NATIVE camera — which runs ML Kit on
  /// frames it already owns and streams the recognized lines here, so no camera
  /// frame crosses the method channel per tick.
  void _onNativeText(RecognizedFrame frame) {
    if (!mounted || _isCapturing || _isUploading || _restartingClip) return;
    if (!_inCameraPhase) return;
    final cornersChanged = frame.quadSupported
        ? _corners.update(
            frame.quad,
            frame: frame.frameSize,
            visible: _visibleRegion(frame.frameSize),
            guide: _cornerGuide(frame.frameSize),
          )
        : _corners.markUnknown();
    if (cornersChanged) setState(() {});
    // A frame read at a turn other than the one that found the slip was in
    // flight before it was found: it is not evidence against the slip.
    if (!_turn.counts(frame.turn)) return;
    if (frame.turn != 0) {
      _turn.observe(frame.turn, identified: _identifiedBy(frame.lines));
      _turn.syncNative(_nativeCamera);
    }
    unawaited(_applyTextLines(frame.lines, bounds: frame.bounds));
  }

  /// The part of an analysed frame the cover-fitted preview shows.
  Rect _visibleRegion(Size frame) =>
      visibleFrameRegion(frame, _viewfinderSize ?? Size.zero);

  /// The guide the corner gate bounds the document's size by: only a turned
  /// guide, as the React Native SDK passes it. There a slip far bigger than
  /// the guide is running off the picture while the detector finds the table
  /// printed on it. Applied to every document, it also refused an open
  /// passport (the booklet is twice the data page's height) and a card found
  /// with the wallet or hand around it.
  Rect? _cornerGuide(Size frame) => _turn.turned ? _guideInFrame(frame) : null;

  /// The guide as drawn, in an analysed frame's normalised space. Null before
  /// the first layout.
  Rect? _guideInFrame(Size frame) {
    final view = _viewfinderSize;
    final idType = ref.read(kYCNotifierProvider).selectedIdType;
    if (view == null || idType == null) return null;
    final guide = documentGuideRect(
      view,
      _screenGuideAspect(idType),
      band: _guideBand,
    );
    return guideInFrame(guide, view, _visibleRegion(frame));
  }

  /// Applies the corners rule to a gate's verdict, then decides whether to
  /// shoot. A ready verdict that is not acted on releases the gate's latch:
  /// left latched, every later frame read as ready and the first armed one
  /// fired at whatever was in view, framed or not.
  Future<void> _settleGuidance(
    DocumentGuidance guidance, {
    required void Function() resetDwell,
    required void Function() release,
  }) async {
    final gateReady = guidance.framing == DocumentFraming.ready;
    guidance = _corners.apply(guidance, resetDwell: resetDwell);
    if (guidance.framing != _framing || guidance.hint != _hint) {
      setState(() {
        _framing = guidance.framing;
        _hint = guidance.hint;
      });
    }
    // Armed check LAST, so the gates still guide the user during the settle
    // window — they simply may not shoot yet.
    final fire = guidance.framing == DocumentFraming.ready &&
        !_isCapturing &&
        !_colourHolds &&
        _autoCaptureArmed;
    if (gateReady && !fire) release();
    if (fire) await _onCapture();
  }

  /// Turns one frame's recognized lines into framing guidance, storing a valid
  /// MRZ on the way through (the chip key), and fires auto-capture when the gate
  /// says the document has been held steady enough.
  Future<void> _applyTextLines(List<String> lines, {Rect? bounds}) async {
    final state = ref.read(kYCNotifierProvider);
    final onBack = _phase == _ScanPhase.cameraBack;
    if (!onBack) {
      final words = wordsOf(lines);
      if (words.length >= (_frontWords?.length ?? 0) * 0.7) _frontWords = words;
    } else if (stillSameFace(_frontWords, lines)) {
      // Asked for the back and still shown the front: say so, never shoot it.
      _textGate.reset();
      await _settleGuidance(
        const DocumentGuidance(DocumentFraming.adjust, DocumentHint.showBack),
        resetDwell: _textGate.reset,
        release: _textGate.release,
      );
      return;
    }
    final mrz = extractMrz(lines);
    final wantsMrz = _wantsMrz;
    if (mrz != null && wantsMrz && state.mrzScan == null) {
      ref.read(kYCNotifierProvider.notifier).setMrzScan(mrz, side: _liveSide);
    }

    final idType = state.selectedIdType;
    if (idType == null) return;
    if (kDebugMode && mrz != null && state.mrzScan == null) {
      debugPrint('[Verification] MRZ read live during framing');
    }
    final guidance = _textGate.update(
      lines,
      country: effectiveCountry(ref.read(verificationConfigProvider), state),
      idType: idType.key,
      // The back carries no branding to identify itself by — demanding the
      // front's keywords there meant a PVC back could never auto-capture.
      isBack: _phase == _ScanPhase.cameraBack,
      textBounds: bounds,
      // The chip step reads the MRZ off this capture, so don't shoot a frame
      // whose MRZ we couldn't read — that is what forced a second scan.
      requireMrz: wantsMrz,
      // This frame's MRZ vs the session's: a stored MRZ satisfies the chip
      // step, but only a legible one right now justifies shooting instantly.
      hasValidMrz: mrz != null,
      mrzAlreadyCaptured: state.mrzScan != null,
    );
    await _settleGuidance(
      guidance,
      resetDwell: _textGate.reset,
      release: _textGate.release,
    );
  }

  /// True when the selected ID carries an MRZ we want to read (a chip-capable
  /// document with NFC enabled) — the passport case.
  bool get _wantsMrz {
    final idType = ref.read(kYCNotifierProvider).selectedIdType;
    return idType != null &&
        idType.supportsNfc &&
        ref.read(verificationConfigProvider).nfc?.enabled == true;
  }

  Future<void> _detectFrame(CameraImage image) async {
    final detection = await _detector.detect(image);
    if (!mounted) return;
    var quad = detection?.quad;
    var box = detection?.box;
    // An open passport: the detector finds the whole booklet, and a fresh MRZ
    // says the data page is the one in the guide. Judge the page, not the
    // booklet (services/document_open_passport.dart).
    if (detection != null) {
      final guide = _guideInFrame(detection.frameSize);
      final page = openPassportPage(
        idType: ref.read(kYCNotifierProvider).selectedIdType?.key ?? '',
        isBack: _phase == _ScanPhase.cameraBack,
        found: quad,
        guide: guide,
        mrzReadAt: _mrzReadAt,
        identified: _identity?.identified == true,
        now: DateTime.now(),
      );
      if (page != null) {
        quad = quadOfRect(page);
        box = boxOfRect(
          page,
          aspect: _gate.expectedAspect,
          confidence: box?.confidence ?? 1,
        );
      }
    }
    final cornersChanged = detection == null
        ? (_detector.isUnsupported
            ? _corners.markUnavailable()
            : _corners.markUnknown())
        : detection.quadSupported
            ? _corners.update(
                quad,
                frame: detection.frameSize,
                visible: _visibleRegion(detection.frameSize),
                guide: _cornerGuide(detection.frameSize),
              )
            : _corners.markUnknown();
    if (cornersChanged) setState(() {});
    var guidance = _gate.update(
      box,
      brightness: detection?.brightness ?? 0.5,
    );

    // Framed like a document, but text recognition says it is not the document
    // the user picked — hold, and say why. A null verdict means identity could
    // not be established at all this frame, which must not block the shot.
    final identity = _identity;
    if (guidance.framing == DocumentFraming.ready &&
        identity != null &&
        !identity.identified) {
      guidance = DocumentGuidance(
        identity.hint == DocumentHint.wrongDocument
            ? DocumentFraming.wrongShape
            : DocumentFraming.adjust,
        identity.hint,
      );
      // The gate latched on its ready verdict, which is not being acted on.
      _gate.release();
    }

    await _settleGuidance(
      guidance,
      resetDwell: _gate.reset,
      release: _gate.release,
    );
  }

  /// Stops the active recording and stores the file path for the side
  /// currently being captured. Returns silently if no recording is active.
  /// The video is compressed later, at upload time, under the loading state.
  Future<void> _stopAndStoreVideoForCurrentSide() async {
    _clipStartedAt = null;
    final String? path;
    final native = _nativeCamera;
    if (native != null) {
      path = await native.stopRecording();
    } else {
      final cameraNotifier = ref.read(cameraNotifierProvider.notifier);
      path = cameraNotifier.isRecordingVideo
          ? await cameraNotifier.stopVideoRecording()
          : null;
    }
    if (kDebugMode) {
      debugPrint('[Verification] side clip stored: phase=$_phase path=$path');
    }
    // Stored even when null: this shot has no clip, and a clip from an earlier
    // try at the side (one that ended before a failed shot) is not this one's.
    if (_phase == _ScanPhase.cameraFront) {
      _frontVideoPath = path;
    } else if (_phase == _ScanPhase.cameraBack) {
      _backVideoPath = path;
    }
  }

  // ── Phase helpers ──────────────────────────────────────────────────────────

  bool get _needsBack {
    final cfg = ref.read(kYCNotifierProvider).selectedIdType;
    return cfg?.scanSides == ScanSides.frontAndBack;
  }

  /// Clears the auto-capture latch so the next side (or a retake) starts a
  /// fresh dwell instead of inheriting the previous shot's "already fired".
  /// How long after the camera appears before auto-capture may fire.
  ///
  /// Without it the shutter can go the instant a document drifts through the
  /// frame — before the user has the phone where they want it — and the photo
  /// they get is the one they were still lining up. The gates' own stability
  /// dwell (~700ms) is about holding STILL, which is a different thing from
  /// giving someone time to get into position.
  static const _settleDelay = Duration(milliseconds: 2500);

  DateTime? _armedAt;

  /// The back followed the front with no tap: waiting for it to be turned
  /// over. Played IN the camera's frame: the camera keeps running from the
  /// front to the back, and the frame's own sample turns over where it stands
  /// (DocumentGhost.turnFrom). It used to be a separate card over a dimmed
  /// camera, and the back's sample was then hidden for the back's scan (user,
  /// 2026-11-18: one movement, and the frame shows where the back goes).
  bool _turningOver = false;
  Timer? _turnOverTimer;

  /// What the front said, so a back that reads the same can be told from it.
  Set<String>? _frontWords;

  /// False while the camera is still settling — the gates keep measuring and
  /// guiding, they just may not pull the trigger yet.
  bool get _autoCaptureArmed {
    final armed = _armedAt;
    final now = DateTime.now();
    return !_turningOver &&
        armed != null &&
        now.difference(armed) >= _settleDelay &&
        // And never before the side's clip is long enough to be checked.
        recordingShortBy(_clipStartedAt, now) == Duration.zero;
  }

  void _resetAutoCapture() {
    _armedAt = DateTime.now();
    _gate.reset();
    _textGate.reset();
    _corners.reset();
    _mrzReadAt = null;
    _turn.reset();
    _turn.syncNative(_nativeCamera);
    if (_framing != DocumentFraming.none || _hint != DocumentHint.searching) {
      setState(() {
        _framing = DocumentFraming.none;
        _hint = DocumentHint.searching;
      });
    }
  }

  void _setPhase(_ScanPhase phase) {
    setState(() => _phase = phase);
    // Keep the parent step header title in sync.
    final phaseStr = switch (phase) {
      _ScanPhase.cameraFront => 'camera',
      _ScanPhase.frontPreview => 'front_preview',
      _ScanPhase.cameraBack => 'camera_back',
      _ScanPhase.review => _handingOver ? 'checking' : 'review',
    };
    ref.read(kYCNotifierProvider.notifier).setDocReviewPhase(phaseStr);
    if (phase == _ScanPhase.review) unawaited(_takeSilentFrontFrame());
  }

  // ── Silent capture ─────────────────────────────────────────────────────────
  //
  // One unposed frame per review: every side is captured, so the rear camera
  // is released and the front one opened headless (services/
  // silent_front_camera.dart) while the person looks at their photo. A retake
  // reopens the rear camera through _resumeCaptureForSide, which waits for this
  // to finish first. Best-effort throughout: a lost frame costs a photo only.
  // A face capture, so it is taken only once biometric consent allows it
  // (config/silent_capture_consent.dart).

  Future<void> _takeSilentFrontFrame() async {
    final notifier = ref.read(kYCNotifierProvider.notifier);
    if (_uploadOnly || _silentGrab != null || !notifier.canCaptureSilently) {
      return;
    }
    _silentCancelled = false;
    bool cancelled() => _silentCancelled || !mounted;
    final grab = () async {
      final sessionId = ref.read(kYCNotifierProvider).sessionId;
      final allowed = await consentAllowsSilentCapture(
        check: () => notifier.api.biometricConsentCheck({
          if (sessionId != null) 'sessionId': sessionId,
          'step': 'selfie',
        }),
        agreedInFlow: hasAgreedInFlow(notifier, sessionId),
      );
      if (!allowed || cancelled()) return;
      await _releaseRearCamera();
      if (cancelled()) return;
      await notifier.captureSilently(
        grab: () => grabSilentFrontFrame(cancelled: cancelled),
        moment: SilentCaptureMoment.document,
      );
    }();
    _silentGrab = grab;
    try {
      await grab;
    } catch (_) {
      // Silent by contract.
    } finally {
      if (identical(_silentGrab, grab)) _silentGrab = null;
    }
  }

  /// Closes the rear camera for the review. The next camera phase reopens it
  /// (_resumeCaptureForSide finds no native camera and restarts).
  Future<void> _releaseRearCamera() async {
    final native = _nativeCamera;
    if (native != null) {
      if (mounted) {
        setState(() {
          _nativeCamera = null;
          _nativeTextureId = null;
          _torchOn = false;
        });
      }
      await native.dispose();
      return;
    }
    if (!mounted) return;
    await ref.read(cameraNotifierProvider.notifier).release();
    if (mounted && _torchOn) setState(() => _torchOn = false);
  }

  // ── Capture (still photo, then crop to card region) ───────────────────────

  Future<void> _onCapture() async {
    if (_isCapturing) return;
    // Read at press time too: a shutter drawn enabled a frame ago must not take
    // a document whose corners have since gone out of view, or through a
    // camera that has since been found to show no colour.
    if (_corners.blocksCapture || _colourHolds) return;
    // The shutter waits for the side's clip as auto-capture does, and the photo
    // is taken at the end of the wait, so it is still the clip's last moment.
    final short = recordingShortBy(_clipStartedAt, DateTime.now());
    if (short > Duration.zero) {
      setState(() => _isCapturing = true);
      await Future<void>.delayed(short);
      if (!mounted) return;
      // The side was left, or its corners went out of view, while waiting.
      if (!_inCameraPhase || _corners.blocksCapture || _colourHolds) {
        setState(() => _isCapturing = false);
        return;
      }
    }
    // The corners that allowed this photo, taken now: frames keep arriving
    // while the still is being taken.
    final cropQuad = _corners.cropQuad;
    final cropFrame = _corners.cropFrame;
    setState(() => _isCapturing = true);

    try {
      final Uint8List? bytes;
      final native = _nativeCamera;
      if (native != null) {
        // Shoot first: the native still is an independent ImageCapture use case,
        // so nothing has to be torn down for it and the clip ends up covering
        // the moment of capture.
        bytes = await native.captureStill(
          quality: CaptureConfig.documentCaptureHandoverQuality,
        );
        if (!mounted) return;
        await _stopAndStoreVideoForCurrentSide();
      } else {
        // Plugin path: stop recording first — `takePicture` cannot run
        // concurrently with video recording on Android.
        await _stopAndStoreVideoForCurrentSide();
        if (!mounted) return;
        bytes = await ref.read(cameraNotifierProvider.notifier).captureImage();
      }
      if (!mounted || bytes == null) {
        if (mounted) _abortCapture();
        return;
      }

      // Crop the full camera frame down to the card-guide rectangle.
      // viewW = screen width minus the bottom sheet's 16 px left+right padding;
      // viewH is the shared constant the viewfinder is built from.
      // The crop writes the photo that is uploaded, once, at the document
      // quality and inside the size limit (encodeDocumentStill). A large
      // maxBytes keeps its size loop from compressing it again.
      final idType = ref.read(kYCNotifierProvider).selectedIdType!;
      // Measured during build; the fallback only covers a capture fired before
      // the first layout, which the shutter and the gate both make impossible.
      // It mirrors the full-screen layout, so even that path crops the region
      // the user actually framed.
      final view = _viewfinderSize ?? MediaQuery.of(context).size;
      // With the corners known, crop to the document itself plus the bleed,
      // so nothing past a corner (the MRZ) is lost to the guide rectangle.
      Uint8List? quadCrop;
      if (cropQuad != null && cropFrame != null) {
        try {
          quadCrop =
              await cropToDocumentQuad(bytes, cropQuad, frameSize: cropFrame);
        } catch (_) {
          quadCrop = null; // the guide crop below
        }
        if (!mounted) return;
      }
      final framedRaw = quadCrop ??
          await cropCardRegionBytes(
            bytes,
            viewW: view.width,
            viewH: view.height,
            // Mirror the guide as drawn so the crop matches what the user framed —
            // taller for passports so the bottom MRZ band isn't cut off, upright
            // in its band for a turned NIN slip.
            aspect: _screenGuideAspect(idType),
            band: _guideBand,
            maxBytes:
                1 << 24, // 16 MB — effectively "don't degrade while cropping"
          );
      if (!mounted) return;
      // A slip framed upright is turned back to landscape here, so the review,
      // the upload and the server all see an ordinary slip.
      // Not compressed again: the crop above already wrote it for upload.
      final cropped =
          await rotateJpegClockwise(framedRaw, _turn.captureUndoDegrees);
      if (!mounted) return;
      // The camera's own details (EXIF), read from the whole still before the
      // crop dropped them, kept for the side's upload (services/file_metadata).
      rememberFileMetadata(cropped, originalFileMetadata(bytes));

      // A side taken shows the liveness step's tick in the frame for a moment,
      // is felt and is announced (2026-12-02), before the flow moves on.
      setState(() => _sideCaptured = true);
      await Future<void>.delayed(kCapturedTickDuration);
      if (!mounted) return;
      setState(() => _sideCaptured = false);
      // Left during the tick (Back): the photo is not handed on.
      if (!_inCameraPhase) {
        _resetAutoCapture();
        setState(() => _isCapturing = false);
        return;
      }

      if (_phase == _ScanPhase.cameraFront) {
        setState(() {
          _frontBytes = cropped;
          _frontSource = DocumentSideSource.camera;
          _frontCapture = UploadCapture.camera;
          _isCapturing = false;
        });
        _maybeReadMrz([bytes, cropped], side: 'front');
        _resetAutoCapture();
        _afterSide(isBack: false);
      } else {
        setState(() {
          _backBytes = cropped;
          _backSource = DocumentSideSource.camera;
          _backCapture = UploadCapture.camera;
          _isCapturing = false;
        });
        _resetAutoCapture();
        _afterSide(isBack: true);
      }
    } catch (_) {
      if (mounted) _abortCapture();
    }
  }

  /// Recovers from a shot that produced nothing.
  ///
  /// The gate LATCHED when it fired, so it must be reset or the next frame
  /// re-triggers capture — on the plugin path that was hidden (a failed capture
  /// also killed the frame stream), but the native camera's analysis stream
  /// keeps running, which would turn a single failure into a capture loop.
  void _abortCapture() {
    _resetAutoCapture();
    setState(() => _isCapturing = false);
    // The side clip was closed before the shot — start a fresh one so a retry
    // still records the side. (The plugin path restores its own recording
    // through _restartCamera.) Only while a camera phase is actually on screen:
    // a capture that failed because the screen was leaving would otherwise open
    // a clip nothing will ever record into.
    final native = _nativeCamera;
    if (native != null && _inCameraPhase) {
      unawaited(native
          .startRecording(audio: _recordAudio)
          .then((_) => _clipStartedAt = DateTime.now()));
    }
  }

  // ── MRZ (chip key) read off the captured photo ──────────────────────────────
  //
  // The eMRTD chip's BAC key IS the printed MRZ, and the photo page the user
  // just captured already contains it — so we read it here rather than making
  // the chip step run a second camera pass. Merging the two is the whole point:
  // scanning the same document twice is a step users shouldn't have to take.
  //
  // Best-effort by contract: the chip step falls back to its own scanner when
  // this finds nothing (a gallery photo cropped past the MRZ band, a blurry
  // capture), and a failure here never blocks document capture.

  /// Reads the chip key off the photo just taken, when the live pass didn't
  /// already have it.
  ///
  /// [candidates] are tried in order — the FULL still first, then the cropped
  /// one. The crop is taken to the guide rectangle, so a document framed a
  /// little low loses its MRZ band to the crop while the full frame still has
  /// it; trying only the crop threw away the better image. Whichever hits
  /// first wins, and failing both simply leaves the chip step to scan for
  /// itself, exactly as before.
  /// Moved on by a retake of that side, so a photo-page read still running
  /// for the photo it replaced cannot land after the retake cleared the code.
  /// Per side: retaking the back must not throw away the front's read.
  final Map<String, int> _mrzReadGeneration = {'front': 0, 'back': 0};

  /// Moves the read guard on for each retaken side.
  void _supersedeMrzReads(List<String> sides) {
    for (final side in sides) {
      _mrzReadGeneration[side] = (_mrzReadGeneration[side] ?? 0) + 1;
    }
  }

  /// The side the live camera frames show, for a code read off them.
  String get _liveSide => _phase == _ScanPhase.cameraBack ? 'back' : 'front';

  /// [side] is the capture the [candidates] are of, recorded with the code so
  /// a retake of the other side keeps it.
  void _maybeReadMrz(List<Uint8List> candidates, {required String side}) {
    final state = ref.read(kYCNotifierProvider);
    final idType = state.selectedIdType;
    if (idType == null || !idType.supportsNfc) return;
    if (ref.read(verificationConfigProvider).nfc?.enabled != true) return;
    if (state.mrzScan != null) return; // already have one

    // Captured now: the read can outlive this screen (on Android the fetched
    // text model makes it slower than a tap on Continue, so the chip step
    // mounted with no MRZ and opened its own camera), and `ref` is unusable
    // once the screen is disposed. The notifier belongs to the flow, so a late
    // result still reaches the chip step, which switches over when it lands.
    final notifier = ref.read(kYCNotifierProvider.notifier);
    // A retake while this runs makes its answer the old photo's.
    final generation = _mrzReadGeneration[side];
    unawaited(() async {
      final recognizer = TextRecognitionService();

      // The MRZ band, enlarged, tried FIRST. A general text recogniser handed a
      // whole data page competes with the printed fields, the portrait and the
      // security pattern; handed just the strip it needs, at a workable pixel
      // height, OCR-B reads far more reliably. Failing to produce the crop is
      // not a failure — the full frames below still get their turn.
      final ordered = <Uint8List>[];
      for (final bytes in candidates) {
        try {
          final band = await cropMrzBand(bytes);
          if (band != null) ordered.add(band);
        } catch (_) {
          // Never fatal — the full frames below still get their turn.
        }
      }
      ordered.addAll(candidates);

      for (final bytes in ordered) {
        try {
          final lines = await recognizer.recognizeBytes(bytes);
          if (lines.isEmpty) continue;
          final scan = extractMrz(lines);
          if (scan == null) {
            if (kDebugMode) {
              // Widths only: the text itself is a document's personal data.
              debugPrint(
                  '[Verification] MRZ: ${lines.length} lines, no valid zone, '
                  'widths ${lines.map((l) => sanitizeMrzLine(l).length).toList()}');
            }
            continue;
          }
          if (generation != _mrzReadGeneration[side]) return;
          if (kDebugMode) {
            debugPrint('[Verification] MRZ read from captured photo');
          }
          notifier.setMrzScan(scan, side: side);
          return;
        } catch (_) {
          // Never surfaces — the chip step's own scanner is the fallback.
        }
      }
      if (kDebugMode) {
        debugPrint(
            '[Verification] MRZ: not found in the capture — chip step will '
            'need its own scan');
      }
    }());
  }

  // ── Upload from gallery (opens interactive cropper before storing) ───────────

  /// Why the last pick could not be used. Shown by the upload-only view, which
  /// has no other way through; the camera path keeps its shutter either way.
  String? _pickError;

  /// The text key of the line shown when a picked photo cannot be read.
  static const _kPickErrorMessage =
      'uploadDocument.pick.photoUnreadableCapture';

  Future<void> _onUpload() async {
    if (_isCapturing || _isUploading) return;

    final Uint8List rawBytes;
    String? pickedName;
    try {
      final picker = ImagePicker();
      final picked =
          await picker.pickImage(source: ImageSource.gallery, imageQuality: 90);
      if (picked == null || !mounted) return;
      rawBytes = await picked.readAsBytes();
      pickedName = picked.name;
    } catch (_) {
      if (mounted) {
        setState(
            () => _pickError = context.verificationText(_kPickErrorMessage));
      }
      return;
    }
    if (!mounted) return;
    if (_pickError != null) setState(() => _pickError = null);

    // The cropper's route sits outside the flow, so it is handed the flow's
    // Theme (the workflow's colours) and scope (its texts).
    final flowTheme = Theme.of(context);
    final flowScope = flowScopeOf(context);
    final idType = ref.read(kYCNotifierProvider).selectedIdType;
    final cropped = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => inFlowScope(
          flowScope,
          Theme(
              data: flowTheme,
              child: DocumentCropperScreen(
                imageBytes: rawBytes,
                aspect: idType == null
                    ? kCardGuideAspect
                    : documentGuideAspect(idType),
                documentLabel: idType?.labelIn(context.verificationText),
              )),
        ),
      ),
    );
    if (!mounted || cropped == null) return; // user cancelled

    setState(() => _isCapturing = true);
    try {
      // Stop and discard the in-progress recording — a gallery photo is not
      // a representation of what the camera was filming. Upload-only has no
      // camera at all, so there is nothing to stop.
      final native = _nativeCamera;
      _clipStartedAt = null;
      if (native != null) {
        await native.stopRecording();
      } else if (!_uploadOnly) {
        final cameraNotifier = ref.read(cameraNotifierProvider.notifier);
        if (cameraNotifier.isRecordingVideo) {
          await cameraNotifier.stopVideoRecording();
        }
      }
      if (!mounted) return;

      // A gallery photo is still an OCR document — compress conservatively.
      final compressed = await compressDocumentImage(cropped);
      if (!mounted) return;
      // The picked photo's own details, read from it before the crop and the
      // compression dropped them (services/file_metadata).
      rememberFileMetadata(compressed, originalFileMetadata(rawBytes, name: pickedName));

      if (_phase == _ScanPhase.cameraFront) {
        setState(() {
          _frontBytes = compressed;
          _frontSource = DocumentSideSource.upload;
          _frontCapture = UploadCapture.upload;
          _frontVideoPath = null;
          _isCapturing = false;
        });
        _maybeReadMrz([compressed], side: 'front');
        _resetAutoCapture();
        _afterSide(isBack: false);
      } else {
        setState(() {
          _backBytes = compressed;
          _backSource = DocumentSideSource.upload;
          _backCapture = UploadCapture.upload;
          _backVideoPath = null;
          _isCapturing = false;
        });
        _resetAutoCapture();
        _afterSide(isBack: true);
      }
    } catch (_) {
      if (mounted) {
        _resetAutoCapture();
        setState(() {
          _isCapturing = false;
          _pickError = context.verificationText(_kPickErrorMessage);
        });
      }
    }
  }

  // ── Navigation between phases ──────────────────────────────────────────────

  /// A Sandbox sample stands in for this side, or, picked for an ID card's
  /// front, for both sides at once. Its bytes are the photo, not encoded
  /// again, so the upload still knows them as the sample
  /// (config/sample_documents.dart). Then on as after any picked photo.
  void _takeSamples(List<PickedSample> picked) {
    if (picked.isEmpty || !mounted) return;
    final isBack = _phase == _ScanPhase.cameraBack;
    final both = !isBack && _needsBack && picked.length > 1;
    setState(() {
      _pickError = null;
      if (isBack) {
        _backBytes = picked.first.bytes;
        _backSource = DocumentSideSource.upload;
        _backCapture = UploadCapture.upload;
        _backVideoPath = null;
      } else {
        _frontBytes = picked.first.bytes;
        _frontSource = DocumentSideSource.upload;
        _frontCapture = UploadCapture.upload;
        _frontVideoPath = null;
      }
      if (both) {
        _backBytes = picked[1].bytes;
        _backSource = DocumentSideSource.upload;
        _backCapture = UploadCapture.upload;
        _backVideoPath = null;
      }
    });
    _afterSide(isBack: isBack || both);
  }

  /// "Use a sample document" for the side on screen: Sandbox only, nothing elsewhere.
  Widget _sampleOffer(IdTypeConfig idTypeConfig) {
    final isBack = _phase == _ScanPhase.cameraBack;
    return SampleDocumentAction(
      type: isBack ? MediaType.documentBack : MediaType.documentFront,
      passport: isPassportIdType(idTypeConfig.key),
      withBack: !isBack && _needsBack,
      disabled: _isCapturing,
      onPick: _takeSamples,
    );
  }

  /// Where a captured side leads. `documentReview` decides whether a scan stops
  /// on a screen first; see config/document_capture_methods.dart.
  void _afterSide({required bool isBack}) {
    final next = afterDocumentCapture(
      documentReview: ref.read(verificationConfigProvider).documentReview,
      isBack: isBack,
      twoSided: _needsBack,
      front: _frontSource,
      back: _backSource,
      hasBack: _backBytes != null,
    );
    switch (next) {
      case AfterDocumentCapture.previewFront:
        _setPhase(_ScanPhase.frontPreview);
      case AfterDocumentCapture.scanBack:
        // Nothing was tapped, so they are still holding up the front.
        _beginTurnOver();
        _proceedToBack();
      case AfterDocumentCapture.review:
        _setPhase(_ScanPhase.review);
      case AfterDocumentCapture.handOver:
        _handingOver = true;
        _setPhase(_ScanPhase.review);
        unawaited(_onContinue());
    }
  }

  /// Something needs the person after all, so the review comes back.
  void _stopHandover() {
    if (!_handingOver) return;
    _handingOver = false;
    ref.read(kYCNotifierProvider.notifier).setDocReviewPhase('review');
  }

  String? _specimenCountryCode() {
    final code = effectiveCountry(
        ref.read(verificationConfigProvider), ref.read(kYCNotifierProvider));
    return code.isEmpty ? null : code;
  }

  String? _specimenCountry() {
    final code = _specimenCountryCode();
    return code == null ? null : context.countryName(code);
  }

  /// Holds auto-capture and the shutter, and asks for the back in the frame.
  void _beginTurnOver() {
    _turnOverTimer?.cancel();
    _turnOverTimer = Timer(kTurnOverHold, _endTurnOver);
    setState(() => _turningOver = true);
  }

  void _endTurnOver() {
    _turnOverTimer?.cancel();
    if (!mounted) return;
    setState(() => _turningOver = false);
    _resetAutoCapture();
  }

  void _proceedToBack() {
    _setPhase(_ScanPhase.cameraBack);
    unawaited(_resumeCaptureForSide());
  }

  /// Reports a denied camera permission to onError exactly once (deferred so it
  /// runs after the current build).
  void _reportCameraPermissionDenied(String? message) {
    if (_cameraPermissionReported) return;
    _cameraPermissionReported = true;
    final error = VerificationError(
      code: 'camera_permission_denied',
      message: message ??
          'Camera access is required to photograph your document. Please allow camera access, or upload a photo instead.',
    );
    WidgetsBinding.instance
        .addPostFrameCallback((_) => widget.onError?.call(error));
  }

  // Both retakes drop the capture check's findings: a new photo is a new
  // question, so the next Continue uploads and checks it again. (A new capture
  // can only follow one of these, so they are the one place to clear it.)

  void _retakeFront() {
    // The photo page's code goes with the photo: a retake may be of another
    // document, whose chip the old key would not unlock. This retake drops
    // BOTH photos, so the code goes whichever side it was read from.
    _supersedeMrzReads(const ['front', 'back']);
    ref.read(kYCNotifierProvider.notifier).clearMrzScan();
    setState(() {
      _restored = false;
      _frontBytes = null;
      _backBytes = null;
      _frontSource = null;
      _backSource = null;
      _frontCapture = null;
      _backCapture = null;
      _frontVideoPath = null;
      _backVideoPath = null;
      _uploadError = null;
      _captureProblems = const [];
    });
    _setPhase(_ScanPhase.cameraFront);
    unawaited(_resumeCaptureForSide());
  }

  void _retakeBack() {
    // An ID card's zone is on its back. Only the back is photographed again,
    // so a code read off the kept front stays.
    _supersedeMrzReads(const ['back']);
    ref.read(kYCNotifierProvider.notifier).clearMrzScan(retakenSide: 'back');
    setState(() {
      _restored = false;
      _backBytes = null;
      _backSource = null;
      _backCapture = null;
      _backVideoPath = null;
      _uploadError = null;
      _captureProblems = const [];
    });
    _setPhase(_ScanPhase.cameraBack);
    unawaited(_resumeCaptureForSide());
  }

  // ── Continue — upload to /api/v1/upload, then advance ────────────────────

  Future<void> _onContinue() async {
    if (_isUploading || _frontBytes == null) return;
    // A restored review's sides are already uploaded and their ids restored.
    if (_restored) {
      _advance();
      return;
    }

    setState(() {
      _isUploading = true;
      _uploadError = null;
      _uploadRetryInfo = null;
      _captureProblems = const [];
    });

    void onRetry(int attempt, int total) {
      if (mounted) {
        setState(() => _uploadRetryInfo = (attempt: attempt, total: total));
      }
    }

    try {
      final notifier = ref.read(kYCNotifierProvider.notifier);
      final api = notifier.api;

      // Each side's still, then that capture's own recording: every document
      // id is cleared first, so a side with no recording of its own submits
      // none (config/document_recordings.dart). Each side's capture check
      // starts the moment the side is stored, so it runs alongside the uploads
      // still to come; they are awaited together below. A check never throws,
      // so one left behind by an early return costs nothing.
      final checks = <Future<DocumentCaptureCheckResult?>>[];
      final completed = await uploadDocumentSides(
        sides: [
          DocumentSideUpload(
            side: 'front',
            still: _frontBytes!,
            recording: _frontVideoPath,
            source: _frontCapture,
          ),
          if (_backBytes != null)
            DocumentSideUpload(
              side: 'back',
              still: _backBytes!,
              recording: _backVideoPath,
              source: _backCapture,
            ),
        ],
        clearDocumentMedia: notifier.clearDocumentMedia,
        // Retried on transient failures: network / timeout / 5xx.
        uploadStill: (side) => withRetry(
          () => api.upload(
            side.still,
            'image/jpeg',
            side.side == 'back'
                ? MediaType.documentBack
                : MediaType.documentFront,
            capture: side.source,
          ),
          onRetry: onRetry,
        ),
        // Best-effort: sent as it is when small, else shrunk; skipped only
        // when it is empty, nothing under Core's limit could be made of it, or
        // its upload fails after retries (media_compress_service.dart).
        uploadRecording: (side, path) async {
          final prepared = await prepareVideo(
            path,
            label: 'document ${side.side} video',
          );
          if (!mounted) return null;
          // An empty clip is simply no clip, and uploading zero bytes would be
          // worse than omitting it.
          if (prepared == null || prepared.bytes.isEmpty) {
            throw const _EmptyClip();
          }
          final bytes = prepared.bytes;
          return withRetry(
            () => api.upload(
              bytes,
              'video/mp4',
              side.side == 'back'
                  ? MediaType.documentBackVideo
                  : MediaType.documentFrontVideo,
            ),
          );
        },
        onStill: (side, mediaId) {
          notifier.setDocumentMediaId(mediaId, side: side);
          // The front uploads first, so the back's check can name it.
          final front = side == 'back'
              ? ref.read(kYCNotifierProvider).mediaIds.documentFront
              : null;
          checks.add(_checkSide(api, mediaId, side, frontMediaId: front));
        },
        onRecording: (side, mediaId) => notifier.setMediaId(
          side == 'back' ? 'documentBackVideo' : 'documentFrontVideo',
          mediaId,
        ),
        active: () => mounted,
      );
      if (!completed) return;

      // Bounded by each check's own timeout, and an unanswered check is no
      // problem, so this can only ever ask for a retake.
      final results = await Future.wait(checks);
      _adoptChipAccess(notifier, results);
      // Whose accent the liveness voice speaks: the holder's, where the
      // document names a nationality other than its own country (a residence
      // card). Set even to null, so a retaken document never keeps another's.
      notifier.setHolderNationality(holderNationality(results));
      final problems = captureCheckProblems(results);
      if (!mounted) return;
      if (problems.isNotEmpty) {
        // On the drop-off journey: the first problem, the one a retake fixes first.
        recordJourneyEvent('capture_rejected',
            detail: captureRejectionDetail(problems.first.kind));
        // Stay on the review. The uploads are kept: "Continue anyway" advances
        // without sending them again.
        _stopHandover();
        setState(() {
          _isUploading = false;
          _uploadRetryInfo = null;
          _captureProblems = problems;
          _detectedCountry = detectedIssuingCountry(results);
        });
        // Another country is asked in its own sheet, over the review.
        if (isWrongCountry(problems)) unawaited(_openWrongCountrySheet());
        return;
      }
      // "Checking your {document}" turns into a tick before the step moves
      // on (config/check_passed_hold.dart); the review's Continue goes at once.
      if (_handingOver) {
        setState(() => _checkPassed.start(() {
              if (mounted) _advance();
            }));
      } else {
        _advance();
      }
    } on VerificationApiException catch (e) {
      if (!mounted) return;
      // Retries exhausted — show the inline error AND report a typed error.
      final verificationError = mapToVerificationError(e,
          context: ErrorContext.upload, t: ref.read(verificationTextProvider));
      _stopHandover();
      setState(() {
        _isUploading = false;
        _uploadRetryInfo = null;
        _uploadError = verificationError.message;
      });
      widget.onError?.call(verificationError);
      _showUploadError(e);
    } catch (e) {
      if (!mounted) return;
      final verificationError = mapToVerificationError(e,
          context: ErrorContext.upload, t: ref.read(verificationTextProvider));
      _stopHandover();
      setState(() {
        _isUploading = false;
        _uploadRetryInfo = null;
        _uploadError = verificationError.message;
      });
      widget.onError?.call(verificationError);
      _showUploadError(e);
    }
  }

  /// The failure in the upload error sheet, over the review as it was left
  /// (its photos and the inline error kept): Try again sends the same sides.
  void _showUploadError(Object error) {
    unawaited(showUploadErrorSheet(
      context,
      error,
      onRetry: () {
        if (mounted) _onContinue();
      },
    ));
  }

  /// The chip's access key the check read off the zone, taken as the photo
  /// page's code when the device's own read missed it (it often does on a
  /// hand-held photo), so the chip step goes straight to the read. Only for a
  /// chip-capable ID with the chip step on, as [_maybeReadMrz]; an on-device
  /// read already held is kept, and a retake drops either.
  void _adoptChipAccess(
    VerificationNotifier notifier,
    List<DocumentCaptureCheckResult?> results,
  ) {
    if (!_wantsMrz) return;
    final read = chipAccessRead(
      results,
      passport: isPassportId(ref.read(kYCNotifierProvider).selectedIdType?.key),
    );
    if (read != null) notifier.adoptCheckedMrzScan(read.scan, side: read.side);
  }

  /// Asks the server whether it can read one uploaded side. Resolves to null
  /// on any failure (see [VerificationApiService.checkDocumentCapture]).
  Future<DocumentCaptureCheckResult?> _checkSide(
    VerificationApiService api,
    String mediaId,
    String side, {
    String? frontMediaId,
  }) {
    final config = ref.read(verificationConfigProvider);
    final state = ref.read(kYCNotifierProvider);
    final idType = state.selectedIdType?.key;
    if (idType == null) return Future.value(null);
    // On a business flow the document is the APPLICANT's own ID, and that
    // submission carries the mapped applicant workflow and no session (the
    // session belongs to the business application). The check mirrors it, so
    // the photo is judged by the workflow that will decide it.
    final applicantLeg =
        isBusinessApplication(config.subjectType, config.scope);
    return api.checkDocumentCapture(
      mediaId: mediaId,
      side: side,
      country: effectiveCountry(config, state),
      idType: idType,
      workflowId: applicantLeg ? config.applicantWorkflowId : config.workflowId,
      sessionId: applicantLeg ? null : state.sessionId,
      frontMediaId: frontMediaId,
    );
  }

  /// Leaves the step. A clean Continue and "Continue anyway" both come through
  /// here, so both take nextStep's route (which also commits a multi-ID check).
  void _advance() {
    final notifier = ref.read(kYCNotifierProvider.notifier);
    final idType = ref.read(kYCNotifierProvider).selectedIdType;
    final front = _frontBytes;
    // Kept on a multi-ID flow only, so Back into this ID reopens this review.
    if (idType != null && front != null) {
      notifier.keepDocumentPreview(DocumentCapturePreview(
        idType: idType.key,
        front: front,
        back: _backBytes,
        frontRecording: _frontVideoPath,
        backRecording: _backVideoPath,
        frontSource: _frontCapture,
        backSource: _backCapture,
      ));
    }
    notifier.nextStep();
  }

  /// Advances with photos the capture check could not read. They are already
  /// uploaded and committed, so nothing is uploaded or checked again.
  void _continueAnyway() {
    setState(() => _captureProblems = const []);
    _advance();
  }

  /// "Change country", or null when the flow locks the country.
  VoidCallback? _changeCountryAction() {
    final step = countryChangeStep(
        ref.read(verificationConfigProvider), ref.read(kYCNotifierProvider));
    return step == null ? null : () => _changeCountry(step);
  }

  /// The document was issued in another country than the one picked: back to
  /// where the country is picked ([countryChangeStep]). Picking another one
  /// clears the ID type, so the applicant chooses their ID and captures it
  /// again; the photos here go with this screen. The exception is the country
  /// the document names: this review is left as a hint, and picking that
  /// country reopens it (config/document_country_switch.dart). Leaving the
  /// step also lowers the immersive flag (the provider's `_moveToStep`).
  void _changeCountry(VerificationStep step) {
    final notifier = ref.read(kYCNotifierProvider.notifier);
    final detected = _detectedCountry;
    final target = _switchTarget();
    final front = _frontBytes;
    if (detected != null && target != null && front != null) {
      notifier.offerDocumentCountry(DocumentCountryHint(
        country: detected,
        idType: target,
        preview: DocumentCapturePreview(
          idType: target.key,
          front: front,
          back: _backBytes,
          frontRecording: _frontVideoPath,
          backRecording: _backVideoPath,
          frontSource: _frontCapture,
          backSource: _backCapture,
        ),
      ));
    }
    setState(() => _captureProblems = const []);
    notifier.goToStep(step);
  }

  /// The same ID in the country the document names, or null when no switch
  /// can be offered ([documentCountrySwitchTarget]).
  IdTypeConfig? _switchTarget() => documentCountrySwitchTarget(
        ref.read(verificationConfigProvider),
        ref.read(kYCNotifierProvider),
        _detectedCountry,
      );

  /// What the wrong-country sheet and its reminder say.
  WrongCountryFacts _wrongCountryFacts() => WrongCountryFacts(
        picked: _specimenCountryCode() ?? '',
        detected: _detectedCountry,
        doc: captureDocumentNoun(
            ref.read(kYCNotifierProvider).selectedIdType?.key,
            t: context.verificationText),
        uploadOnly: _uploadOnly,
        canSwitch: _switchTarget() != null,
        canChangeCountry: _changeCountryAction() != null,
      );

  /// Asks about a document from another country (wrong_country_sheet.dart).
  /// Put away without an answer, the review keeps the reminder.
  Future<void> _openWrongCountrySheet() async {
    final action = await showWrongCountrySheet(context, _wrongCountryFacts());
    if (!mounted || action == null) return;
    switch (action) {
      case WrongCountryAction.switchCountry:
        final target = _switchTarget();
        final detected = _detectedCountry;
        if (target != null && detected != null) {
          _switchCountry(detected, target);
        }
      case WrongCountryAction.otherDocument:
        _retakeFront();
      case WrongCountryAction.chooseCountry:
        _changeCountryAction()?.call();
    }
  }

  /// Takes the country the document names and moves on with these photos.
  /// They are already uploaded and checked, and Core kept its reading of
  /// them, so nothing is captured, uploaded or read again: the next step is
  /// exactly where a clean Continue would have gone.
  ///
  /// Only the country is settled by it: a cut-off photo, a face or a barcode
  /// the check could not read is still raised, as it would be after a clean
  /// Continue, rather than slipping through to be declined later.
  void _switchCountry(String country, IdTypeConfig idType) {
    final from = effectiveCountry(
        ref.read(verificationConfigProvider), ref.read(kYCNotifierProvider));
    ref
        .read(kYCNotifierProvider.notifier)
        .switchDocumentCountry(country, idType);
    // The applicant's choice, so it is on the journey once it took; the ID
    // stays as it is.
    if (ref.read(kYCNotifierProvider).selectedCountry ==
        country.toUpperCase()) {
      recordCountryChoice(from, country);
    }
    final rest = _captureProblems
        .where((p) => p.kind != CaptureProblemKind.wrongCountry)
        .toList();
    setState(() => _captureProblems = rest);
    if (rest.isEmpty) _advance();
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final verificationState = ref.watch(kYCNotifierProvider);
    final idTypeConfig = verificationState.selectedIdType!;
    final uploadOnly = _uploadOnly;

    // A resumed session's sides on their way back for the review.
    if (_fetchingRestored) {
      _syncImmersive(false);
      return RestoredReviewSkeleton(
        aspect: documentGuideAspect(idTypeConfig),
        label: context.verificationText('uploadDocument.review.front'),
      );
    }

    // Upload-only never touches the camera provider: each side is a picked
    // photo, and the preview and review below are shared with the camera path.
    if (uploadOnly) {
      _syncImmersive(false);
      return switch (_phase) {
        _ScanPhase.cameraFront || _ScanPhase.cameraBack => _buildUploadOnly(
            idTypeConfig: idTypeConfig,
            isBack: _phase == _ScanPhase.cameraBack,
          ),
        _ScanPhase.frontPreview => _buildFrontPreview(idTypeConfig),
        _ScanPhase.review => _buildReview(idTypeConfig),
      };
    }

    final cameraState = ref.watch(cameraNotifierProvider);
    final controller = ref.read(cameraNotifierProvider.notifier).controller;

    // Camera permission denied during a capture phase — show a dedicated screen.
    // Document capture still offers a gallery-upload fallback, so we surface that
    // as a secondary action. onError is reported once.
    final inCameraPhase = _inCameraPhase;

    // The full-bleed camera is on screen only for the capture phases, and only
    // once the primer and permission screens are out of the way — those, the
    // preview and the review all keep the sheet's chrome.
    _syncImmersive(inCameraPhase &&
        _ready &&
        !_showPrimer &&
        !(cameraState.isPermissionDenied || _permissionDenied));

    // "Here's what happens next" — shown before the permission primer, so the
    // viewfinder never appears unannounced. Ordering matters: what we're about
    // to do, THEN the OS prompt.
    if (!_ready && inCameraPhase) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Expanded, because the step now fills the viewport rather than
          // sitting inside the sheet's scroll view: the primer scrolls itself,
          // and an unbounded child in a bounded Column overflows instead of
          // scrolling — which is exactly how it broke on a short screen.
          Expanded(
            child: ReadyPrimer(
              // The document the person chose, being read in the camera's
              // frame, and its short name in the words.
              content: documentReady(
                name: shortDocumentLabel(
                    idTypeConfig, '', context.verificationText),
                subject: DocumentSpecimenSubject(
                  idType: idTypeConfig.key,
                  title: specimenTitle(idTypeConfig.key,
                      idTypeConfig.labelIn(context.verificationText),
                      t: context.verificationText),
                  country: _specimenCountry(),
                  countryCode: _specimenCountryCode(),
                  side: SpecimenSide.front,
                ),
                aspect: documentGuideAspect(idTypeConfig),
                twoSided: _needsBack,
                accent: context.myazaColors.primary,
              ),
              onReady: () {
                setState(() => _ready = true);
                _maybePrime(); // now: OS prompt, or straight to the camera
              },
            ),
          ),
          // Sandbox only: a sample before the camera ever opens.
          _sampleOffer(idTypeConfig),
        ],
      );
    }

    // Camera-access primer — shown before the OS prompt (camera not yet started).
    if (_showPrimer && inCameraPhase) {
      return CameraPermissionPrimingView(
        message: context.verificationText('primer.camera.bodyDocument'),
        onGrant: () {
          setState(() => _showPrimer = false);
          _init();
        },
      );
    }

    if ((cameraState.isPermissionDenied || _permissionDenied) &&
        inCameraPhase) {
      _reportCameraPermissionDenied(cameraState.error);
      // The gallery fallback is always offered here as an escape hatch — even
      // when `allowDocumentUpload` is false — so a permission denial never
      // hard-stops the user with no way to provide their document.
      return CameraPermissionView(
        message: cameraState.errorIn(context.verificationText) ??
            context.verificationText('uploadDocument.camera.deniedDocument'),
        onOpenSettings: openDeviceAppSettings,
        // iOS: re-checking in place can't succeed (only Settings can grant, and
        // that relaunches the app), so omit "Try Again" there.
        onRetry: Platform.isIOS
            ? null
            : () {
                _cameraPermissionReported = false;
                _restartCamera();
              },
        secondaryAction: UiButton.ghost(
          label:
              context.verificationText('uploadDocument.camera.uploadInstead'),
          onPressed: _onUpload,
        ),
      );
    }

    return switch (_phase) {
      _ScanPhase.cameraFront || _ScanPhase.cameraBack => _buildCamera(
          controller: cameraState.isReady ? controller : null,
          // Native and plugin never run together — a live texture means the
          // native camera owns the feed and the plugin state is irrelevant.
          isLoading: _nativeTextureId == null &&
              (cameraState.isLoading || _initializing),
          error: _nativeTextureId == null
              ? cameraState.errorIn(context.verificationText)
              : null,
          phase: _phase,
          idTypeConfig: idTypeConfig,
          isTwoSided: _needsBack,
        ),
      _ScanPhase.frontPreview => _buildFrontPreview(idTypeConfig),
      _ScanPhase.review => _buildReview(idTypeConfig),
    };
  }

  // ── Camera view ────────────────────────────────────────────────────────────

  Widget _buildCamera({
    required CameraController? controller,
    required bool isLoading,
    required String? error,
    required _ScanPhase phase,
    required IdTypeConfig idTypeConfig,
    required bool isTwoSided,
  }) {
    final isBack = phase == _ScanPhase.cameraBack;
    final nativeTextureId = _nativeTextureId;
    final isReady = nativeTextureId != null || controller != null;

    Widget viewfinder() => DocumentViewfinder(
          controller: controller,
          nativeTextureId: nativeTextureId,
          nativePreviewW: _nativePreviewW,
          nativePreviewH: _nativePreviewH,
          isLoading: isLoading,
          error: error,
          isBack: isBack,
          twoSided: isTwoSided,
          captured: _sideCaptured,
          isProcessing: _isCapturing,
          guideAspect: _screenGuideAspect(idTypeConfig),
          guideBand: _guideBand,
          torchOn: _torchOn,
          onToggleTorch:
              _hasTorch && isReady ? () => unawaited(_toggleTorch()) : null,
          // No colour outranks every framing hint: nothing else can be fixed
          // until the camera shows colour.
          framing: _noColour ? DocumentFraming.adjust : _framing,
          scanProgress: Platform.isAndroid
              ? _textGate.progress(DateTime.now())
              : _gate.progress(DateTime.now()),
          hint: _noColour ? DocumentHint.noColour : _hint,
          hintLabel: idTypeConfig.labelIn(context.verificationText),
          // Which document, and from where — the header that used to say so is
          // gone in full-screen.
          idType: idTypeConfig,
          country: effectiveCountry(ref.read(verificationConfigProvider),
              ref.read(kYCNotifierProvider)),
          // The side's sample in the frame, the back's included.
          showSpecimen: true,
          turning: _turningOver,
          // The corners rule holds the manual shutter too, saying why.
          // A tap on the shutter is the applicant's press; auto-capture (above) is not.
          // And while the camera shows no colour (liveness/camera_colour.dart).
          onCapture: isReady && !_isCapturing && !_corners.blocksCapture &&
                  !_colourHolds
              ? () {
                  logControl('capture.shutter', 'Take photo');
                  _onCapture();
                }
              : null,
          shutterDisabledReason: _noColour
              ? documentHintText(DocumentHint.noColour,
                  label: idTypeConfig.labelIn(context.verificationText),
                  t: context.verificationText)
              : _corners.hint == null
              ? null
              : documentHintText(_corners.hint!,
                  label: idTypeConfig.labelIn(context.verificationText),
                  t: context.verificationText),
          onBack: _onImmersiveBack,
          onUpload:
              documentCaptureMethodsFor(ref.read(verificationConfigProvider))
                      .upload
                  ? _onUpload
                  : null,
          cameraChoice: _cameraChoice(pluginLive: controller != null),
        );

    // ── Full-screen camera ────────────────────────────────────────────────
    // The boxed viewfinder left the shutter below the fold on a short phone,
    // so the camera owns the display here: the sheet's header and padding are
    // dropped (see setImmersiveCapture) and every control moves in-frame.
    //
    // LayoutBuilder is not decoration — the crop maps the guide back into the
    // still against the viewfinder's box, so it records the size actually laid
    // out rather than one recomputed from a constant that could drift.
    return LayoutBuilder(
      builder: (context, constraints) {
        _viewfinderSize = constraints.biggest;
        // Same view padding the viewfinder places its controls with.
        final insets = MediaQueryData.fromView(View.of(context)).viewPadding;
        _guideBand = documentGuideBand(
          topInset: insets.top,
          bottomInset: insets.bottom,
        );
        if (_turn.update(
            documentGuideAspect(idTypeConfig), constraints.biggest)) {
          // The detector measures the slip as framed, so the shape it must
          // match turns with the guide.
          _gate.expectedAspect = _screenGuideAspect(idTypeConfig);
          _gate.reset();
          _textGate.reset();
          _turn.syncNative(_nativeCamera);
        }
        return viewfinder();
      },
    );
  }

  /// The guide's on-screen shape: the document's own, or upright for a NIN
  /// slip on a phone held upright (config/document_turn.dart).
  double _screenGuideAspect(IdTypeConfig idType) =>
      screenGuideAspect(documentGuideAspect(idType), _turn.turned);

  /// Back from the full-screen camera. The sheet's own back control is hidden,
  /// so this stands in for it: leave the camera, and let the shell restore its
  /// chrome before the previous step draws.
  void _onImmersiveBack() {
    _syncImmersive(false);
    ref.read(kYCNotifierProvider.notifier).previousStep();
  }

  // ── Upload-only side ───────────────────────────────────────────────────────
  //
  // The camera phases on a flow with `allowDocumentScan: false`. The pick runs
  // through _onUpload, so the cropper, compression, MRZ read, preview and
  // review are exactly the camera path's "Upload a photo instead".

  Widget _buildUploadOnly({
    required IdTypeConfig idTypeConfig,
    required bool isBack,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        DocumentUploadOnlyView(
          idTypeLabel: idTypeConfig.labelIn(context.verificationText),
          isBack: isBack,
          aspect: documentGuideAspect(idTypeConfig),
          isBusy: _isCapturing,
          error: _pickError,
          onDismissError: () => setState(() => _pickError = null),
          onPick: _onUpload,
        ),
        // Sandbox only: a sample in place of a picked photo.
        _sampleOffer(idTypeConfig),
      ],
    );
  }

  // ── Front preview ──────────────────────────────────────────────────────────

  Widget _buildFrontPreview(IdTypeConfig idTypeConfig) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Captured front image, fitted to the room that's left rather than
        // at its natural height: the step fills the viewport, so a card sized
        // only by the width pushes the buttons off a short screen with
        // nothing to scroll. Fitting keeps the whole document visible AND the
        // actions on screen.
        Expanded(
          // The front as its card, as large as the room allows; tap to see
          // it in the viewer.
          child: DocumentFittedCard(
            bytes: _frontBytes!,
            aspect: documentGuideAspect(idTypeConfig),
            label: context.verificationText('uploadDocument.review.front'),
          ),
        ).animate().fadeIn(duration: 300.ms).scale(
              begin: const Offset(0.96, 0.96),
              end: const Offset(1.0, 1.0),
              duration: 300.ms,
              curve: Curves.easeOut,
            ),

        const SizedBox(height: UiSpacing.lg),

        // Retake / Next buttons — stack vertically on narrow screens (< 400 dp)
        // so "Next: Scan Back" never overflows on phones like the S24.
        LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 400;
            // An upload-only flow picked this photo rather than taking it,
            // and the back will be another pick.
            final uploadOnly = _uploadOnly;
            final nextLabel = uploadOnly
                ? context.verificationText(
                    'uploadDocument.frontPreview.nextBackSide')
                : context.verificationText(
                    'uploadDocument.frontPreview.nextScanBack');
            final retakeLabel = uploadOnly
                ? context.verificationText('uploadDocument.replace')
                : context.verificationText('common.retake');
            if (narrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  UiButton(
                    label: nextLabel,
                    onPressed: _proceedToBack,
                    leadingIcon: const UiIcon(UiIcons.arrowRight),
                  ),
                  const SizedBox(height: UiSpacing.sm),
                  UiButton.outline(
                    label: retakeLabel,
                    onPressed: _retakeFront,
                    leadingIcon: const UiIcon(UiIcons.rotateCcw),
                  ),
                ],
              );
            }
            return Row(
              children: [
                Expanded(
                  child: UiButton.outline(
                    label: retakeLabel,
                    onPressed: _retakeFront,
                    leadingIcon: const UiIcon(UiIcons.rotateCcw),
                  ),
                ),
                const SizedBox(width: UiSpacing.md),
                Expanded(
                  child: UiButton(
                    label: nextLabel,
                    onPressed: _proceedToBack,
                    leadingIcon: const UiIcon(UiIcons.arrowRight),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  // ── Review ─────────────────────────────────────────────────────────────────

  Widget _buildReview(IdTypeConfig idTypeConfig) {
    if (_handingOver) {
      return DocumentHandover(
        retryInfo: _uploadRetryInfo,
        documentName: shortDocumentLabel(idTypeConfig, '', context.verificationText),
        passed: _checkPassed.passed,
      );
    }
    final busyOverlay = _isUploading
        ? DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
            ),
            child: Center(
              child: _PulseLoader(color: context.myazaColors.primary),
            ),
          ).animate().fadeIn(duration: 200.ms)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: DocumentReview(
            front: _frontBytes!,
            back: _backBytes,
            aspect: documentGuideAspect(idTypeConfig),
            isBusy: _isUploading,
            busyOverlay: busyOverlay,
            onRetakeFront: _retakeFront,
            onRetakeBack: _retakeBack,
            uploadOnly: _uploadOnly,
            // A side the check has doubts about: a dot on its tab, and the
            // card turned to it. The wrong-country reminder is about the
            // document, not a side.
            problemSides: {
              for (final p in _captureProblems)
                if (p.kind != CaptureProblemKind.wrongCountry) p.side,
            },
            footer: _buildReviewFooter(),
          ),
        ),
      ],
    );
  }

  /// Errors, the retry notice and the primary action — pinned by
  /// [DocumentReview] so they can never fall below the fold.
  Widget _buildReviewFooter() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_uploadRetryInfo != null && _isUploading) ...[
          Text(
            context.verificationText('uploadDocument.review.retrying', vars: {
              'attempt': _uploadRetryInfo!.attempt,
              'total': _uploadRetryInfo!.total,
            }),
            style: context.myazaText.bodySmall
                .copyWith(color: const Color(0xFF92400E)), // amber-800
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: UiSpacing.sm),
        ],
        if (_uploadError != null) ...[
          UiAlert(
            variant: UiAlertVariant.error,
            title: context
                .verificationText('uploadDocument.review.uploadFailedAlert'),
            message: _uploadError!,
            onDismiss: () => setState(() => _uploadError = null),
          )
              .animate()
              .fadeIn(duration: 250.ms)
              .slideY(begin: -0.2, end: 0, duration: 250.ms),
          const SizedBox(height: UiSpacing.sm),
        ],
        // A document from another country is asked in a sheet; put away, the
        // review keeps a reminder that opens it again. Anything a retake
        // fixes: retake it, or continue anyway (a detector can miss), never
        // past a cut-off document.
        if (!_isUploading && isWrongCountry(_captureProblems))
          WrongCountryReminder(
            facts: _wrongCountryFacts(),
            onSeeOptions: () => unawaited(_openWrongCountrySheet()),
          )
        else if (!_isUploading && _captureProblems.isNotEmpty)
          DocumentCaptureCheckNotice(
            problems: _captureProblems,
            uploadOnly: _uploadOnly,
            onRetake: (side) => side == 'back' ? _retakeBack() : _retakeFront(),
            onContinueAnyway: _continueAnyway,
          )
        else if (!_isUploading)
          UiButton(
            label: _uploadError != null
                ? context.verificationText('uploadDocument.tryAgain')
                : context.verificationText('common.continue'),
            onPressed: _onContinue,
            leadingIcon: UiIcon(
              _uploadError != null ? UiIcons.rotateCcw : UiIcons.check,
            ),
          ),
      ],
    );
  }
}

class _PulseLoader extends StatelessWidget {
  final Color color;

  const _PulseLoader({required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      height: 72,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Pulsing outer ring.
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: color.withValues(alpha: 0.3),
                width: 2,
              ),
            ),
          )
              .animate(onPlay: (c) => c.repeat())
              .scale(
                begin: const Offset(0.85, 0.85),
                end: const Offset(1.05, 1.05),
                duration: 1000.ms,
                curve: Curves.easeInOut,
              )
              .fadeOut(begin: 0.8, duration: 1000.ms),
          // Inner tinted circle with spinner.
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.10),
            ),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: UiSpinner(
                color: color,
                strokeWidth: 3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
