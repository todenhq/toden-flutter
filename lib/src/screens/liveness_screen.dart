import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart'
    show compute, Uint8List, ValueListenable, ValueNotifier, kDebugMode, debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../liveness/capture_ring.dart';
import '../liveness/liveness_layout.dart';
import '../config/biometric_options.dart';
import '../config/camera_choice.dart' show cameraWireName, frontCameraWireName;
import '../config/capture_cameras.dart';
import '../config/capture_config.dart';
import '../config/check_passed_hold.dart';
import '../config/verification_config.dart';
import '../config/liveness_audio.dart';
import '../config/liveness_attempts.dart';
import '../services/model_readiness.dart';
import '../services/combined_cameras.dart' show loadSystemCameraNames;
import '../services/file_metadata/file_metadata.dart'
    show cameraFacingName, frameCaptureMetadata, rememberFileMetadata;
import '../config/selfie_upload_wait.dart';
import 'liveness_attempts_left.dart';
import 'liveness_handover.dart';
import 'liveness_gesture_narrator.dart';
import 'liveness_immersive.dart';
import 'liveness_window_line.dart';
import '../liveness/narrator_pose.dart';
import '../config/theme.dart';
import '../widgets/selfie_soft_notice.dart';
import '../liveness/capture_pose.dart';
import '../liveness/face_detection.dart';
import '../liveness/face_window.dart';
import '../liveness/capture_tuning.dart';
import '../liveness/camera_colour.dart';
import '../liveness/camera_colour_switch.dart' show cameraColourCheckProvider;
import '../liveness/camera_image_colour.dart';
import '../liveness/challenge_manager.dart';
import '../liveness/face_rgb_sampler.dart';
import '../liveness/flash_challenge.dart';
import '../liveness/flash_outcome.dart';
import '../liveness/flash_overlay_color.dart';
import '../config/bright_screen.dart';
import '../providers/theme_provider.dart' show livenessCameraOnProvider, selfieHandingOverProvider;
import '../liveness/flash_detector.dart';
import '../liveness/liveness_speaker.dart';
import '../liveness/liveness_types.dart';
import '../liveness/selfie_pick.dart' show SelfieFace, faceInFrame, kSelfieAspect;
import '../liveness/selfie_review.dart' show SelfieScene;
import 'liveness_review_scene.dart';
import '../liveness/selfie_shutter.dart';
import '../liveness/sharpest_still.dart';
import '../liveness/depth_frame.dart';
import '../liveness/signed_capture.dart' show uploadSha256;
import '../liveness/spoken_prompts.dart';
import '../liveness/voice_playback.dart';
import 'liveness_selfie_run.dart';
import '../utils/selfie_sharpness.dart';
import '../liveness/native_liveness_recorder.dart';
import '../providers/camera_provider.dart';
import '../providers/verification_provider.dart';
import '../providers/verification_state.dart';
import '../providers/step_order.dart' show effectiveCountry, livenessVoiceCountry;
import '../providers/leave_question_provider.dart';
import '../providers/liveness_provider.dart';
import '../services/api_service.dart';
import '../services/image_service.dart';
import '../services/verification_error_mapper.dart';
import '../services/media_compress_service.dart';
import '../services/retry.dart';
import '../utils/permissions.dart';
import '../utils/journey_client.dart' show recordJourneyEvent;
import '../widgets/camera_permission_view.dart';
import '../widgets/camera_permission_priming_view.dart';
import '../widgets/ready_primer.dart';
import '../widgets/ready_primer_content.dart';
import '../widgets/ui_alert.dart';
import '../widgets/native_camera_preview.dart';
import '../widgets/ui_button.dart';
import '../widgets/icons/icons.dart';
import '../widgets/captured_tick.dart';
import '../widgets/immersive_glass.dart';
import '../i18n/text_scope.dart';
import '../widgets/ui_spinner.dart';
import '../config/selfie_capture_check.dart';
import 'selfie_checking.dart';
import 'liveness_window_mark.dart';
import '../config/upload_error.dart';
import '../widgets/upload_error_sheet.dart';

// ─── Liveness screen ──────────────────────────────────────────────────────────

/// The review's width against the live circle's: the web SDK's w-44 against
/// its w-56, so the taller 3:4 selfie takes about the circle's height.
const double kSelfieReviewWidthShare = 0.79;

class LivenessScreen extends ConsumerStatefulWidget {
  /// Fires for technical errors raised on this screen (camera permission
  /// denied, selfie upload failed after retries).
  final void Function(VerificationError error)? onError;

  const LivenessScreen({super.key, this.onError});

  @override
  ConsumerState<LivenessScreen> createState() => _LivenessScreenState();
}

class _LivenessScreenState extends ConsumerState<LivenessScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  // ── The progress ring ──────────────────────────────────────────────────────
  // Driven by a ticker OUTSIDE the widget tree: the painter listens to these
  // notifiers and repaints itself; nothing here rebuilds the screen per frame.
  late final Ticker _ringTicker;
  final _ringShown = ValueNotifier<double>(0);
  final _ringColor = ValueNotifier<Color>(UiColors.primary);
  // The THEMED primary, the workflow's brand: the ring used to build in the
  // static Myaza purple whatever the flow's appearance said (user report
  // 2026-09-08). Read where the theme arrives (didChangeDependencies); the
  // ticker paints outside the tree and cannot read the context itself.
  Color _ringPrimary = UiColors.primary;
  double _ringTarget = 0;
  Duration _ringLast = Duration.zero;
  final _phaseClock = Stopwatch();
  String _phaseKey = '';
  int? _greenSinceMs;
  LivenessPhase? _lastRingPhase;
  bool _reviewReady = false;

  void _ringTick(Duration elapsed) {
    final dt = math.min((elapsed - _ringLast).inMicroseconds / 1e6, 0.1);
    _ringLast = elapsed;
    final l = ref.read(livenessNotifierProvider);
    // A retry restarts the machine at positioning from a later phase; the ring
    // restarts with it. (Loading → positioning is the ordinary start, and the
    // ring is already empty then.)
    if (l.phase == LivenessPhase.positioning &&
        _lastRingPhase != null &&
        _lastRingPhase != LivenessPhase.loading &&
        _lastRingPhase != LivenessPhase.positioning) {
      _ringTarget = 0;
      _ringShown.value = 0;
      _greenSinceMs = null;
      _ringColor.value = _ringPrimary;
      _reviewReady = false;
    }
    _lastRingPhase = l.phase;
    final key = '${l.phase}:${l.completedCount}';
    if (key != _phaseKey) {
      _phaseKey = key;
      _phaseClock
        ..reset()
        ..start();
    }
    // Full screen, the line stands still while the face is out of the window
    // (or out of sight): time passing with nobody in position is not progress.
    final outOfPlace = _wantsImmersive &&
        l.phase == LivenessPhase.challenge &&
        (l.positionGuidance != null || !l.faceDetected || l.multipleFaces);
    if (outOfPlace) {
      _phaseClock.stop();
    } else if (!_phaseClock.isRunning) {
      _phaseClock.start();
    }
    final timeout =
        (ref.read(verificationConfigProvider).livenessConfig?.timeoutPerChallenge ?? 8)
            .toDouble();
    _ringTarget = advanceTarget(
      _ringTarget,
      livenessProgress(
        phase: l.phase,
        completedCount: l.completedCount,
        totalCount: l.totalCount,
        elapsedInPhase: _phaseClock.elapsedMilliseconds / 1000,
        challengeTimeout: timeout,
        // The flash-only dwell, or the ready pause before the first gesture.
        flashReadyProgress: math.max(l.flashReadyProgress, l.readyProgress),
      ),
    );
    _ringShown.value = easeToward(_ringShown.value, _ringTarget, dt);
    // Green only as it closes, on the same frame as the shutter.
    if (l.phase == LivenessPhase.complete) {
      _greenSinceMs ??= elapsed.inMilliseconds;
      final t = ((elapsed.inMilliseconds - _greenSinceMs!) / 300).clamp(0.0, 1.0);
      _ringColor.value = Color.lerp(_ringPrimary, UiColors.success, t)!;
      // The one rebuild this ticker ever asks for: hand over to the review once
      // the close has been SEEN (ring settled, green landed, shutter faded).
      if (t >= 1 &&
          !_reviewReady &&
          !_selfieExtrasPending &&
          elapsed.inMilliseconds - _greenSinceMs! >= _closeHoldMs()) {
        setState(() => _reviewReady = true);
        // The live preview leaves the tree on the frame this asks for; only
        // after it may the camera be closed for the depth frame.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final gone = _previewGone;
          if (gone != null && !gone.isCompleted) gone.complete(true);
        });
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The brand's primary, once the theme is in scope (and again if it
    // changes): the ring builds in it, and only the closing green is fixed.
    _ringPrimary = context.myazaColors.primary;
    if (_greenSinceMs == null) _ringColor.value = _ringPrimary;

    // Follow the face model from the first frame this screen exists, so the
    // wait overlaps the ready screen instead of starting after it.
    if (!_faceModelListening) {
      _faceModelListening = true;
      _faceModel.state.addListener(_onFaceModelChanged);
      unawaited(_faceModel.start());
    }
  }

  /// On Android the face model is fetched rather than bundled, so the camera
  /// does not open until it can run (see model_readiness.dart). Ready from the
  /// start on iOS, so nothing here ever shows there.
  final ModelReadyGate _faceModel = ModelReadyGate.forModel(OnDeviceModel.face);
  bool _faceModelListening = false;

  final FaceDetectorService _detector = createFaceDetectorService();
  late final LivenessSpeaker _speaker;

  /// The liveness machine's phase as last seen, for [dispose], which may not
  /// read providers: a step leaving with its selfie taken lets the voice
  /// finish its phrase.
  LivenessPhase? _phase;
  final _BrightnessSampler _brightnessSampler = _BrightnessSampler();
  // Whether the camera shows colour (liveness/camera_colour.dart): an infrared
  // or night-vision feed holds the liveness before it starts.
  final CameraColourWatch _colourWatch = CameraColourWatch();

  bool _processing = false;
  bool _capturingHandled = false;

  // Marks the on-screen preview circle so the flash overlay can punch a hole at
  // its exact position — the real preview shows through, fixed, instead of a
  // second preview appearing elsewhere and making it jump.
  final GlobalKey _previewKey = GlobalKey();

  // When a face was last actually detected. Used to refuse a capture when the
  // face has left — during the flash the fullscreen overlay hides the preview,
  // so a user who drifts out of frame gets a selfie of nothing, which then
  // fails facial comparison. Null until the first detection.
  DateTime? _lastFaceSeenAt;

  /// The face in the most recent frame that had one: what the photo's
  /// straight-face wait reads.
  LivenessFaceData? _lastFace;

  /// The selfie, chosen from the live run (liveness_selfie_run.dart): iOS
  /// offers its analysed stream frames, Android its native recorder's.
  final LivenessSelfieRun _selfieRun = LivenessSelfieRun(ios: Platform.isIOS);

  /// Whether this camera path offers frames to [_selfieRun]. The Android
  /// camera-plugin fallback (the native recorder failed) has YUV frames and
  /// takes the photo as before.
  bool get _selfieRunActive => Platform.isIOS || _nativeRecorder != null;
  bool _completionHandled = false;
  int _sensorOrientation = 0;
  bool _isDim = false;
  bool _isBright = false;
  // True while _init() is running — used to ignore the inactive→resumed bounce
  // caused by the OS camera-permission prompt (the in-flight init handles it).
  bool _initializing = false;
  // Set when the explicit camera-permission check fails. The Android native
  // recorder path doesn't surface a denial through cameraNotifier, so this is
  // the signal that drives the permission screen there.
  bool _permissionDenied = false;
  // Ensures the camera_permission_denied error is reported to onError once.
  bool _cameraPermissionReported = false;
  // The failed check's "2 attempts left." line, from the server's answer to
  // the report of that failure (config/liveness_attempts.dart). Null until it
  // answers, and whenever there is nothing to say.
  String? _attemptsLeft;
  // Counts failures reported, so an answer that lands after a later failure
  // cannot put an older count on its panel.
  int _failureReports = 0;
  // Show the "Allow camera access" primer before the OS prompt (Stripe-style),
  // unless the camera is already granted. The camera (and therefore the OS
  // prompt) only starts once the user taps "Grant access".
  /// Whether the user has acknowledged the "here's what happens next"
  /// screen. Gates the camera so it never opens unannounced.
  bool _ready = false;
  bool _showPrimer = false;

  // Bright screen (config/bright_screen.dart): set once the camera is asked to
  // start, and published to livenessCameraOnProvider so the flow can light the
  // face. [_lit] latches from the camera screen to the end of the step, so the
  // review after the selfie stays lit too; the ready and permission primers
  // never are. [_cameraOnCtrl] is held from initState so dispose can clear it.
  bool _cameraStarted = false;
  bool _lit = false;
  bool? _publishedCameraOn;
  StateController<bool>? _cameraOnCtrl;

  /// Whether the hand-over's loading screen is up, published for the header
  /// (theme_provider.dart selfieHandingOverProvider).
  StateController<bool>? _handingOverCtrl;
  bool _publishedHandingOver = false;

  // Latest camera-stream frame, kept whole (not just its bytes) so flash
  // liveness can sample the face region's mean RGB from it (iOS).
  CameraImage? _latestImage;

  // Latest face-region RGB shipped by the native recorder (Android) — the flash
  // reflection source there, since the raw frame never reaches Dart.
  List<double>? _latestNativeRgb;

  /// The per-frame face-region RGB source for the flash, per platform: the
  /// native recorder's shipped RGB on Android, else sampled from the cached
  /// CameraImage on iOS.
  List<double>? _flashRgbSample() {
    if (_useNativeRecorder) return _latestNativeRgb;
    final img = _latestImage;
    return img != null ? sampleFrameRgb(img) : null;
  }

  /// Fullscreen flash overlay color; null = neutral. A ValueNotifier so painting
  /// a flash repaints only the overlay — a setState per flash would rebuild the
  /// camera preview mid-sequence and disturb the very frames being sampled.
  final ValueNotifier<Color?> _flashColor = ValueNotifier<Color?>(null);

  /// True while a flash sequence is measuring: the overlay then paints black
  /// between colours, so every neutral frame is dark (flash_overlay_color.dart).
  final ValueNotifier<bool> _flashSequenceRunning = ValueNotifier<bool>(false);

  /// The flash outcome, submitted as the integrity claim. Null = didn't run.
  FlashResult? _flashResult;
  // The phone's own front camera, named when the camera opens (config/capture_cameras.dart).
  String? _expectedFaceCamera;

  // The most recent frame DETECTION confirmed holds a face. The selfie (iOS
  // fast path) is encoded from THIS, not the latest frame — the latest is
  // already blank the instant the face leaves. Detection lags the stream by
  // ~100ms, so at capture time the newest frame and the last confirmed-face
  // frame are different frames; encoding the newest one is how a face pulled
  // away at the last instant produced a blank selfie. This one always holds a
  // real face (bounded fresh by the capture gate), never nothing.
  Uint8List? _lastFaceFrameBytes;
  int _lastFaceFrameWidth = 0;
  int _lastFaceFrameHeight = 0;
  int _lastFaceFrameStride = 0;
  DateTime? _lastFaceFrameAt;

  bool _isUploadingSelfie = false;

  // The server's selfie check (config/selfie_capture_check.dart): pending
  // while it answers, then its answer (null: unknown, which asks nothing).
  bool _selfieCheckPending = false;

  /// A check that passed shows its tick on "Checking your selfie" before the
  /// hand-over (config/check_passed_hold.dart).
  final CheckPassedHold _selfiePassed = CheckPassedHold();
  SelfieCaptureCheckResult? _selfieCheck;

  /// Retakes the check asked for, so Continue anyway is offered after a few.
  int _checkRetakes = 0;

  /// What the selfie check asks for, if anything.
  SelfieRetakeAdvice? get _selfieCheckAdvice => selfieRetakeAdvice(_selfieCheck, _checkRetakes,
      colourCheck: ref.read(cameraColourCheckProvider));

  /// A retake begins: counted when the check asked for it, and the check starts over.
  void _noteRetakeForCheck() {
    if (_selfieCheckAdvice != null) _checkRetakes++;
    _selfieCheck = null;
    _selfieCheckPending = false;
    _selfiePassed.reset();
  }

  /// Asks whether the face comparison can read the selfie just uploaded.
  /// Never holds the flow up: a failure or a timeout answers null.
  Future<void> _checkSelfie(String mediaId) async {
    if (mounted) setState(() => _selfieCheckPending = true);
    final notifier = ref.read(kYCNotifierProvider.notifier);
    final sessionId = ref.read(kYCNotifierProvider).sessionId;
    final answer = await notifier.api.checkSelfieCapture(mediaId: mediaId, sessionId: sessionId);
    if (!mounted) return;
    // Only for the selfie still on screen: a retake under it starts over.
    if (ref.read(kYCNotifierProvider).mediaIds.selfie != mediaId) return;
    setState(() {
      _selfieCheck = answer;
      _selfieCheckPending = false;
    });
  }
  String? _selfieUploadError;
  ({int attempt, int total})? _selfieRetryInfo;

  // Liveness video file path — recorded after the challenge sequence and
  // compressed + uploaded alongside the selfie. Kept locally (as a path so it
  // can be handed to VideoCompress) until [_uploadSelfieAndVideo].
  String? _livenessVideoPath;
  // Why the recording produced no file, when it did not: reported with the
  // claim so a missing recording on the server has a cause (add-only codes
  // shared with the web and React Native SDKs).
  String? _recordingFailure;

  // The selfie is shown immediately while the gesture recording finalizes in the
  // background (MP4 muxer flush). This future tracks that finalization so the
  // upload step can await it before reading [_livenessVideoPath] — otherwise a
  // user who taps Continue very fast would lose the (best-effort) liveness video.
  Future<void>? _pendingRecordingStop;

  // ── iPhone depth frame (liveness/depth_frame.dart) ─────────────────────────
  // Taken once the live preview has gone after the selfie, with the plugin's
  // camera closed for it, and uploaded with the selfie. Best-effort.

  /// The depth frame of this selfie as PNG bytes (null: none), until uploaded.
  Future<Uint8List?>? _pendingDepth;

  /// Completes true once the live preview has left the screen after the
  /// selfie, or false when the depth frame is called off before it does.
  Completer<bool>? _previewGone;

  /// Bumped by a retake, so a depth frame of the selfie it discarded is
  /// dropped.
  int _depthRun = 0;

  /// The depth frame closed the plugin's camera: a retake opens it again.
  bool _cameraReleasedForDepth = false;

  // ── Android native recorder ────────────────────────────────────────────────
  // On Android we use a native CameraX recorder that runs ONE ImageAnalysis
  // stream fanned to both ML Kit (gesture signals) AND a MediaCodec encoder
  // (a clip that shows the gestures). This sidesteps the CameraX use-case cap
  // that breaks record-while-detecting via the Flutter camera plugin. iOS and
  // document/selfie capture keep using the Flutter camera plugin.
  bool get _useNativeRecorder => Platform.isAndroid;

  /// Which way the face camera faced, for the selfie's details
  /// (services/file_metadata): Android's recorder opens the front camera; the
  /// camera plugin says which one it opened.
  String? get _faceCameraFacing => _useNativeRecorder
      ? 'front'
      : cameraFacingName(ref
          .read(cameraNotifierProvider.notifier)
          .controller
          ?.description
          .lensDirection);
  NativeLivenessRecorder? _nativeRecorder;

  // Sound on the clip. Answered once, before the camera opens, because the
  // recording cannot gain a track afterwards. A refusal costs the sound alone.
  bool _microphoneAsked = false;
  bool _recordAudio = false;
  int? _nativeTextureId;
  int _nativePreviewW = 0;
  int _nativePreviewH = 0;

  @override
  void initState() {
    super.initState();
    _ringTicker = createTicker(_ringTick)..start();
    WidgetsBinding.instance.addObserver(this);
    _cameraOnCtrl = ref.read(livenessCameraOnProvider.notifier);
    _handingOverCtrl = ref.read(selfieHandingOverProvider.notifier);
    _speaker = _createSpeaker();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybePrime());
    // A stored selfie with no uploaded mediaId is an interrupted upload
    // (failed, or the user left mid-flight): resume it once. Idempotent.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final kyc = ref.read(kYCNotifierProvider);
      if (kyc.selfieImage != null && kyc.mediaIds.selfie == null) {
        _uploadSelfieAndVideo();
      }
    });
  }

  /// The step's speaker: the workflow's Toden voice when it has one, its clips
  /// loading from the server this flow talks to, else the device voice. It is
  /// given the lines as shown and says them in the flow's language where it
  /// can, else in English (voice_playback.dart flowVoiceLanguage).
  LivenessSpeaker _createSpeaker() {
    String? baseUrl;
    try {
      baseUrl = ref.read(kYCNotifierProvider.notifier).api.baseUrl;
    } catch (_) {
      baseUrl = null; // no usable server: the device voice says everything
    }
    final config = ref.read(verificationConfigProvider);
    String? country;
    try {
      // Whose accent the voice speaks: the holder's nationality where the
      // document names another than its own (a residence card, 2026-12-08),
      // else the country of the document being verified.
      country = livenessVoiceCountry(config, ref.read(kYCNotifierProvider));
    } catch (_) {
      country = null;
    }
    return createLivenessSpeaker(
      config.voiceGuidance,
      baseUrl: baseUrl,
      country: country,
      userId: config.userId,
      flowLanguage: flowLanguageOf(config),
    );
  }

  /// Show the "Allow camera access" primer before requesting permission, unless
  /// the camera is already granted (in which case we start straight away).
  /// Re-invoked when the user acknowledges the ready screen — until then the
  /// camera stays shut, which is the whole point of that screen.
  Future<void> _maybePrime() async {
    if (!_ready) return;
    // A selfie already exists (this visit or restored): the review shows and
    // no camera may start behind it. Retake clears it and re-enters here.
    final kyc = ref.read(kYCNotifierProvider);
    if (kyc.selfieImage != null || kyc.mediaIds.selfie != null) return;
    // No camera until the face model can run. Without it the detector reports
    // no face on every frame and the step would never leave positioning.
    // _onFaceModelChanged comes back here once it is ready.
    if (_faceModel.state.value != ModelReadyState.ready) return;
    if (await hasCameraPermission()) {
      if (!mounted) return;
      _init();
    } else {
      if (!mounted) return;
      setState(() => _showPrimer = true);
    }
  }

  void _onFaceModelChanged() {
    if (!mounted) return;
    setState(() {});
    if (_faceModel.state.value == ModelReadyState.ready) _maybePrime();
  }

  @override
  void dispose() {
    _selfiePassed.cancel();
    if (_faceModelListening) {
      _faceModel.state.removeListener(_onFaceModelChanged);
    }
    _faceModel.dispose();
    _ringTicker.dispose();
    _ringShown.dispose();
    _ringColor.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _detector.dispose();
    // With the selfie taken, the phrase being said is heard out as the step
    // goes, as on the web; leaving mid-check stops the voice at once.
    unawaited(_speaker.leave(selfieTaken: _phase == LivenessPhase.complete));
    _flashColor.dispose();
    _flashSequenceRunning.dispose();
    // Leaving the screen closes its camera: hand the flow its own theme and
    // brightness back. After the frame, as a provider may not change while the
    // tree is being torn down; a flow that closed has nothing left to clear.
    final handingOver = _handingOverCtrl;
    if (_publishedHandingOver && handingOver != null) {
      Future.microtask(() {
        try {
          handingOver.state = false;
        } catch (_) {}
      });
    }
    final cameraOn = _cameraOnCtrl;
    if (_publishedCameraOn == true && cameraOn != null) {
      Future.microtask(() {
        try {
          cameraOn.state = false;
        } catch (_) {}
      });
    }
    _nativeRecorder?.dispose();
    // Leaving before the preview has gone (the flow closed): no depth frame.
    // Once it has gone the frame is already being taken, and finishes on its
    // own beside the next step, which waits for the camera (depthCameraFree).
    final gone = _previewGone;
    if (gone != null && !gone.isCompleted) gone.complete(false);
    super.dispose();
  }

  // ── App lifecycle ──────────────────────────────────────────────────────────
  //
  // iOS (and Android) release the camera when the app is backgrounded — e.g.
  // when the user leaves to Settings to change the camera permission, or while
  // the OS permission prompt is up. On return the old CameraController is dead,
  // so the preview/stream would freeze. Re-initialise the whole pipeline on
  // resume so the camera comes back without needing a restart.

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state != AppLifecycleState.resumed) return;
    // iOS only. The freeze this recovers from is an AVFoundation quirk (the
    // CameraController dies when the app is backgrounded). On Android the
    // CameraX-backed pipeline (Flutter camera plugin + our native recorder) is
    // lifecycle-aware already, and a manual dispose+reinit on resume races
    // CameraX's recorder teardown → a fatal "onConfigured in STOPPING state"
    // assertion. So leave Android's camera lifecycle to CameraX.
    if (!Platform.isIOS) return;
    // Nothing to restore while a pre-camera screen is up — and restoring would
    // START the camera behind it, which is exactly what those screens exist to
    // prevent. Backgrounding the app on the ready screen (a notification, an app
    // switch, the previous step's NFC sheet) used to open the selfie camera with
    // the primer still on top: filming before the user ever said go.
    if (!_ready || _showPrimer) return;
    // The system permission prompt also bounces us through inactive→resumed —
    // the in-flight _init() (awaiting initialize()) handles that, so skip while
    // it runs. Don't disturb the selfie-review/complete screen (no live camera).
    if (_initializing) return;
    if (ref.read(livenessNotifierProvider).phase == LivenessPhase.complete) {
      return;
    }
    // Restored review (central selfie, machine never started): no camera runs.
    final kyc = ref.read(kYCNotifierProvider);
    if (kyc.selfieImage != null || kyc.mediaIds.selfie != null) return;
    _resumeAfterBackground();
  }

  /// Tears down stale camera/recorder state and re-initialises a fresh liveness
  /// attempt after the app returns to the foreground.
  Future<void> _resumeAfterBackground() async {
    _nativeRecorder?.dispose();
    _nativeRecorder = null;
    _capturingHandled = false;
    _completionHandled = false;
    _processing = false;
    _isDim = false;
    _isBright = false;
    _livenessVideoPath = null;
    _recordingFailure = null;
    _pendingRecordingStop = null;
    _cameraPermissionReported = false;
    _brightnessSampler.reset();
    _colourWatch.reset();
    if (mounted) setState(() => _nativeTextureId = null);
    ref.read(livenessNotifierProvider.notifier).reset();
    await _init();
  }

  // ── Initialization ─────────────────────────────────────────────────────────

  Future<void> _init() async {
    if (_initializing) return;
    _initializing = true;
    _cameraStarted = true;
    try {
      await _initInternal();
    } finally {
      _initializing = false;
    }
  }

  Future<void> _initInternal() async {
    if (!mounted) return;

    // Android: explicit camera-permission gate. The native recorder owns the
    // camera directly (not via cameraNotifier), so a denial wouldn't otherwise
    // surface — without this the flow would start the liveness state machine
    // (frame + voice) with no feed and no error. iOS is left to the camera
    // controller's own denial signal (and avoids needing permission_handler
    // Podfile macros).
    if (Platform.isAndroid) {
      final granted = await requestCameraPermission();
      if (!mounted) return;
      if (!granted) {
        _speaker.stop();
        _reportCameraPermissionDenied(null);
        setState(() => _permissionDenied = true);
        return;
      }
      if (_permissionDenied) setState(() => _permissionDenied = false);
    }

    await _askForMicrophone();
    if (!mounted) return;

    // Android: native CameraX recorder (single stream → ML Kit + encoder).
    if (_useNativeRecorder) {
      await _initNativeRecorder();
      return;
    }

    final cameras = await availableCameras();
    // iOS's own camera names, for the expected face camera's name below.
    await loadSystemCameraNames();
    if (!mounted) return;

    // No camera (e.g. iOS Simulator) — let the camera provider attempt and fail
    // gracefully into its error state so the loading view shows "Camera
    // unavailable" instead of crashing. Keeps the SDK runnable on simulators.
    if (cameras.isEmpty) {
      await ref.read(cameraNotifierProvider.notifier).initialize(
            direction: CameraLensDirection.front,
            resolution: CaptureConfig.livenessResolution,
          );
      return;
    }

    final frontDesc = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );
    // The phone's own front camera: the one a genuine face check comes from.
    _expectedFaceCamera = frontDesc.lensDirection == CameraLensDirection.front
        ? cameraWireName(frontDesc)
        : null;
    _sensorOrientation = frontDesc.sensorOrientation;

    _detector.initialize();

    // High (~1080p) preserves facial detail for accurate server-side matching;
    // the selfie still is compressed moderately (quality 85, ≥1080 px). The
    // recorded liveness video is shrunk by VideoCompress at encode time, so a
    // high camera preset doesn't bloat it. Tune via CaptureConfig.livenessResolution.
    await ref.read(cameraNotifierProvider.notifier).initialize(
          direction: CameraLensDirection.front,
          resolution: CaptureConfig.livenessResolution,
          enableAudio: _recordAudio,
        );
    if (!mounted) return;

    // If the camera didn't come up (permission denied / unavailable), do NOT
    // start the gesture stream or the liveness state machine — otherwise the
    // flow would advance to "positioning" and the voice prompt would speak even
    // though only the permission screen is showing. The build() method renders
    // the CameraPermissionView for this state.
    if (!ref.read(cameraNotifierProvider).isReady) {
      _speaker.stop();
      return;
    }

    // Start the camera frame stream that feeds ML Kit gesture detection.
    //
    // The liveness clip should show the gestures being performed, so on iOS we
    // record video AND stream frames concurrently for the whole session
    // (CameraController supports this via startVideoRecording(onAvailable:)).
    // On Android we DON'T: many CameraX devices cap concurrent use cases and
    // enabling VideoCapture silently starves the ImageAnalysis stream, breaking
    // gesture detection — so Android keeps a plain gesture stream and records a
    // short clip at capture time instead (see [_handleCapture]).
    await _startGestureFeed();
    if (!mounted) return;

    ref.read(livenessNotifierProvider.notifier).startDetection();
  }

  /// Asks for the microphone when the workflow records sound.
  Future<void> _askForMicrophone() async {
    if (_microphoneAsked) return;
    _microphoneAsked = true;
    if (!recordsLivenessAudio(ref.read(verificationConfigProvider))) return;
    _recordAudio = await requestDocumentMicrophone();
  }

  /// Android: start the native CameraX recorder. It owns the camera, streams
  /// face signals to us, renders the preview into a Flutter texture, and records
  /// a gesture-showing clip. Gesture detection runs natively (ML Kit) on the
  /// same stream the encoder uses.
  Future<void> _initNativeRecorder() async {
    final recorder = NativeLivenessRecorder();
    _nativeRecorder = recorder;
    try {
      final textureId = await recorder.start(onFace: _onNativeFace);
      // The recorder opens the default front camera (LivenessRecorder.kt).
      noteCameraOpened(CameraRole.face, frontCameraWireName());
      if (!mounted) {
        recorder.dispose();
        return;
      }
      // Record the whole session so the clip captures the gestures.
      await recorder.startRecording(audio: _recordAudio);
      if (kDebugMode) {
        debugPrint(
          'KYC native preview: rotation=${recorder.rotationDegrees} '
          'buffer=${recorder.previewWidth}x${recorder.previewHeight}',
        );
      }
      setState(() {
        _nativeTextureId = textureId;
        _nativePreviewW = recorder.previewWidth;
        _nativePreviewH = recorder.previewHeight;
      });
      ref.read(livenessNotifierProvider.notifier).startDetection();
    } catch (e) {
      // Native recorder failed — surface the "camera unavailable" state.
      recorder.dispose();
      _nativeRecorder = null;
      if (!mounted) return;
      ref.read(cameraNotifierProvider.notifier).initialize(
            direction: CameraLensDirection.front,
            resolution: CaptureConfig.livenessResolution,
          );
    }
  }

  /// Face signals from the native recorder → liveness provider. The native side
  /// already did ML Kit detection, so we just forward the result.
  void _onNativeFace(LivenessFaceData? data) {
    if (!mounted) return;
    final notifier = ref.read(livenessNotifierProvider.notifier);
    if (data != null) {
      _lastFaceSeenAt = DateTime.now();
      _lastFace = data;
      // The native (Android) recorder owns the camera, so the raw frame never
      // reaches _onCameraImage — it ships the mean luma + face-region RGB with
      // the face data so lighting guidance AND flash liveness work here.
      if (data.brightness >= 0) _checkBrightnessLuma(data.brightness);
      // Colour from the face's mean colour, the only colour that reaches Dart.
      _checkColour(() => readColourOfRgb(data.faceRgb));
      _latestNativeRgb = data.faceRgb; // flash reflection source on Android
      notifier.processFrame(data);
      if (data.faceCount > 1 || !_placedForSelfie(notifier, data)) _selfieGateMisses++;
      final recorder = _nativeRecorder;
      if (recorder != null) {
        // The flow is portrait: the upright frame is the narrow side wide.
        final w = math.min(recorder.previewWidth, recorder.previewHeight);
        final h = math.max(recorder.previewWidth, recorder.previewHeight);
        _offerSelfie(data, (capturing, placed) => _selfieRun.offerNative(
              data,
              width: w,
              height: h,
              capturing: capturing,
              placed: placed,
              grab: () => recorder.captureStill(quality: kNativeSelfieQuality),
            ));
      }
    } else {
      _selfieGateMisses++;
      _selfieRun.miss();
      notifier.reportNoFace();
    }
  }

  /// Android: face reports that failed the selfie gate (out of place, cut off
  /// at the edge, a second face, or none), counted so a still taken from the
  /// recorder's latest frame can tell whether the face held ([_gateHeldSince]).
  int _selfieGateMisses = 0;

  /// The recorder's still is its latest frame, taken after the last face
  /// judged: it counts only if the next two faces reported after it still
  /// pass the gate, with no miss since [misses] was read.
  Future<bool> _gateHeldSince(int misses) async {
    for (var i = 0; i < 2; i++) {
      if (!await _awaitFreshFace(const Duration(milliseconds: 400))) return false;
    }
    return _selfieGateMisses == misses;
  }

  // ── Camera image stream ────────────────────────────────────────────────────

  /// One frame at the detector at a time: a frame that arrives while one is
  /// being analysed is dropped, never queued, so each analysis starts on the
  /// newest frame. The detector is sent the frame cut down
  /// (liveness/detection_frame.dart); [image] itself stays whole for the
  /// selfie, the light, the colour and the flash.
  void _onCameraImage(CameraImage image) {
    if (_processing || !mounted) return;
    _processing = true;

    // Kept whole so flash liveness can sample the face-region RGB. The selfie is
    // NOT encoded from here — it comes from _lastFaceFrameBytes (the last frame
    // with a confirmed face), set in the detection callback below.
    _latestImage = image;

    // Sample brightness (throttled to ~800ms). Only update state when it
    // actually changes to avoid unnecessary rebuilds.
    _checkBrightness(image);
    _checkColour(() => measureCameraImage(image).reading);

    _detector
        .detect(image, sensorOrientation: _sensorOrientation)
        .then((faceData) {
      if (!mounted) { _processing = false; return; }
      final notifier = ref.read(livenessNotifierProvider.notifier);
      if (faceData != null) {
        _lastFaceSeenAt = DateTime.now();
        _lastFace = faceData;
        // Snapshot THIS frame (the one detection ran on) as the selfie source.
        // `image` here is the exact frame that was found to contain a face,
        // and only one that passed the selfie gate's placement: the fallback
        // still is never a frame of the face leaving the circle.
        if (_selfieFromCachedFrame &&
            image.planes.isNotEmpty &&
            _placedForSelfie(notifier, faceData)) {
          final plane = image.planes.first;
          _lastFaceFrameBytes = plane.bytes;
          _lastFaceFrameWidth = image.width;
          _lastFaceFrameHeight = image.height;
          _lastFaceFrameStride = plane.bytesPerRow;
          _lastFaceFrameAt = DateTime.now();
        }
        notifier.processFrame(faceData);
        if (Platform.isIOS) {
          _offerSelfie(faceData, (capturing, placed) => _selfieRun
              .offerBgra(faceData, image, capturing: capturing, placed: placed));
        }
      } else {
        _selfieRun.miss();
        notifier.reportNoFace();
      }
      _processing = false;
    }).catchError((_) { _processing = false; });
  }

  // iOS / Flutter-camera path: sample brightness from the raw frame.
  void _checkBrightness(CameraImage image) =>
      _applyLightLevel(_brightnessSampler.sample(image));

  // Android native-recorder path: classify from the natively-computed luma.
  void _checkBrightnessLuma(double luma) =>
      _applyLightLevel(_brightnessSampler.sampleLuma(luma));

  void _applyLightLevel(_LightLevel? level) {
    if (level == null) return; // not yet time to sample
    final nowDim = level == _LightLevel.dark;
    final nowBright = level == _LightLevel.bright;
    final lights = nowDim && !_litForDimRoom;
    if ((nowDim != _isDim || nowBright != _isBright || lights) && mounted) {
      setState(() {
        _isDim = nowDim;
        _isBright = nowBright;
        if (lights) _litForDimRoom = true;
      });
    }
    // Feed the gate into the liveness state machine so it won't start
    // challenges / auto-capture in poor light (mirrors the web SDK).
    ref.read(livenessNotifierProvider.notifier).setLightingGuidance(
          nowDim ? 'dark' : (nowBright ? 'bright' : null),
        );
  }

  /// One colour reading ([read], at most every
  /// [CameraColourRules.sampleIntervalMs]) into the watch, and its verdict
  /// into the state machine, which holds the start while the feed has no
  /// colour. The journey is told once, when the feed is found colourless
  /// before the liveness ran. While the platform has the check off
  /// (liveness/camera_colour_switch.dart) no frame is read, and a hold set
  /// before it was turned off is let go.
  void _checkColour(ColourReading Function() read) {
    if (!mounted) return;
    final notifier = ref.read(livenessNotifierProvider.notifier);
    if (!ref.read(cameraColourCheckProvider)) {
      if (_colourWatch.state != kInitialColourState) {
        _colourWatch.reset();
        notifier.setCameraColour(kInitialColourState);
      }
      return;
    }
    if (!_colourWatch.due()) return;
    final tripped = _colourWatch.add(read());
    notifier.setCameraColour(_colourWatch.state);
    if (tripped && ref.read(livenessNotifierProvider).noColour) {
      recordJourneyEvent('camera_no_colour');
    }
  }

  // ── Phase handlers ─────────────────────────────────────────────────────────

  /// True where we record the liveness clip concurrently with gesture detection,
  /// so the clip actually shows the gestures being performed AND the selfie is
  /// captured instantly afterwards (no record-then-capture wait).
  ///
  /// **iOS only.** iOS (AVFoundation) happily runs a concurrent video recording
  /// + frame stream on one session. Android (CameraX) does NOT reliably: it caps
  /// concurrent use cases and starves the ImageAnalysis stream while VideoCapture
  /// runs, so ML Kit receives no frames and gesture detection breaks ("no face
  /// detected" — confirmed on a Galaxy S24). On Android we therefore keep a plain
  /// gesture stream and record a short clip at capture time instead (the clip
  /// won't show the gestures, but detection works — the right trade-off).
  bool get _recordsDuringGestures => Platform.isIOS;

  /// iOS-only: encode the selfie straight from a cached BGRA stream frame (no
  /// takePicture / capture-session switch). Android uses takePicture() instead.
  bool get _selfieFromCachedFrame => Platform.isIOS;

  /// Starts the camera feed that drives ML Kit gesture detection. On iOS this is
  /// a video recording with a concurrent frame stream (records the gestures); on
  /// Android it's a plain image stream.
  Future<void> _startGestureFeed() async {
    final cameraNotifier = ref.read(cameraNotifierProvider.notifier);
    if (_recordsDuringGestures) {
      _livenessVideoPath = null; // a fresh recording is in progress
      _recordingFailure = null;
      await cameraNotifier.startVideoRecording(onImage: _onCameraImage);
    } else {
      await cameraNotifier.startStream(_onCameraImage);
    }
  }

  /// Paints the randomized color sequence and correlates the face's reflection.
  ///
  /// Never throws and never blocks completion: a null result is submitted as
  /// "no flash claim" rather than a failure. Ambient light bright enough to
  /// wash out the reflection is a normal outcome (documented fail-soft), and
  /// the server independently re-scores the recording either way — so failing
  /// the user here would lock people out in daylight for no security gain.
  /// Whether a face has been detected within [within]. Fails closed (no
  /// detection yet ⇒ false).
  ///
  /// Used by the flash-abort with a generous window: a full-screen colour flash
  /// can make the face momentarily undetectable, and aborting on a single
  /// dropped frame would be worse than finishing a sequence the face is still
  /// in.
  bool _faceRecentlyPresent(Duration within) {
    final seen = _lastFaceSeenAt;
    return seen != null && DateTime.now().difference(seen) <= within;
  }

  /// "Leave verification?" is up (providers/leave_question_provider.dart):
  /// the step's timed waits hold until it is answered.
  bool get _pausedForQuestion =>
      ref.read(livenessNotifierProvider.notifier).pausedForQuestion;

  /// Holds while the question is up. True when it held, so a timed wait
  /// starts again from now rather than counting the time spent on it.
  Future<bool> _waitOutQuestion() async {
    var held = false;
    while (mounted && _pausedForQuestion) {
      held = true;
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    return held;
  }

  /// Waits for a FRESH face detection (one that lands after this call), up to
  /// [timeout]. Returns false if none arrives.
  ///
  /// The capture gate uses this instead of a recency threshold on the last
  /// timestamp: a stale timestamp from just before the face left could still
  /// fall inside a short window, and that is exactly the "captured a blank
  /// selfie" case. Demanding a detection AFTER the flash ends — with the overlay
  /// gone and detection reliable again — means the face must be there NOW, not
  /// merely have been there a moment ago.
  Future<bool> _awaitFreshFace(Duration timeout) async {
    var since = DateTime.now();
    var deadline = since.add(timeout);
    while (mounted && DateTime.now().isBefore(deadline)) {
      if (await _waitOutQuestion()) {
        since = DateTime.now();
        deadline = since.add(timeout);
        continue;
      }
      final seen = _lastFaceSeenAt;
      if (seen != null && seen.isAfter(since)) return true;
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    return false;
  }

  /// Offers an analysed face to the selfie run during the gestures and the
  /// final capture. Not while the flash paints (a tinted frame is no selfie)
  /// nor with a second face in frame; a broken run clears what was held.
  /// Every face is observed whatever the phase (resting pose, stillness), and
  /// on the final capture each judged frame goes straight to the shutter, so
  /// none is missed between two of its checks.
  ///
  /// Each frame is offered with the selfie gate's placement on that same
  /// frame ([_placedForSelfie]): a frame out of place is never kept, so the
  /// selfie is always a frame that passed the gate (user report 2026-12-12).
  void _offerSelfie(
    LivenessFaceData face,
    void Function(bool capturing, bool placed) offer,
  ) {
    final notifier = ref.read(livenessNotifierProvider.notifier);
    _selfieRun.sync(notifier.runGeneration);
    _selfieRun.observe(face);
    final live = ref.read(livenessNotifierProvider);
    final capturing = live.phase == LivenessPhase.capturing;
    if (!capturing && live.phase != LivenessPhase.challenge) return;
    if (live.multipleFaces || face.faceCount > 1) {
      _selfieRun.miss();
      return;
    }
    if (_flashSequenceRunning.value) return;
    final judgedBefore = _selfieRun.lastVerdictAt;
    offer(capturing, _placedForSelfie(notifier, face));
    final shutter = _shutter;
    final judgedAt = _selfieRun.lastVerdictAt;
    if (!capturing || shutter == null || judgedAt == null) return;
    if (judgedAt == judgedBefore || judgedAt.isBefore(shutter.start)) return;
    // Placed but cut off at the picture's edge reads as off-centre: the
    // line asks for the face back in the middle of the circle.
    _capturePlacement = notifier.capturePlacement(face) ??
        (faceInFrame(face) ? null : 'off_centre');
    shutter.feed(_selfieRun.lastVerdict, judgedAt, placed: _capturePlacement == null);
  }

  /// The selfie gate's placement for [face]: placed in the window as a face
  /// held still is, and the whole face inside the picture.
  bool _placedForSelfie(LivenessNotifier notifier, LivenessFaceData face) =>
      notifier.capturePlacement(face) == null && faceInFrame(face);

  /// The final capture's shutter while it waits (liveness/selfie_shutter.dart).
  SelfieShutter? _shutter;

  /// Where the face sat on the capture's latest judged frame (null: placed).
  String? _capturePlacement;

  /// The final capture (liveness/selfie_shutter.dart): waits for a frame that
  /// could be the selfie, saying what to fix, then answers whether to take the
  /// run's best frame or, when none ever qualified, the photo as before. Null
  /// when the run broke instead (the face left for a second, or the
  /// continuity guard fired), already reported.
  Future<SelfieShutterCall?> _awaitSelfie() async {
    if (!_selfieRunActive) return SelfieShutterCall.fallback;
    try {
      return await _runShutter();
    } finally {
      _shutter = null;
    }
  }

  Future<SelfieShutterCall?> _runShutter() async {
    final notifier = ref.read(livenessNotifierProvider.notifier);
    var shutter = _shutter = SelfieShutter(DateTime.now());
    _capturePlacement = null;
    while (mounted) {
      // The question is up: the shutter's wait (and its face-lost clock)
      // starts again once it is answered.
      if (await _waitOutQuestion()) {
        shutter = _shutter = SelfieShutter(DateTime.now());
        continue;
      }
      final now = DateTime.now();
      _selfieRun.sync(notifier.runGeneration);
      if (notifier.integrityBroken) {
        _capturingHandled = false;
        _flashResult = null;
        notifier.reportIntegrityFailure();
        return null;
      }
      if (ref.read(livenessNotifierProvider).phase != LivenessPhase.capturing) {
        _capturingHandled = false;
        return null;
      }
      if (shutter.faceLost(now, _lastFaceSeenAt)) {
        _capturingHandled = false;
        _flashResult = null;
        notifier.failFaceLost();
        return null;
      }
      final call = shutter.decide(now, hasBest: _selfieRun.candidates.best != null);
      if (call != SelfieShutterCall.wait) return call;
      if (shutter.shouldGuide(now) && !shutter.holding) {
        final placement = _capturePlacement;
        notifier.showSelfieGuidance(
          selfieGuidanceFor(_selfieRun.lastVerdict, placed: placement == null),
          placement: placement,
        );
      }
      await Future<void>.delayed(kSelfieShutterPoll);
    }
    return null;
  }

  /// Takes the run's best frame as the selfie, cut to the standard frame, and
  /// stops the recording behind it. False only when it could not be encoded.
  ///
  /// A frame that measures soft is still taken, as the React Native SDK takes
  /// it: the measure is a notice, never a gate (utils/selfie_sharpness.dart).
  /// It used to send the capture on to the straight-face wait and up to three
  /// bursts with quiet retakes, several seconds more in a dim room; now a soft
  /// selfie shows the review with its notice and Retake instead, and Core's
  /// selfie check still asks for a retake of a blurry one.
  ///
  /// The capture completes on the selfie alone, as React Native's does: the
  /// frame it was cut from (for the review) is encoded beside it, and its
  /// sharpness measured after it, both landing during the close
  /// ([_finishSelfieBehind]). They used to run one after another before the
  /// shutter: the selfie, then the measure beside the review frame, about a
  /// second on a 1080p iPhone frame (user report 2026-12-12: "the selfie
  /// capture still delays on flutter").
  Future<bool> _takeChosenSelfie() async {
    final scene = _selfieRun.encodeBestScene();
    final chosen = await _selfieRun.encodeBest(facing: _faceCameraFacing);
    if (!mounted || chosen == null) return false;
    ref.read(livenessNotifierProvider.notifier).captureSelfieEncoded(chosen);
    _finishSelfieBehind(
      chosen,
      scene,
      taken: ref.read(livenessNotifierProvider).selfieBase64,
    );
    final nativeRecorder = _nativeRecorder;
    if (_useNativeRecorder && nativeRecorder != null) {
      _pendingRecordingStop = _stopNativeRecordingInBackground(nativeRecorder);
    } else if (_recordsDuringGestures) {
      _pendingRecordingStop =
          _stopRecordingInBackground(ref.read(cameraNotifierProvider.notifier));
    }
    return true;
  }

  /// The review frame and the softness of the selfie just shown are still on
  /// their way: the review (or the hand-over) waits for them. They take a
  /// fraction of the close (kLivenessScanHoldMs), so in practice it never
  /// waits.
  bool _selfieExtrasPending = false;

  /// Counts the selfies taken, so the extras of one a retake discarded are
  /// dropped.
  int _selfieExtrasRun = 0;

  /// Measures [selfie]'s sharpness (utils/selfie_sharpness.dart) and attaches
  /// [scene], the frame it was cut from, once both land, for the selfie
  /// [taken] (the state's copy). Never throws.
  void _finishSelfieBehind(
    Uint8List selfie,
    Future<SelfieScene?> scene, {
    required String? taken,
  }) {
    if (taken == null) return;
    final run = ++_selfieExtrasRun;
    _selfieExtrasPending = true;
    () async {
      double? score;
      SelfieScene? shown;
      try {
        final measured = compute(measureSelfieSharpnessBytes, selfie)
            .catchError((Object _) => null);
        shown = await scene.catchError((Object _) => null);
        score = await measured;
      } finally {
        if (mounted && run == _selfieExtrasRun) {
          _selfieExtrasPending = false;
          final still =
              identical(ref.read(livenessNotifierProvider).selfieBase64, taken);
          if (still) {
            _softSelfie = isSelfieBlurry(score);
            if (shown != null) {
              ref
                  .read(livenessNotifierProvider.notifier)
                  .attachSelfieScene(shown, forSelfie: taken);
              // Centrally too: the liveness provider dies with the step, and
              // "Selfie already taken" draws the scene from here.
              ref
                  .read(kYCNotifierProvider.notifier)
                  .attachSelfieScene(shown, forSelfie: taken);
            }
          }
        }
      }
    }();
  }

  /// Where the face is in a still taken without a candidate: the last
  /// analysed face moved into the still's pixels (selfie_pick.dart).
  SelfieFace? _lastFaceInStill({required bool ios}) {
    final face = _lastFace;
    return face == null ? null : SelfieFace.inStill(face, ios: ios);
  }

  /// Waits until the face has looked straight at the camera for a moment
  /// (capture_pose.dart), saying so if it does not settle by itself. Returns
  /// after [kStraightTimeout] whatever the face is doing: the photo is then
  /// taken as it always was, since nobody may be trapped on the camera.
  Future<void> _awaitStraightFace() async {
    final watch = StraightWatch();
    var started = DateTime.now();
    DateTime? fedAt;
    while (mounted) {
      if (await _waitOutQuestion()) {
        started = DateTime.now();
        continue;
      }
      final now = DateTime.now();
      final waited = now.difference(started);
      if (waited >= kStraightTimeout) return;
      final seen = _lastFaceSeenAt;
      final face = _lastFace;
      // Each frame counts once; a stale one says nothing about now.
      if (face != null && seen != null && seen != fedAt && seen.isAfter(started)) {
        fedAt = seen;
        if (watch.update(face, seen)) return;
      }
      if (waited >= kStraightPromptAfter) {
        ref.read(livenessNotifierProvider.notifier).askForStraightFace();
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
  }

  /// Drops back to positioning after the face was lost, instead of capturing an
  /// empty frame. The camera keeps running, so the user simply re-frames and the
  /// gate fires again — no teardown, no permission re-prompt.
  Future<void> _restartAfterFaceLost() async {
    _capturingHandled = false;
    _flashResult = null; // a partial flash from the abandoned attempt isn't ours to claim
    ref.read(livenessNotifierProvider.notifier).reset();
  }

  /// The preview circle's rect in screen coordinates, for the flash hole. Null
  /// if it can't be measured (fall back to a plain fullscreen flash).
  Rect? _previewCircleRect() {
    final box = _previewKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// Runs the flash (and its one retry when unmeasurable), and answers what the
  /// step should do next (flash_outcome.dart). Null when no flash runs: the mode
  /// has none, or a flash-only check already fell back to gestures.
  Future<FlashOutcome?> _runFlashChallenge() async {
    final config = ref.read(verificationConfigProvider);
    if (!config.livenessMode.runsFlash) return null;
    if (ref.read(livenessNotifierProvider.notifier).fellBackToGestures) {
      return null;
    }

    // The hold line ("Hold still. The screen will flash briefly") is said to
    // the end: the flash measures light, not sound, so nothing needs it cut
    // off. Only a line still waiting is dropped, being out of date now.
    _speaker.skipWaiting();

    // Painted into the ROOT overlay, above the sheet. The screen is the light
    // source here, so the color has to fill the display — a fill inside the
    // sheet's body would leave the status bar and backdrop dark and cut the
    // emitted light, which is the signal being measured.
    //
    // A live preview circle rides ON TOP of the flash so the user can still see
    // themselves and stay in frame — the fullscreen colour used to blind them,
    // which is how a drifted face went unnoticed until it captured nothing. The
    // circle is ~1-2% of the screen, so it barely dents the emitted light, and
    // because it looks the same in the neutral and lit frames it cancels out of
    // the baseline-vs-lit comparison rather than corrupting it.
    final overlay = Overlay.of(context, rootOverlay: true);
    // Where the real preview circle sits on screen. The flash paints everywhere
    // EXCEPT here, so the live preview shows through the hole — fixed in place,
    // never a second preview that jumps in and out (which is what shook).
    final holeRect = _previewCircleRect();
    final entry = OverlayEntry(
      builder: (_) => ListenableBuilder(
        listenable: Listenable.merge([_flashColor, _flashSequenceRunning]),
        builder: (_, __) {
          // Black between colours while the sequence measures, whatever the
          // theme behind: a light screen would lift every neutral frame and
          // read the reflection backwards.
          final color = flashOverlayColor(
            flashColor: _flashColor.value,
            sequenceRunning: _flashSequenceRunning.value,
          );
          return IgnorePointer(
            child: color == null
                ? const SizedBox.shrink()
                : SizedBox.expand(
                    child: CustomPaint(
                      painter: _FlashHolePainter(color: color, hole: holeRect),
                    ),
                  ),
          );
        },
      ),
    );
    overlay.insert(entry);

    // Raise the screen and freeze white balance / exposure BEFORE any sampling.
    // Auto white balance exists to cancel colour casts, so left running it
    // erases the reflection we measure; and the screen is the light source, so
    // a dim display simply produces nothing to measure.
    final cameraNotifier = ref.read(cameraNotifierProvider.notifier);
    // Dark from here: exposure locks on the black neutral frame the colours
    // are then measured against, as it did under the dark theme.
    _flashSequenceRunning.value = true;
    await beginFlashTuning(
      lockExposure: () => cameraNotifier.setExposureLocked(true),
    );

    var retries = 0;
    var outcome = FlashOutcome.pass;
    try {
      final notifier = ref.read(livenessNotifierProvider.notifier);
      while (true) {
        if (!mounted) return null;
        _flashSequenceRunning.value = true;
        final pauses = notifier.questionPauses;
        // The flash is a step in the progress indicator; the provider cannot
        // see the sequence finish, so it is told (after the loop).
        _flashResult = await runFlashChallenge(
          latestRgb: _flashRgbSample,
          paint: (color) => _flashColor.value = color,
          // Core's colours in Core's order when its plan came in time, the
          // retry included: the claim names that plan, and Core reads any
          // other colours as a replaced camera feed. Otherwise the SDK's own
          // pick of the per-flow length (default 4), clamped to the palette
          // by generateFlashSequence, which Core records as unplanned.
          sequence: ref.read(livenessNotifierProvider.notifier).plannedFlash ??
              generateFlashSequence(config.flashSequenceLength),
          // Abort if the face has been gone for a while — no point flashing at an
          // empty frame for the full sequence. Generous window so a colour flash
          // briefly hiding the face doesn't cut a sequence it's still in.
          // Also stops the moment the session can no longer vouch for who is in
          // frame — a second face during the flash used to be ignored outright,
          // which made the one measurement that proves liveness the one moment
          // anybody could stand in shot.
          // And the moment "Leave verification?" opens: a sequence the
          // person stopped watching measures nothing.
          isActive: () =>
              mounted &&
              !notifier.integrityBroken &&
              !notifier.pausedForQuestion &&
              _faceRecentlyPresent(const Duration(milliseconds: 1500)),
        );
        if (notifier.questionPauses != pauses) {
          // Cut by the question: Keep going runs a fresh sequence from the
          // start, not counted as a retry, unless the run started again.
          _flashResult = null;
          _flashColor.value = null;
          _flashSequenceRunning.value = false;
          await _waitOutQuestion();
          if (!mounted) return null;
          if (ref.read(livenessNotifierProvider).phase != LivenessPhase.capturing) {
            return null;
          }
          continue;
        }
        outcome = flashOutcome(
          result: _flashResult,
          mode: config.livenessMode,
          retriesUsed: retries,
        );
        if (outcome != FlashOutcome.retry) break;
        // Unmeasurable: ask them out of bright light, then a fresh sequence.
        retries++;
        if (!mounted) return null;
        // Lift the black while the retry guidance is on screen to be read.
        _flashSequenceRunning.value = false;
        ref.read(livenessNotifierProvider.notifier).showFlashRetryGuidance();
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        if (!mounted ||
            ref.read(livenessNotifierProvider.notifier).integrityBroken) {
          break;
        }
      }
      if (mounted) {
        ref.read(livenessNotifierProvider.notifier).markFlashStepComplete();
      }
    } finally {
      _flashColor.value = null;
      if (mounted) _flashSequenceRunning.value = false;
      entry.remove();
      // Unconditional: the user's brightness is theirs, and a still-locked
      // exposure would degrade the selfie captured moments later.
      await endFlashTuning(
        unlockExposure: () => cameraNotifier.setExposureLocked(false),
      );
    }
    return outcome;
  }

  /// Acts on a flash outcome from the capture seam. True when capture should
  /// stop here: the check failed, or gestures now have to run first.
  bool _stopAfterFlash(FlashOutcome? outcome) {
    final notifier = ref.read(livenessNotifierProvider.notifier);
    if (outcome == FlashOutcome.fail) {
      _capturingHandled = false;
      notifier.failFlash();
      return true;
    }
    if (outcome == FlashOutcome.fallbackGestures) {
      // The capture seam runs again once the gestures pass; the flash is
      // settled by then (fellBackToGestures), so it does not run twice.
      _capturingHandled = false;
      notifier.startFallbackGestures();
      return true;
    }
    return false;
  }

  Future<void> _handleCapture() async {
    if (_capturingHandled) return;
    _capturingHandled = true;

    // Flash liveness runs HERE — after positioning/gestures, before the still,
    // while the liveness video is recording so the flashes land inside the clip
    // the server re-scores. Both platforms record continuously by now: iOS via
    // the gesture recording (since the step opened), Android via the native
    // CameraX recorder (started at init). _runFlashChallenge no-ops off flash
    // mode and reads its reflection samples per platform (_flashRgbSample).
    if (_recordsDuringGestures || _useNativeRecorder) {
      final outcome = await _runFlashChallenge();
      if (!mounted) return;
      // The run started again while "Leave verification?" was up.
      if (ref.read(livenessNotifierProvider).phase != LivenessPhase.capturing) {
        _capturingHandled = false;
        return;
      }
      final broken = ref.read(livenessNotifierProvider.notifier).integrityBroken;
      if (!broken && _stopAfterFlash(outcome)) return;
    }

    // A second face appeared while the flash ran. Aborting the flash is not
    // enough on its own — the still is taken moments later, and capturing it
    // would attribute somebody else's challenges to whoever is in shot now.
    final notifier = ref.read(livenessNotifierProvider.notifier);
    if (notifier.integrityBroken) {
      _capturingHandled = false;
      // A partial flash from an attempt we're discarding isn't ours to claim.
      _flashResult = null;
      // Report NOW, not during the flash: the overlay is gone, so the screen
      // can re-lay out without the preview circle sliding away from the hole
      // that was cut for it.
      notifier.reportIntegrityFailure();
      return;
    }

    // The selfie is CHOSEN from the live run (liveness/selfie_pick.dart):
    // frames were scored through the gestures, and the capture waits for one
    // facing the camera, eyes open and close enough, or after a fair chance
    // takes the run's best. Only a frame whose face had held still counts
    // (selfie_pick.dart, SelfieSteadiness). The face leaving for a second
    // breaks the run.
    final call = await _awaitSelfie();
    if (!mounted || call == null) return;
    if (call == SelfieShutterCall.useBest && await _takeChosenSelfie()) return;
    if (!mounted) return;

    // No frame of the run qualified (or it would not encode): the photo is
    // taken as it was, still cut to the standard frame around the last face.
    // When the shutter gave up after its own wait, a placed face is taken at
    // once, one photo and no retakes, as the React Native SDK takes it: the
    // straight-face wait and the soft retakes would only add seconds to a
    // capture that has already waited.
    final gaveUp = call == SelfieShutterCall.fallback && _selfieRunActive;
    if (!gaveUp) await _awaitStraightFace();
    if (!mounted) return;
    final burst = gaveUp ? 1 : kStillBurst;
    final retakes = gaveUp ? 0 : kSoftRetakes;

    // Don't capture an empty frame. The face can leave during the flash and
    // every branch below would happily save whatever's there. Require a FRESH
    // detection now — the face must be present at capture time, not merely have
    // been a moment ago — else drop back to positioning and re-frame.
    if (!await _awaitFreshFace(const Duration(milliseconds: 1500))) {
      await _restartAfterFaceLost();
      return;
    }
    if (!mounted) return;

    // Android native path: grab the selfie still straight from the live analysis
    // stream and show it immediately, THEN finalize the gesture recording in the
    // background. captureStill() reads the latest stream frame and is independent
    // of the MediaCodec recording, so we don't make the user wait for the MP4
    // muxer to flush (that finalization was the post-gesture stall). Mirrors the
    // iOS fast path.
    final nativeRecorder = _nativeRecorder;
    if (_useNativeRecorder && nativeRecorder != null) {
      // The native still is already a rotated, mirrored JPEG of a PREVIEW
      // frame, so it is only size-bounded (under 1 MB), never exposure-lifted:
      // the lift is tuned for takePicture stills and brightened this frame
      // past what the user saw on screen.
      final processed = await _sharpestStill(() async {
        final misses = _selfieGateMisses;
        final takenAt = DateTime.now();
        final selfie = await nativeRecorder.captureStill(
          quality: CaptureConfig.selfieImageQuality,
        );
        // Never a still of the face leaving the circle (user report
        // 2026-12-12): one taken as the face strayed is not kept.
        if (selfie == null || !await _gateHeldSince(misses)) return null;
        final processed = await processSelfieStreamStill(selfie,
            cut: _lastFaceInStill(ios: false));
        // The recorder's still is a frame it encoded itself (no EXIF): the
        // selfie's details are what the capture knows of the frame.
        rememberFileMetadata(
            processed,
            frameCaptureMetadata(
              takenAt: takenAt,
              width: math.min(nativeRecorder.previewWidth, nativeRecorder.previewHeight),
              height: math.max(nativeRecorder.previewWidth, nativeRecorder.previewHeight),
              facing: _faceCameraFacing,
            ));
        return processed;
      }, burst: burst, retakes: retakes);
      if (!mounted) return;

      if (processed != null) {
        ref
            .read(livenessNotifierProvider.notifier)
            .captureSelfieEncoded(processed);
        // Stop the gesture recording after the selfie is already shown — the
        // video→idle teardown never blocks the user. The upload step awaits this.
        _pendingRecordingStop = _stopNativeRecordingInBackground(nativeRecorder);
        return;
      }

      // Still capture failed — discard the recording and restart so the user can
      // retry.
      _capturingHandled = false;
      _livenessVideoPath = null;
      _recordingFailure = null;
      await nativeRecorder.stopRecording();
      if (!mounted) return;
      await nativeRecorder.startRecording(audio: _recordAudio);
      ref.read(livenessNotifierProvider.notifier).reset();
      return;
    }

    final cameraNotifier = ref.read(cameraNotifierProvider.notifier);

    // iOS fast path: encode the selfie from the live frame cached during "hold
    // still" — no takePicture(), no video→photo capture-session switch (that
    // switch was the multi-second stall). The gesture video keeps recording; we
    // stop it in the background after the selfie is shown.
    if (_selfieFromCachedFrame) {
      // The last frame with a CONFIRMED face, not the latest frame — the latest
      // may be blank if the face just left. The capture gate above guaranteed a
      // fresh face, so this is both recent AND non-empty.
      final selfie = await _sharpestStill(() async {
        final frame = _lastFaceFrameBytes;
        if (frame == null || _lastFaceFrameWidth <= 0) return null;
        final width = _lastFaceFrameWidth, height = _lastFaceFrameHeight;
        final takenAt = _lastFaceFrameAt ?? DateTime.now();
        final selfie = await processSelfieFrame(
          bytes: frame,
          width: width,
          height: height,
          bytesPerRow: _lastFaceFrameStride,
          bgra: true,           // iOS stream is BGRA8888
          // The iOS camera plugin already delivers front-camera stream frames
          // mirrored (matching the mirrored preview), so flipping again would
          // UN-mirror the selfie. Keep it as-is to preserve the selfie mirror.
          mirror: false,
          cut: _lastFaceInStill(ios: true),
        );
        // A stream frame carries no EXIF: the selfie's details are what the
        // capture knows of the frame.
        if (selfie != null) {
          rememberFileMetadata(
              selfie,
              frameCaptureMetadata(
                takenAt: takenAt,
                width: width,
                height: height,
                facing: _faceCameraFacing,
              ));
        }
        return selfie;
      }, burst: burst, retakes: retakes);
      if (!mounted) return;

      if (selfie != null) {
        ref
            .read(livenessNotifierProvider.notifier)
            .captureSelfieEncoded(selfie);
        _pendingRecordingStop = _stopRecordingInBackground(cameraNotifier);
        return;
      }
      // Frame encode failed — fall through to the still-capture path.
    }

    if (_recordsDuringGestures) {
      // iOS fallback (cached-frame encode failed): the gesture video has been
      // recording — stop it and grab its path, then take the still.
      final videoPath = await cameraNotifier.stopVideoRecording();
      if (!mounted) return;
      if (videoPath != null) _livenessVideoPath = videoPath;
    } else {
      // Android: gesture detection ran on a plain image stream (CameraX can't
      // reliably record + stream at once), so nothing is recording yet. Record a
      // short liveness clip now, before the still. (Clip shows the post-gesture
      // face rather than the gestures themselves — the working-detection trade.)
      await cameraNotifier.startVideoRecording();
      if (!mounted) return;
      // Flash inside the recording window so the clip carries the sequence the
      // server verifies. When flash isn't configured this is the original
      // fixed-length clip.
      final flashes = ref.read(verificationConfigProvider).livenessMode.runsFlash &&
          !ref.read(livenessNotifierProvider.notifier).fellBackToGestures;
      if (flashes) {
        final outcome = await _runFlashChallenge();
        if (!mounted) return;
        // The run started again while "Leave verification?" was up: this
        // clip is discarded as a failed one's is.
        final restarted =
            ref.read(livenessNotifierProvider).phase != LivenessPhase.capturing;
        if (restarted ||
            outcome == FlashOutcome.fail ||
            outcome == FlashOutcome.fallbackGestures) {
          // This clip is discarded: the next capture records its own.
          await cameraNotifier.stopVideoRecording();
          if (!mounted) return;
          await _startGestureFeed();
          if (restarted) {
            _capturingHandled = false;
          } else {
            _stopAfterFlash(outcome);
          }
          return;
        }
      } else {
        await Future<void>.delayed(const Duration(seconds: 2));
      }
      if (!mounted) return;
      final videoPath = await cameraNotifier.stopVideoRecording();
      if (!mounted) return;
      if (videoPath != null) _livenessVideoPath = videoPath;
    }

    // Not while "Leave verification?" is up: the photo waits for the answer.
    await _waitOutQuestion();
    if (!mounted) return;
    if (ref.read(livenessNotifierProvider).phase != LivenessPhase.capturing) {
      _capturingHandled = false;
      return;
    }
    final takenAt = DateTime.now();
    final bytes = await cameraNotifier.captureImage();
    if (!mounted) return;

    if (bytes == null) {
      _capturingHandled = false;
      _livenessVideoPath = null;
      _recordingFailure = null;
      await _startGestureFeed();
      ref.read(livenessNotifierProvider.notifier).reset();
      return;
    }

    // A full-resolution picture shares no pixels with the analysed frames, so
    // the face is taken where the capture put it: centred in the circle.
    final face = _lastFace;
    await ref.read(livenessNotifierProvider.notifier).captureSelfie(
          bytes,
          cut: face == null
              ? null
              : SelfieFace(centreX: 0.5, centreY: 0.5, width: face.faceSizeRatio),
          takenAt: takenAt,
          facing: _faceCameraFacing,
        );
  }

  /// Stops the gesture recording after the selfie is already shown, so the
  /// video→idle teardown never blocks the user. Best-effort.
  Future<void> _stopRecordingInBackground(CameraNotifier cameraNotifier) async {
    try {
      final videoPath = await cameraNotifier.stopVideoRecording();
      if (videoPath != null) {
        _livenessVideoPath = videoPath;
      } else {
        _recordingFailure = 'recording_empty';
      }
    } catch (e) {
      // Best-effort: the verification proceeds without the liveness video, but
      // the failure is reported rather than swallowed.
      _recordingFailure = 'recording_empty';
      if (kDebugMode) debugPrint('KYC liveness recording stop failed: $e');
    }
  }

  /// Android equivalent of [_stopRecordingInBackground]: finalizes the native
  /// gesture recording (MP4 muxer flush) after the selfie is already on screen,
  /// so the user never waits on it. Best-effort.
  Future<void> _stopNativeRecordingInBackground(
      NativeLivenessRecorder recorder) async {
    try {
      final videoPath = await recorder.stopRecording();
      if (videoPath != null) {
        _livenessVideoPath = videoPath;
      } else {
        _recordingFailure = 'recording_empty';
      }
    } catch (e) {
      // Best-effort, but reported (see _stopRecordingInBackground).
      _recordingFailure = 'recording_empty';
      if (kDebugMode) {
        debugPrint('KYC native liveness recording stop failed: $e');
      }
    }
  }

  /// Takes the iPhone's depth frame for the selfie just taken: waits for the
  /// live preview to leave the screen and the recording to finish, closes the
  /// plugin's camera, then reads one frame from the TrueDepth camera. Null
  /// when called off, or when there is no frame. Never throws.
  Future<Uint8List?> _takeDepthFrame() async {
    final run = _depthRun;
    final gone = _previewGone = Completer<bool>();
    // Read now: the screen may be gone by the time the preview is.
    final cameraNotifier = ref.read(cameraNotifierProvider.notifier);
    if (!await gone.future || run != _depthRun) return null;
    // Set after the selfie went up, so read only now. The camera cannot be
    // closed under a recording that is still being written.
    final recordingStop = _pendingRecordingStop;
    if (recordingStop != null) {
      await recordingStop.timeout(const Duration(seconds: 3), onTimeout: () {});
    }
    if (run != _depthRun) return null;
    _cameraReleasedForDepth = true;
    try {
      await cameraNotifier.release();
    } catch (_) {
      // The provider was disposed with the screen and closed the camera itself.
    }
    await CameraNotifier.closed.timeout(const Duration(seconds: 2), onTimeout: () {});
    if (run != _depthRun) return null;
    final png = await captureDepthPng();
    return run == _depthRun ? png : null;
  }

  /// A retake drops the depth frame of the selfie it discards.
  void _dropDepthFrame() {
    _depthRun++;
    _pendingDepth = null;
    final gone = _previewGone;
    if (gone != null && !gone.isCompleted) gone.complete(false);
    _previewGone = null;
  }

  /// Uploads the depth frame, when there is one, and records its media id and
  /// hash for the submit. Best-effort: never fails the selfie's upload.
  /// Runs on after the screen has gone, so [notifier] is passed in, never
  /// read through `ref`.
  Future<void> _uploadDepthFrame(
    VerificationApiService api,
    VerificationNotifier notifier,
    void Function(void Function() write) report,
  ) async {
    final pending = _pendingDepth;
    if (pending == null) return;
    // Taken once: a retried upload does not send it again.
    _pendingDepth = null;
    try {
      final png = await pending.timeout(
        kDepthFrameTimeout + const Duration(seconds: 3),
        onTimeout: () => null,
      );
      if (png == null) return;
      final mediaId = await withRetry(
        () => api.upload(png, 'image/png', MediaType.livenessDepth),
      );
      report(() => notifier.setMediaId('livenessDepth', mediaId));
      report(() => notifier.setUploadSha256('livenessDepth',
          mediaId: mediaId, sha256: uploadSha256(png)));
    } catch (e) {
      if (kDebugMode) debugPrint('KYC depth frame upload failed: $e');
    }
  }

  void _handleComplete(String selfieBase64) {
    if (_completionHandled) return;
    _completionHandled = true;

    // Record WHICH liveness method ran and how it went. Submitted with the
    // verification so the server can re-score the recording against the claimed
    // flash sequence — without this the capture is unverifiable after the fact.
    ref.read(kYCNotifierProvider.notifier).setLivenessIntegrity(
          livenessIntegrityClaim(
            // A flash-only check that fell back to gestures ran both.
            mode: ref.read(livenessNotifierProvider.notifier).fellBackToGestures
                ? 'both'
                : ref.read(verificationConfigProvider).livenessMode,
            // Which prompts ran, so the server knows whether a turn was asked
            // for (its shape-from-movement verdict depends on it).
            challenges: livenessClaimChallenges(
              mode: ref.read(verificationConfigProvider).livenessMode,
              gestures:
                  ref.read(livenessNotifierProvider.notifier).challengesRun,
              fellBackToGestures: ref
                  .read(livenessNotifierProvider.notifier)
                  .fellBackToGestures,
            ),
            promptTimes:
                ref.read(livenessNotifierProvider.notifier).promptTimes,
            // Core's head-direction plan, when the directions asked were its.
            directionPlanId:
                ref.read(livenessNotifierProvider.notifier).directionPlanId,
            flash: _flashResult,
          ),
        );
    // The camera the face check used, and the phone's own front camera it is
    // expected to be (config/capture_cameras.dart). The Android recorder opens
    // the default front camera; the plugin path names the one it opened.
    final opened =
        ref.read(cameraNotifierProvider.notifier).controller?.description;
    ref.read(kYCNotifierProvider.notifier).setFaceCamera(faceCameraIntegrity(
          _useNativeRecorder ? frontCameraWireName() : cameraWireName(opened),
          _useNativeRecorder ? frontCameraWireName() : _expectedFaceCamera,
        ));
    // Keep the preview CENTRALLY too: this screen's state and the autoDispose
    // liveness provider die on step change, and the central copy is what lets
    // a return land on this review instead of a fresh gesture run.
    // The frame it was cut from goes with it when it is already here (else
    // _finishSelfieBehind attaches it), so a return draws the same scene.
    ref.read(kYCNotifierProvider.notifier).setSelfieImage(selfieBase64,
        scene: ref.read(livenessNotifierProvider).selfieScene);
    // The iPhone's depth frame, once the preview has gone (depth_frame.dart).
    // Before the upload starts, which waits on it.
    if (Platform.isIOS && !_useNativeRecorder) _pendingDepth = _takeDepthFrame();
    // Eagerly upload the selfie (and best-effort liveness video) the moment it's
    // shown, so the network round-trip overlaps the user's review instead of
    // blocking after they tap Continue. Both review buttons are disabled while
    // _isUploadingSelfie is true, so this in-flight upload can't race a retake;
    // Continue then advances instantly once the mediaId is set.
    _uploadSelfieAndVideo();
  }

  /// Compress + upload the captured selfie to /api/v1/upload (plus the
  /// best-effort liveness video) and store the returned mediaIds in state.
  /// Runs eagerly when the selfie is first shown ([_handleComplete]); does NOT
  /// advance the flow — [_onSelfieAccepted] does that once the user confirms.
  ///
  /// The continuation OUTLIVES this screen on purpose: with the review hidden
  /// the flow hands over while the upload is still in flight, and the
  /// submitted screen waits on the provider's record (`selfieUpload`), so the
  /// media ids and the record are written whether or not the screen is still
  /// mounted. Only the local UI state is guarded on [mounted].
  Future<void> _uploadSelfieAndVideo() async {
    if (_isUploadingSelfie) return;
    final selfieBase64 = ref.read(livenessNotifierProvider).selfieBase64 ??
        ref.read(kYCNotifierProvider).selfieImage;
    if (selfieBase64 == null) return;

    setState(() {
      _isUploadingSelfie = true;
      _selfieUploadError = null;
      _selfieRetryInfo = null;
    });
    // Captured before the first await: `ref` is unusable once disposed, and a
    // closed flow's notifier refuses writes, which is what the guard swallows.
    final notifier = ref.read(kYCNotifierProvider.notifier);
    void report(void Function() write) {
      try {
        write();
      } catch (_) {
        /* the flow was closed under the upload; nothing left to tell */
      }
    }

    // The provider-side progress report: the biometric scopes hand over
    // before this lands, and the submitted screen waits on THIS
    // (config/selfie_upload_wait.dart).
    report(() => notifier.setSelfieUpload(SelfieUploadState.uploading));

    try {
      final api = notifier.api;

      // The selfie was already encoded under CaptureConfig.selfieMaxBytes
      // (<1 MB) while keeping facial detail — upload as-is; a second pass would
      // only cost quality.
      final bytes = base64Decode(selfieBase64);
      if (kDebugMode) {
        debugPrint(
          'KYC selfie upload size: ${(bytes.length / 1024).toStringAsFixed(0)} KB',
        );
      }

      // Retried on transient failures (network / timeout / 5xx).
      final selfieMediaId = await withRetry(
        () => api.upload(bytes, 'image/jpeg', MediaType.selfie),
        onRetry: (attempt, total) {
          if (mounted) setState(() => _selfieRetryInfo = (attempt: attempt, total: total));
        },
      );
      if (mounted) setState(() => _selfieRetryInfo = null);
      report(() => notifier.setMediaId('selfie', selfieMediaId));
      // Can the face comparison read it? Asked now, beside the video upload,
      // so a selfie it cannot read is taken again before the verification is
      // charged and held or declined.
      unawaited(_checkSelfie(selfieMediaId));
      // The hash of exactly what was sent, for the signed capture at submit.
      report(() => notifier.setUploadSha256('selfie',
          mediaId: selfieMediaId, sha256: uploadSha256(bytes)));

      // The gesture recording finalizes in the background after the selfie is
      // shown; wait for that (bounded) so its path is set before we read it. A
      // stuck muxer can't hang the upload — we proceed without the video.
      if (_pendingRecordingStop != null) {
        await _pendingRecordingStop!
            .timeout(const Duration(seconds: 3), onTimeout: () {});
      }

      // Upload the recorded liveness video (best-effort — proceed if the
      // recording was unavailable or its upload fails after retries).
      // What happened to it is reported with the claim: the server records a
      // missing recording as a finding, and the cause makes it actionable.
      Map<String, dynamic> videoReport;
      if (_livenessVideoPath != null) {
        // Shrinking and uploading fail for different reasons, and Core names
        // each (compression_failed, upload_failed): one catch for both hid
        // which step lost iPhone head-directions videos (2026-11-18).
        // prepareVideo answers null when nothing under Core's upload limit
        // could be made of the clip.
        Uint8List? videoBytes;
        try {
          final prepared = await prepareVideo(
            _livenessVideoPath!,
            label: 'liveness video',
          );
          videoBytes = prepared?.bytes;
        } catch (e) {
          if (kDebugMode) debugPrint('KYC liveness video compression failed: $e');
        }
        if (videoBytes == null) {
          videoReport = {'recorded': false, 'failure': 'compression_failed'};
        } else if (videoBytes.isEmpty) {
          videoReport = {'recorded': false, 'failure': 'recording_empty'};
        } else {
          try {
            final upload = videoBytes;
            final videoMediaId = await withRetry(
              () => api.upload(upload, 'video/mp4', MediaType.livenessVideo),
            );
            report(() => notifier.setMediaId('livenessVideo', videoMediaId));
            report(() => notifier.setUploadSha256('livenessVideo',
                mediaId: videoMediaId, sha256: uploadSha256(upload)));
            videoReport = {'recorded': true};
          } catch (e) {
            // Best-effort — the verification proceeds without the liveness video.
            if (kDebugMode) debugPrint('KYC liveness video upload failed: $e');
            videoReport = {'recorded': false, 'failure': 'upload_failed'};
          }
        }
      } else {
        videoReport = {
          'recorded': false,
          'failure': _recordingFailure ?? 'recording_missing',
        };
      }
      report(() => notifier.setLivenessVideoReport(videoReport));

      // The iPhone depth frame (depth_frame.dart), before the upload reports
      // done: the submit only sends what has landed by then.
      await _uploadDepthFrame(api, notifier, report);

      if (mounted) setState(() => _isUploadingSelfie = false);
      report(() => notifier.setSelfieUpload(SelfieUploadState.done));
    } catch (e) {
      // Retries exhausted — show the inline error AND report a typed error.
      final verificationError = mapToVerificationError(e,
          context: ErrorContext.upload, t: ref.read(verificationTextProvider));
      if (mounted) {
        setState(() {
          _isUploadingSelfie = false;
          _selfieRetryInfo = null;
          _selfieUploadError = verificationError.message;
        });
      }
      report(() => notifier.setSelfieUpload(SelfieUploadState.failed(verificationError.message)));
      widget.onError?.call(verificationError);
      // The sheet says why; Try again sends the same selfie and the same
      // recording again, without a retake. The review keeps its alert and
      // its Try Again. Not over a screen that has handed over, and not for a
      // refused session (cancelled, declined, credits), which is no upload problem.
      const sendFailures = {'upload_failed', 'network_error'};
      if (mounted && sendFailures.contains(verificationError.code)) {
        unawaited(showUploadErrorSheet(
          context,
          e,
          onRetry: () => unawaited(_uploadSelfieAndVideo()),
          messageKeys: kSelfieUploadMessageKeys,
        ));
      }
    }
  }

  // ── Handing over without the review ─────────────────────────────────────
  // The biometric scopes skip the review by default: hand over the moment the
  // ring has closed, WITHOUT waiting for the upload (see liveness_handover).
  // The upload reports to the provider and the submitted screen waits on it,
  // so the person sees one loading screen rather than one per step. A
  // restored selfie (media id, no local bytes) is ready at once; an upload
  // that already failed keeps the review, whose Try Again is the recovery.
  bool _handedOver = false;

  /// The review is shown when the workflow asks for it, and also when the
  /// selfie kept measures soft (the run's chosen frame, or a photo still soft
  /// after its automatic retakes): its notice and its Retake are then the way
  /// out (liveness/sharpest_still.dart).
  bool get _selfieReviewShown =>
      ref.read(verificationConfigProvider).showsSelfieReviewOption || _softSelfie || _selfieCheckAdvice != null;

  /// The selfie kept measures soft.
  bool _softSelfie = false;

  /// Takes [burst] photos through [grab] and answers with the sharpest, taking
  /// them again by itself, at most [retakes] times, while even that one is
  /// soft. Null only when no photo could be taken at all.
  Future<Uint8List?> _sharpestStill(
    Future<Uint8List?> Function() grab, {
    int burst = kStillBurst,
    int retakes = kSoftRetakes,
  }) async {
    final notifier = ref.read(livenessNotifierProvider.notifier);
    ScoredStill? best;
    for (var attempt = 0; attempt <= retakes; attempt++) {
      if (attempt > 0) {
        notifier.askToHoldForRetake();
        await _awaitStraightFace();
        if (!mounted) return null;
      }
      final scoring = <Future<ScoredStill>>[];
      for (var shot = 0; shot < burst; shot++) {
        if (shot > 0) await Future<void>.delayed(kStillBurstGap);
        final bytes = await grab();
        if (!mounted) return null;
        if (bytes == null) continue;
        // Measured off the UI thread while the next photo is taken.
        scoring.add(compute(measureSelfieSharpnessBytes, bytes)
            .then((score) => ScoredStill(bytes, score))
            .catchError((Object _) => ScoredStill(bytes, null)));
      }
      final shots = await Future.wait(scoring);
      if (!mounted) return null;
      best = sharpestOf([if (best != null) best, ...shots]);
      if (best == null) return null;
      if (!best.soft) {
        _softSelfie = false;
        return best.bytes;
      }
    }
    _softSelfie = true;
    return best?.bytes;
  }

  /// Advance exactly once, on the first build on which the selfie is ready.
  Widget _handOver() {
    _wantsHandingOver = true;
    if (!_handedOver) {
      _handedOver = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(kYCNotifierProvider.notifier).nextStep();
        _leftStep = true;
      });
    }
    return const LivenessHandover();
  }

  /// The flow has moved on from this step once. Coming back to it shows the
  /// "already taken" screen, never a second hand-over and never the camera.
  bool _leftStep = false;

  /// The step as it reads once its selfie is taken and the person returns:
  /// the photo, a line saying it is done, and Continue. No retake, so the
  /// check runs once per session.
  Widget _alreadyTaken(VerificationState kyc) {
    final done = _SelfieReviewView(
      immersive: kyc.selfieImage != null,
      done: true,
      selfieBase64: kyc.selfieImage,
      scene: kyc.selfieScene,
      onRetake: () {},
      onContinue: _onSelfieAccepted,
      isUploading: _isUploadingSelfie,
      uploadError: _selfieUploadError,
      retryInfo: _selfieRetryInfo,
      onDismissError: () => setState(() => _selfieUploadError = null),
    );
    return kyc.selfieImage != null ? _fullScreen(done) : done;
  }

  /// Continue button. The upload was kicked off eagerly when the selfie was
  /// shown, so usually the selfie mediaId is already set and we advance
  /// instantly. If the eager upload failed (button reads "Try Again"), retry
  /// it first, then advance only once the selfie mediaId is present.
  Future<void> _onSelfieAccepted() async {
    final notifier = ref.read(kYCNotifierProvider.notifier);

    if (ref.read(kYCNotifierProvider).mediaIds.selfie == null) {
      await _uploadSelfieAndVideo();
      if (!mounted) return;
      if (ref.read(kYCNotifierProvider).mediaIds.selfie == null) return;
    }

    notifier.nextStep();
  }

  /// A failed check counts against the workflow's `maxLivenessAttempts`
  /// (config/liveness_attempts.dart). Reported once, in the background: Try
  /// Again never waits on it. The answer adds the attempts-left line to the
  /// panel; a decline ends the flow on the declined screen.
  Future<void> _reportFailedCheck() async {
    final config = ref.read(verificationConfigProvider);
    if (config.maxLivenessAttempts == null) return;
    final report = ++_failureReports;
    // No setState: the phase change that called this rebuilds the screen.
    _attemptsLeft = null;
    final notifier = ref.read(kYCNotifierProvider.notifier);
    final flow = ref.read(kYCNotifierProvider);
    final country = effectiveCountry(config, flow);
    final line = await reportFailedLivenessCheck(
      maxAttempts: config.maxLivenessAttempts,
      report: () => notifier.api.reportLivenessFailed(
        sessionId: flow.sessionId,
        country: country.isEmpty ? null : country,
      ),
      onDeclined: (e) {
        // A closed flow's notifier refuses writes: nobody is left to tell.
        try {
          notifier.endOnSessionRefusal(e);
        } catch (_) {}
      },
      t: ref.read(verificationTextProvider),
    );
    if (!mounted || report != _failureReports) return;
    setState(() => _attemptsLeft = line);
  }

  void _retryLiveness() {
    _noteRetakeForCheck();
    // Without this, the central copy set at completion would immediately
    // re-open the review the retake is trying to leave.
    ref.read(kYCNotifierProvider.notifier).clearSelfie();
    _dropDepthFrame();
    setState(() {
      _softSelfie = false;
      _selfieExtrasPending = false;
      _selfieExtrasRun++;
      _capturingHandled = false;
      _completionHandled = false;
      _processing = false;
      _isDim = false;
      _livenessVideoPath = null;
      _recordingFailure = null;
      _pendingRecordingStop = null;
    });
    _brightnessSampler.reset();
    _colourWatch.reset();
    _speaker.stop(); // the retry says its first line again
    ref.read(livenessNotifierProvider.notifier).reset();

    // Android native recorder: restart its recording for a fresh gesture clip.
    final nativeRecorder = _nativeRecorder;
    if (_useNativeRecorder && nativeRecorder != null) {
      nativeRecorder.startRecording(audio: _recordAudio);
      return;
    }

    // The depth frame closed the camera: open it again, as a return from
    // the background does (the camera waits for the depth frame to finish).
    if (_cameraReleasedForDepth) {
      _cameraReleasedForDepth = false;
      _init();
      return;
    }

    final cameraNotifier = ref.read(cameraNotifierProvider.notifier);
    final ctrl = cameraNotifier.controller;
    if (ctrl != null) {
      // Restart the gesture feed (records during gestures on iOS) so a retry
      // produces a fresh gesture video too.
      _startGestureFeed();
    }
  }

  /// Reports a denied camera permission to onError exactly once (deferred so it
  /// runs after the current build).
  void _reportCameraPermissionDenied(String? message) {
    if (_cameraPermissionReported) return;
    _cameraPermissionReported = true;
    final error = VerificationError(
      code: 'camera_permission_denied',
      message: message ??
          'Camera access is required for the liveness check. Please allow camera access and try again.',
    );
    WidgetsBinding.instance
        .addPostFrameCallback((_) => widget.onError?.call(error));
  }

  /// Tells the flow whether the step is lit (bright screen). After the
  /// frame: a provider may not change while this screen is building.
  /// Tells the header the hand-over's loading screen is up (or gone), after the
  /// frame, as a provider may not change while the tree is being built.
  void _publishHandingOver(bool on) {
    if (_publishedHandingOver == on) return;
    _publishedHandingOver = on;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _publishedHandingOver != on) return;
      _handingOverCtrl?.state = on;
    });
  }

  void _publishCameraOn(bool on) {
    if (_publishedCameraOn == on) return;
    _publishedCameraOn = on;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _publishedCameraOn != on) return;
      _cameraOnCtrl?.state = on;
    });
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  /// Whether this build ends on the live camera, which takes the whole screen.
  bool _wantsImmersive = false;

  /// Whether this build ends on the hand-over's loading screen, whose header
  /// is empty as the submitted step's is.
  bool _wantsHandingOver = false;

  /// How long the frame is held after the photo before the review takes
  /// over: the close of the ring, and full screen the shutter and the tick
  /// that follow it. The tick shows with reduced motion too (it fades in), so
  /// the hold does not shorten for it (2026-12-02).
  int _closeHoldMs() => _wantsImmersive ? kLivenessScanHoldMs : 600;

  /// Marks this build as one that takes the whole screen, and returns
  /// [screen] once the shell has handed it over. For the frame or two before
  /// that, this still sits in the sheet's scroll view, where a full-screen
  /// layout has no height to fill; nothing is drawn then, rather than the
  /// sheet's old circle flashing up first.
  Widget _fullScreen(Widget screen) {
    _wantsImmersive = true;
    final handedOver =
        ref.watch(kYCNotifierProvider.select((s) => s.immersiveCapture));
    return handedOver ? screen : const SizedBox(height: 320);
  }

  FaceWindow? _reportedWindow;

  /// The box the full-screen camera is drawn in, as its own layout measured
  /// it. The window is worked out from this box, so the face is judged
  /// against it too; the screen's size is only the answer until the first
  /// layout has run.
  Size? _frameSize;

  void _onFrameSize(Size size) {
    if (size == _frameSize) return;
    _frameSize = size;
    if (!mounted) return;
    _syncFaceWindow(
      context,
      ref.read(cameraNotifierProvider.notifier).controller,
    );
  }

  /// The room has read as dark since the camera opened. Latched: more of the
  /// screen is then given to the light background, which brightens the face,
  /// and a tint that followed the reading would drop again and flicker.
  bool _litForDimRoom = false;

  /// Tells the state machine how much of the camera frame the full-screen
  /// window shows, so it judges the face against the window. Null in the
  /// sheet, where the circle shows the whole frame.
  void _syncFaceWindow(BuildContext context, CameraController? controller) {
    FaceWindow? window;
    if (_wantsImmersive) {
      double? aspect;
      if (_nativeTextureId != null && _nativePreviewW > 0 && _nativePreviewH > 0) {
        aspect = math.min(_nativePreviewW, _nativePreviewH) /
            math.max(_nativePreviewW, _nativePreviewH);
      } else {
        final preview = controller?.value.previewSize;
        // Reported sideways: the longer edge is the upright height.
        if (preview != null && preview.longestSide > 0) {
          aspect = preview.shortestSide / preview.longestSide;
        }
      }
      if (aspect != null) {
        final screen = _frameSize ?? MediaQuery.sizeOf(context);
        window = faceWindowFor(
          screen: screen,
          window: livenessCutout(screen),
          frameAspect: aspect,
          drop: livenessWindowDrop(
            screen,
            livenessCutout(screen),
            MediaQueryData.fromView(View.of(context)).viewPadding.top,
          ),
          // Drawn magnified behind the window (liveness_cutout.dart).
          magnify: kLivenessPreviewMagnify,
        );
      }
    }
    if (window == _reportedWindow) return;
    _reportedWindow = window;
    ref.read(livenessNotifierProvider.notifier).setFaceWindow(window);
  }

  /// Tells the shell whether the full-screen camera is on. Deferred to after
  /// the frame (it is decided during build) and compared against the SHELL's
  /// value, never a local copy: see DocumentCaptureScreen._syncImmersive.
  void _syncImmersive(bool wanted) {
    if (ref.read(kYCNotifierProvider).immersiveCapture == wanted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(kYCNotifierProvider.notifier).setImmersiveCapture(wanted);
    });
  }

  @override
  Widget build(BuildContext context) {
    _wantsImmersive = false;
    _wantsHandingOver = false;
    final content = _content(context);
    _syncImmersive(_wantsImmersive);
    _publishHandingOver(_wantsHandingOver);
    _syncFaceWindow(
      context,
      ref.read(cameraNotifierProvider.notifier).controller,
    );
    return content;
  }

  Widget _content(BuildContext context) {
    final livenessState = ref.watch(livenessNotifierProvider);
    final cameraState = ref.watch(cameraNotifierProvider);
    final controller =
        ref.read(cameraNotifierProvider.notifier).controller;
    final verificationSelfie = ref.watch(kYCNotifierProvider);
    _lit = livenessStepLit(
      alreadyLit: _lit,
      cameraRunning: livenessCameraRunning(
        started: _cameraStarted,
        pastPrimers: _ready && !_showPrimer,
        faceModelReady: _faceModel.state.value == ModelReadyState.ready,
        permissionDenied: _permissionDenied || cameraState.isPermissionDenied,
        selfieTaken: livenessState.phase == LivenessPhase.complete ||
            verificationSelfie.selfieImage != null ||
            verificationSelfie.mediaIds.selfie != null,
      ),
    );
    _publishCameraOn(_lit);

    // "Leave verification?": the voice stops while it is up, and Keep going
    // says the step's line again (a restarted challenge keeps its line, so no
    // change of it would).
    ref.listen<bool>(leaveQuestionOpenProvider, (_, open) {
      if (open) {
        unawaited(_speaker.stop());
        return;
      }
      final line = ref.read(livenessNotifierProvider).instruction;
      if (line.isNotEmpty) {
        _speaker.speak(presenceInstruction(line, context.verificationText));
      }
    });

    ref.listen<LivenessState>(livenessNotifierProvider, (prev, next) {
      final phaseChanged    = prev?.phase != next.phase;
      _phase = next.phase;

      // Each line waits for the one before to finish (liveness_speaker.dart).
      // Nothing is said while "Leave verification?" is up.
      final t = context.verificationText;
      if (!_pausedForQuestion) {
        for (final phrase in spokenPrompts(prev, next, (raw) => presenceInstruction(raw, t))) {
          _speaker.speak(phrase);
        }
      }

      if (phaseChanged) {
        // A tap in the hand for each step that lands, and a firmer one for
        // the photo: the screen is being looked at, not read.
        if (next.phase == LivenessPhase.challengePassed) {
          HapticFeedback.lightImpact();
        } else if (next.phase == LivenessPhase.complete) {
          HapticFeedback.mediumImpact();
        }
        if (next.phase == LivenessPhase.capturing) {
          _handleCapture();
        } else if (next.phase == LivenessPhase.complete &&
            next.selfieBase64 != null) {
          _handleComplete(next.selfieBase64!);
        } else if (next.phase == LivenessPhase.failed) {
          _reportFailedCheck();
        }
      }
    });

    // ── Review (selfie already exists) ────────────────────────────────────
    // A selfie captured on an earlier visit — or a restored session where only
    // the uploaded mediaId survived — means there is nothing to capture: open
    // on review (no primers, no camera), exactly as the document steps reopen
    // on theirs. The ACTIVE flow's own review (phase == complete) renders via
    // _ActiveView below with its live upload wiring.
    final verificationForReview = ref.watch(kYCNotifierProvider);
    if ((verificationForReview.selfieImage != null || verificationForReview.mediaIds.selfie != null) &&
        livenessState.phase != LivenessPhase.complete) {
      // Review off: the person came back to a finished step (or resumed a
      // session past it). It says so; it does not run again.
      if (!_selfieReviewShown && _selfieUploadError == null) {
        return _alreadyTaken(verificationForReview);
      }
      // With a photo to show, the review keeps the whole screen.
      final review = _SelfieReviewView(
        immersive: verificationForReview.selfieImage != null,
        selfieBase64: verificationForReview.selfieImage,
        scene: verificationForReview.selfieScene,
        onRetake: () {
          _noteRetakeForCheck();
          ref.read(kYCNotifierProvider.notifier).clearSelfie();
          // Fall back into the normal start chain (ready primer onwards).
          setState(() {});
        },
        onContinue: _onSelfieAccepted,
        checkAdvice: _selfieCheckAdvice,
        checking: _selfieCheckPending,
        isUploading: _isUploadingSelfie,
        uploadError: _selfieUploadError,
        retryInfo: _selfieRetryInfo,
        onDismissError: () => setState(() => _selfieUploadError = null),
      );
      return verificationForReview.selfieImage != null ? _fullScreen(review) : review;
    }

    // "Here's what happens next" — shown before the permission primer, so the
    // selfie camera never opens unannounced.
    if (!_ready) {
      return ReadyPrimer(
        // Passive Liveness asks for a hold, not prompts, and says so.
        content: readyLivenessFor(
          ref.read(verificationConfigProvider).livenessMode,
          gestureSet: ref.read(verificationConfigProvider).livenessGestureSet,
        ),
        onReady: () {
          setState(() => _ready = true);
          _maybePrime(); // now decide: OS prompt, or straight to the camera
        },
      );
    }

    // The face model, checked after the ready screen (which is about what the
    // step will ask) and before the camera (which is useless without it).
    final faceModel = _faceModel.state.value;
    if (faceModel == ModelReadyState.unavailable) {
      return _LoadingView(
        title: context.verificationText('presence.faceModel.unavailableTitle'),
        error: context.verificationText('presence.faceModel.unavailableDescription'),
      );
    }
    if (faceModel == ModelReadyState.preparing) {
      return _fullScreen(const _ImmersiveLoading());
    }

    // Camera-access primer — shown before the OS prompt (camera not yet started).
    if (_showPrimer) {
      return CameraPermissionPrimingView(
        message: context.verificationText('primer.camera.body'),
        onGrant: () {
          setState(() => _showPrimer = false);
          _init();
        },
      );
    }

    // Camera permission denied — show a dedicated screen + report onError once.
    // `_permissionDenied` covers the Android native-recorder path (no
    // cameraNotifier); `cameraState.isPermissionDenied` covers the iOS/Flutter-
    // camera path where the controller surfaces the denial.
    if (_permissionDenied || cameraState.isPermissionDenied) {
      _reportCameraPermissionDenied(cameraState.error);
      return CameraPermissionView(
        message: cameraState.errorIn(context.verificationText) ??
            context.verificationText('presence.permissionDenied.bodyDevice'),
        onOpenSettings: openDeviceAppSettings,
        // iOS: changing the permission can only happen in Settings (which
        // relaunches the app), so an in-place "Try Again" can't succeed — omit it.
        onRetry: Platform.isIOS
            ? null
            : () {
                _cameraPermissionReported = false;
                _init();
              },
      );
    }

    if (livenessState.phase == LivenessPhase.loading) {
      // A camera that failed to start has something to say, and says it in
      // the sheet. One that is only starting already has the screen.
      if (cameraState.error != null) {
        return _LoadingView(
            error: cameraState.errorIn(context.verificationText));
      }
      return _fullScreen(const _ImmersiveLoading());
    }

    // The ACTIVE flow's own review, once the close has been SEEN: with the
    // review hidden, this is the hand-over frame instead.
    if (livenessState.phase == LivenessPhase.complete &&
        livenessState.selfieBase64 != null &&
        _reviewReady &&
        !_selfieReviewShown &&
        _selfieUploadError == null) {
      if (_leftStep && verificationForReview.currentStep == VerificationStep.liveness) {
        return _alreadyTaken(verificationForReview);
      }
      // A fresh selfie hands over once the check has answered: one it cannot
      // read keeps the review instead (_selfieReviewShown). While it is asked,
      // the step says so, as the document step does while its photo is checked
      // (document_handover.dart), never the camera's "getting ready" loader.
      final selfieChecking = _selfieCheckPending || (_isUploadingSelfie && _selfieCheck == null);
      // A pass keeps "Checking your selfie" up with its tick for the hold
      // (config/check_passed_hold.dart), and only then hands over.
      if (!selfieChecking && !_selfiePassed.over) {
        _selfiePassed.start(() {
          if (mounted) setState(() {});
        });
      }
      if (selfieChecking || !_selfiePassed.over) {
        // The camera is done, so there is no face left to light: the flow goes
        // back to its own theme, header and footer included, and a dark flow
        // stays dark (user, 2026-12-02). A retake lights it again.
        _lit = livenessStepLit(alreadyLit: _lit, cameraRunning: false, cameraDone: true);
        _publishCameraOn(_lit);
        _wantsHandingOver = true;
        // In the flow's own theme, as the review is.
        return LivenessOwnTheme.wrap(
          context,
          (context) => ColoredBox(
            color: context.myazaColors.background,
            child: SelfieChecking(retryInfo: _selfieRetryInfo, passed: _selfiePassed.passed),
          ),
        );
      }
      return _handOver();
    }

    // The camera is live from here to the shutter, so it has the whole screen,
    // and the review that follows keeps it.
    return _fullScreen(_ActiveView(
      immersive: true,
      narratedGesture: narratedGestureFor(
        livenessState,
        enabled: ref.read(verificationConfigProvider).livenessGestureGuide,
      ),
      respondedAt: () => ref.read(livenessNotifierProvider.notifier).respondedAt,
      ring: _ringShown,
      ringColor: _ringColor,
      reviewReady: _reviewReady,
      previewKey: _previewKey,
      livenessState: livenessState,
      controller: controller,
      nativeTextureId: _nativeTextureId,
      nativePreviewW: _nativePreviewW,
      nativePreviewH: _nativePreviewH,
      isDim: _isDim,
      isBright: _isBright,
      onFrameSize: _onFrameSize,
      litForDimRoom: _litForDimRoom,
      onRetry: livenessState.isFailed ? _retryLiveness : null,
      attemptsLeft: livenessState.isFailed ? _attemptsLeft : null,
      onSelfieAccepted: _onSelfieAccepted,
      onRetakeSelfie: _retryLiveness,
      selfieCheckAdvice: _selfieCheckAdvice,
      selfieChecking: _selfieCheckPending,
      isUploadingSelfie: _isUploadingSelfie,
      selfieUploadError: _selfieUploadError,
      selfieRetryInfo: _selfieRetryInfo,
      onDismissUploadError: () => setState(() => _selfieUploadError = null),
    ));
  }
}

// ─── Loading view ─────────────────────────────────────────────────────────────
//
// Shows the same circle footprint as the camera circle so the layout
// doesn't shift when the camera becomes ready.

class _LoadingView extends StatelessWidget {
  final String? error;

  /// Heading above [error]. The camera is the usual reason; the face model
  /// is the other.
  final String? title;

  /// Null: the camera's own heading, "Camera unavailable".
  const _LoadingView({this.error, this.title});

  @override
  Widget build(BuildContext context) {
    // Window-derived so the circle fits a short phone.
    final circleSize = livenessLayout(MediaQuery.sizeOf(context)).circle;
    final colors = context.myazaColors;
    final text   = context.myazaText;

    if (error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const UiIcon(UiIcons.videoOff,
                size: 48, color: UiColors.error),
            const SizedBox(height: UiSpacing.md),
            Text(title ?? context.verificationText('presence.camera.unavailableTitle'),
                style: text.heading3, textAlign: TextAlign.center),
            const SizedBox(height: UiSpacing.sm),
            Text(error!, style: text.bodyMedium, textAlign: TextAlign.center),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.verificationText('presence.camera.settingUp'),
          style: text.heading3.copyWith(color: colors.textSecondary),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: UiSpacing.lg),

        Center(
          child: Container(
            width: circleSize,
            height: circleSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.primary50,
              border: Border.all(color: colors.gray300, width: 2),
            ),
            child: Center(
              child: _PulseLoader(color: colors.primary),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Pulse loader ─────────────────────────────────────────────────────────────
//
// Pulsing ring + tinted spinner badge — mirrors the submitting screen's loader
// (submitted_screen.dart). Used by the "Setting up" view and the in-frame selfie
// upload overlay.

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

// ─── Active view ──────────────────────────────────────────────────────────────
//
// Handles all phases except loading: positioning, challenge, passed,
// capturing, complete (selfie review), and failed.

class _ActiveView extends StatelessWidget {
  final GlobalKey previewKey;
  final LivenessState livenessState;
  final CameraController? controller;

  /// Android native CameraX preview texture id (null on iOS / Flutter-camera path).
  final int? nativeTextureId;
  final int nativePreviewW;
  final int nativePreviewH;
  final bool isDim;
  final bool isBright;
  final VoidCallback? onRetry;

  /// The failed check's "1 attempt left." line, when the workflow limits
  /// attempts and the server said how many are left.
  final String? attemptsLeft;
  final VoidCallback onSelfieAccepted;
  final VoidCallback onRetakeSelfie;

  /// What the selfie check asks for (null: nothing), and whether it is still answering.
  final SelfieRetakeAdvice? selfieCheckAdvice;
  final bool selfieChecking;
  final bool isUploadingSelfie;
  final String? selfieUploadError;
  final ({int attempt, int total})? selfieRetryInfo;
  final VoidCallback onDismissUploadError;

  /// The whole-test progress ring and its colour, owned by the screen's ticker
  /// and handed down to the camera circle's painter.
  final ValueListenable<double> ring;
  final ValueListenable<Color> ringColor;

  /// `complete` arrives with the selfie in the SAME state write, so switching
  /// to the review on it would unmount the camera circle on the very frame the
  /// ring reaches the end — the close and the shutter would never be seen. The
  /// screen flips this once the closing beat has played.
  final bool reviewReady;

  /// The gesture the narrator acts out in the window, or null for none
  /// ([narratedGestureFor]).
  final NarratorGesture? narratedGesture;

  /// When the person last did anything with their face: the narrator comes
  /// back only once they have gone quiet.
  final int Function() respondedAt;

  /// The camera has the whole screen: feed edge to edge, blurred everywhere
  /// but a circle for the face (liveness_immersive.dart).
  final bool immersive;

  /// Full screen: the box the camera is drawn in, so the face is judged
  /// against the window that is actually on screen.
  final ValueChanged<Size>? onFrameSize;

  /// Full screen: the room has been dark, so more of the display is given
  /// back to the light background to light the face.
  final bool litForDimRoom;

  const _ActiveView({
    this.narratedGesture,
    required this.respondedAt,
    this.immersive = false,
    this.onFrameSize,
    this.litForDimRoom = false,
    required this.ring,
    required this.ringColor,
    required this.previewKey,
    required this.livenessState,
    required this.controller,
    required this.nativeTextureId,
    required this.nativePreviewW,
    required this.nativePreviewH,
    required this.isDim,
    required this.isBright,
    required this.onSelfieAccepted,
    required this.onRetakeSelfie,
    this.selfieCheckAdvice,
    this.selfieChecking = false,
    required this.isUploadingSelfie,
    required this.selfieUploadError,
    required this.selfieRetryInfo,
    required this.onDismissUploadError,
    this.onRetry,
    this.attemptsLeft,
    this.reviewReady = false,
  });

  @override
  Widget build(BuildContext context) {
    final phase = livenessState.phase;
    final isFailed = phase == LivenessPhase.failed;

    // ── Selfie review ─────────────────────────────────────────────────────────
    if (phase == LivenessPhase.complete &&
        livenessState.selfieBase64 != null &&
        reviewReady) {
      return _SelfieReviewView(
        immersive: immersive,
        selfieBase64: livenessState.selfieBase64!,
        scene: livenessState.selfieScene,
        onRetake: onRetakeSelfie,
        onContinue: onSelfieAccepted,
        checkAdvice: selfieCheckAdvice,
        checking: selfieChecking,
        isUploading: isUploadingSelfie,
        uploadError: selfieUploadError,
        retryInfo: selfieRetryInfo,
        onDismissError: onDismissUploadError,
      );
    }

    final hasWarning = livenessState.wrongGesture ||
        livenessState.positionGuidance != null ||
        livenessState.multipleFaces ||
        livenessState.lightingGuidance != null ||
        livenessState.noColour;

    Widget instructionWith({Widget? leading}) => _InstructionBanner(
      overCamera: immersive,
      leading: leading,
      phase: phase,
      instruction:
          presenceInstruction(livenessState.instruction, context.verificationText),
      faceDetected: livenessState.faceDetected,
      positionGuidance: livenessState.positionGuidance,
      wrongGesture: livenessState.wrongGesture,
      multipleFaces: livenessState.multipleFaces,
      lightingGuidance: livenessState.lightingGuidance,
      noColour: livenessState.noColour,
    );
    final instruction = instructionWith();

    Widget circle({Size? frame, bool cutout = false}) => _CameraCircle(
          key: previewKey,
          controller: controller,
          nativeTextureId: nativeTextureId,
          nativePreviewW: nativePreviewW,
          nativePreviewH: nativePreviewH,
          phase: phase,
          faceDetected: livenessState.faceDetected,
          flashReadyProgress: livenessState.flashReadyProgress,
          ring: ring,
          ringColor: ringColor,
          hasWarning: hasWarning,
          frame: frame,
          cutout: cutout,
          segments: livenessState.totalCount + 2,
          narratedGesture: isFailed ? null : narratedGesture,
          respondedAt: respondedAt,
          showNarratorAgain: livenessState.wrongWayCount,
          sides: sidesFor(livenessState),
        );

    // Everything under the camera: where the test has got to, then either the
    // gesture being asked for or, once time is up, the way to try again.
    final below = <Widget>[
      if (!immersive && livenessState.totalCount > 0)
        _StepIndicators(
          completedCount: livenessState.completedCount,
          totalCount: livenessState.totalCount,
          phase: phase,
        ),
      if (isFailed) ...[
        SizedBox(height: immersive ? 0 : UiSpacing.md),
        Text(
          context.verificationText('presence.failed.timeoutRetry'),
          style: context.myazaText.bodyMedium.copyWith(
            color: UiColors.error,
            fontWeight: FontWeight.w500,
          ),
          textAlign: TextAlign.center,
        ),
        if (attemptsLeft != null) ...[
          const SizedBox(height: UiSpacing.sm),
          LivenessAttemptsLeft(text: attemptsLeft!),
        ],
        const SizedBox(height: UiSpacing.lg),
        UiButton(label: context.verificationText('presence.tryAgainButton'), onPressed: onRetry),
      ],
    ];

    if (immersive) {
      // A gesture is asked for in words, ABOVE the window, and (unless the
      // workflow turns it off) a face icon pops up in the window, acts it out
      // once and goes (liveness_gesture_narrator.dart). The front camera is at
      // the top of the phone: eyes that go up to read stay near the lens,
      // while eyes that drop to the bottom of the screen tip the head down,
      // which is the wrong pose for the photo and for a nod being judged.
      // Where the test has got to, in words, where the sheet has its dots.
      final total = livenessState.totalCount;
      final showsCount = !isFailed &&
          total > 1 &&
          (phase == LivenessPhase.challenge ||
              phase == LivenessPhase.challengePassed);
      final step = math.min(
        livenessState.completedCount +
            (phase == LivenessPhase.challenge ? 1 : 0),
        total,
      );
      // The line about the connection stays until the photo is taken. Gone
      // as soon as a gesture was asked for, it was on screen for about a
      // second and a half: too short to be read at all.
      // Not on a failed check either: the reason and Try Again have the bottom.
      final beforeCapture = phase != LivenessPhase.complete &&
          phase != LivenessPhase.failed;
      return LivenessBlurBudget(
        // Only while the camera is simply live: the photo stalls the screen.
        judging: phase == LivenessPhase.positioning ||
            phase == LivenessPhase.challenge ||
            phase == LivenessPhase.challengePassed,
        child: LivenessImmersiveFrame(
          onSize: onFrameSize,
          dimRoom: litForDimRoom,
          preview: _LivePreview(
            controller: controller,
            nativeTextureId: nativeTextureId,
            nativePreviewW: nativePreviewW,
            nativePreviewH: nativePreviewH,
          ),
          cutout: (window) => circle(frame: window, cutout: true),
          above: (room) {
            if (isFailed) return const SizedBox.shrink();
            // The long lighting note is wide, so it only shows when it fits
            // under the back and close buttons with the instruction.
            final lighting = isDim || isBright;
            final showsLighting = room >= kLivenessRoomForLightingNote;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showsLighting) ...[
                  _LightingWarningBanner(isDim: isDim, isBright: isBright),
                  if (lighting) const SizedBox(height: UiSpacing.sm),
                ],
                instructionWith(),
              ],
            );
          },
          // A failed check rests its panel on the bottom edge at its full
          // height. Squeezed into the strip under the window it was cut off
          // on a short phone; the window has nothing left to show, so the
          // panel may cover its lower edge.
          footer: isFailed
              // Its own surface: red text straight on the camera was lost.
              ? LivenessFrostedPanel(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: below,
                  ),
                )
              : LivenessReassurance(visible: beforeCapture),
          below: !isFailed && showsCount
              ? LivenessStepCount(
                  step: step,
                  total: total,
                  // The four-sided line shows the progress: the count is for
                  // screen readers only.
                  screenReaderOnly: livenessState.directions.isNotEmpty,
                )
              : const SizedBox.shrink(),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Instruction (hidden when failed — error text replaces it) ─────────
        if (!isFailed) ...[
          instruction,
          const SizedBox(height: UiSpacing.sm),
          // ── Lighting warning (too dark / too bright; non-blocking amber) ────
          _LightingWarningBanner(isDim: isDim, isBright: isBright),
          SizedBox(
            height: (isDim || isBright) ? UiSpacing.sm : UiSpacing.md,
          ),
        ] else
          const SizedBox(height: UiSpacing.sm),
        Center(child: circle()),
        const SizedBox(height: UiSpacing.lg),
        ...below,
      ],
    );
  }
}

/// The live camera, cover-fit to whatever box it is given: the whole screen
/// for the full-screen camera. The same two sources the circle draws.
class _LivePreview extends StatelessWidget {
  const _LivePreview({
    required this.controller,
    required this.nativeTextureId,
    required this.nativePreviewW,
    required this.nativePreviewH,
  });

  final CameraController? controller;
  final int? nativeTextureId;
  final int nativePreviewW;
  final int nativePreviewH;

  @override
  Widget build(BuildContext context) {
    final textureId = nativeTextureId;
    if (textureId != null && textureId >= 0) {
      return _magnified(NativeCameraPreview(
        textureId: textureId,
        bufferWidth: nativePreviewW,
        bufferHeight: nativePreviewH,
      ));
    }
    final camera = controller;
    if (camera != null && camera.value.isInitialized) {
      return _magnified(_CameraPreviewFill(controller: camera));
    }
    return ColoredBox(color: context.myazaColors.background);
  }

  /// Drawn larger than the screen about its centre (liveness_cutout.dart
  /// kLivenessPreviewMagnify), so a face at a distance the front camera
  /// focuses at fills the window. Both previews are Flutter textures, so a
  /// scale draws them the same on every platform; the clip keeps the overflow
  /// off the rest of the screen.
  static Widget _magnified(Widget preview) => ClipRect(
        child: Transform.scale(scale: kLivenessPreviewMagnify, child: preview),
      );
}

// ─── Selfie review view ───────────────────────────────────────────────────────
//
// Shows the captured selfie in a circle so the user can retake or continue.

// The finished liveness step, when the person comes back to it, reads
// `presence.review.doneTitle` and `presence.review.doneDescription`: the same
// wording as the web and React Native SDKs.

class _SelfieReviewView extends StatelessWidget {
  /// Null on a restored session: the mediaId survived, the preview did not.
  final String? selfieBase64;
  final VoidCallback onRetake;
  final VoidCallback onContinue;

  /// What the selfie check asks for (null: nothing). Retake then leads, and
  /// Continue is held back where the check does not allow it.
  final SelfieRetakeAdvice? checkAdvice;

  /// The selfie check is still answering: Continue waits for it.
  final bool checking;
  final bool isUploading;
  final String? uploadError;
  final ({int attempt, int total})? retryInfo;
  final VoidCallback onDismissError;

  /// The review keeps the whole screen, like the camera it follows: the photo
  /// fills the display, blurred everywhere but the same window.
  final bool immersive;

  /// A selfie taken on an earlier visit to this step: shown as finished, with
  /// Continue and no Retake.
  final bool done;

  /// The camera frame the selfie was cut from. Full screen, the review shows
  /// it as the camera did, the face in the window (ReviewScene). Null shows
  /// the selfie itself.
  final SelfieScene? scene;

  const _SelfieReviewView({
    this.immersive = false,
    this.done = false,
    this.scene,
    required this.selfieBase64,
    required this.onRetake,
    required this.onContinue,
    this.checkAdvice,
    this.checking = false,
    required this.isUploading,
    required this.uploadError,
    required this.retryInfo,
    required this.onDismissError,
  });

  @override
  Widget build(BuildContext context) {
    // Window-derived so the circle fits a short phone.
    final circleSize = livenessLayout(MediaQuery.sizeOf(context)).circle;
    final imageBytes = selfieBase64 != null ? base64Decode(selfieBase64!) : null;

    final retrying = retryInfo != null && isUploading
        ? Text(
            context.verificationText('presence.review.retrying',
                vars: {'attempt': retryInfo!.attempt, 'total': retryInfo!.total}),
            style: context.myazaText.bodySmall.copyWith(
              color: const Color(0xFF92400E), // amber-800
            ),
            textAlign: TextAlign.center,
          )
        : null;

    final failed = uploadError != null
        ? UiAlert(
            variant: UiAlertVariant.error,
            title: context.verificationText('presence.upload.failedTitle'),
            message: uploadError!,
            onDismiss: onDismissError,
          )
            .animate()
            .fadeIn(duration: 250.ms)
            .slideY(begin: -0.2, end: 0, duration: 250.ms)
        : null;

    final advice = done ? null : checkAdvice;
    // Continue waits for the check, and stays back when it asks for a retake that cannot be skipped.
    final continueHeld = uploadError == null && (checking || (advice != null && !advice.canContinue));
    final retakeButton = advice != null
        ? UiButton(
            label: context.verificationText('presence.check.retake'),
            onPressed: isUploading ? null : onRetake,
            leadingIcon: const UiIcon(UiIcons.rotateCcw),
          )
        : UiButton.outline(
            label: context.verificationText('common.retake'),
            onPressed: isUploading ? null : onRetake,
            leadingIcon: const UiIcon(UiIcons.rotateCcw),
          );
    final continueLabel = uploadError != null
        ? context.verificationText('presence.tryAgainButton')
        : advice != null
            ? context.verificationText('common.continueAnyway')
            : context.verificationText('common.continue');
    // No icon on Continue, as React Native (LivenessReview.tsx): only a retry carries one.
    final continueIcon = uploadError != null ? const UiIcon(UiIcons.rotateCcw) : null;
    final continuePressed = isUploading || continueHeld ? null : onContinue;
    final actions = Row(
      children: [
        if (!done) ...[
          Expanded(child: retakeButton),
          const SizedBox(width: UiSpacing.md),
        ],
        Expanded(
          child: advice != null
              ? UiButton.outline(label: continueLabel, onPressed: continuePressed, leadingIcon: continueIcon)
              : UiButton(label: continueLabel, onPressed: continuePressed, leadingIcon: continueIcon),
        ),
      ],
    );
    // The selfie check's request, or its progress, in place of the soft-photo notice.
    // As React Native's review (LivenessReview.tsx, user review 2026-12-08):
    // one plain line with the alert mark, no boxed alert and no title, since
    // the button under it already says "Take it again".
    final Widget photoNote = advice != null
        ? Padding(
            padding: const EdgeInsets.only(bottom: UiSpacing.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UiIcon(UiIcons.circleAlert, size: 16, color: context.myazaColors.textDark),
                const SizedBox(width: UiSpacing.sm),
                Expanded(
                  child: Text(
                    selfieProblemMessage(advice.problem, t: context.verificationText),
                    style: context.myazaText.bodySmall.copyWith(color: context.myazaColors.textDark),
                  ),
                ),
              ],
            ),
          )
        : checking
            ? Text(
                context.verificationText('presence.check.checking'),
                textAlign: TextAlign.center,
                style: context.myazaText.bodySmall.copyWith(color: context.myazaColors.textSecondary),
              )
            : SelfieSoftNotice(selfieBase64: selfieBase64);

    // Full screen: the photo where the camera was, in the same window, so the
    // review is the camera held still rather than a different screen. A
    // restored session has no photo to show and keeps the sheet.
    if (immersive && imageBytes != null) {
      // In the flow's own theme: the step is still lit, the review need not be.
      return LivenessOwnTheme.wrap(context, (context) {
      final colors = context.myazaColors;
      return LivenessImmersiveFrame(
        // No mirror: the JPEG is already selfie-mirrored (see below). One
        // picture, the window a cutout onto it: the frame the selfie was cut
        // from, else the selfie itself with its face on the window's centre.
        preview: scene != null
            ? ReviewScene(scene: scene!)
            : ReviewStill(jpeg: imageBytes),
        cutout: (window) => _ReviewWindow(size: window, busy: isUploading),
        above: (_) => Center(
          child: LivenessFrostedPill(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const UiIcon(UiIcons.circleCheck,
                    size: 18, color: UiColors.success),
                const SizedBox(width: 8),
                Text(
                  isUploading
                      ? context.verificationText('presence.review.saving')
                      : done
                          ? context.verificationText('presence.review.doneTitle')
                          : context.verificationText('presence.review.captured'),
                  // White on the document camera's dark glass (2026-12-02).
                  style: context.myazaText.label.copyWith(
                    color: ImmersiveGlass.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        below: const SizedBox.shrink(),
        // The line about the photo sits IN the footer's panel, over the
        // buttons, not in the space under the window. That space is whatever
        // the window leaves, and on a shorter phone it was less than the line
        // needs: the note was cut off above the buttons.
        footer: LivenessFrostedPanel(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (failed != null) ...[
                failed,
                const SizedBox(height: UiSpacing.sm),
              ] else if (retrying != null) ...[
                retrying,
                const SizedBox(height: UiSpacing.sm),
              ] else if (done) ...[
                Text(
                  context.verificationText('presence.review.doneDescription'),
                  textAlign: TextAlign.center,
                  style: context.myazaText.bodySmall
                      .copyWith(color: colors.textDark),
                ),
                const SizedBox(height: UiSpacing.sm),
              ] else
                photoNote,
              actions,
            ],
          ),
        ),
        footerReserve: 92,
      );
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── The selfie, passport-shaped as it is cut (with in-frame uploading
        // overlay): 3:4, head and shoulders (liveness/selfie_pick.dart).
        Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: circleSize * kSelfieReviewWidthShare,
            height: circleSize * kSelfieReviewWidthShare / kSelfieAspect,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(UiRadius.md),
              border: Border.all(color: context.myazaColors.primary200, width: 3),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(UiRadius.md - 3),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // No mirror Transform: the selfie JPEG is already baked
                  // selfie-mirrored (iOS via processSelfieFrame(mirror:true),
                  // Android via the native still's postScale flip) — and that's
                  // exactly the bytes we upload, so display them as-is to match.
                  if (imageBytes != null)
                    Image.memory(imageBytes, fit: BoxFit.cover)
                  else
                    // Restored session: the bytes are gone by design (only the
                    // mediaId travels) — a completed state, not a broken image.
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(UiSpacing.lg),
                        child: Text(
                          context.verificationText('presence.review.doneTitle'),
                          textAlign: TextAlign.center,
                          // The SDK's own tokens, not the ambient Material
                          // theme: Material's bodySmall is a dark grey meant
                          // for light backgrounds, so on this near-black
                          // circle the line was effectively invisible.
                          style: context.myazaText.bodySmall.copyWith(
                            color: context.myazaColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  // Uploading loader rendered INSIDE the selfie preview frame
                  // (replaces the old standalone "Uploading…" pill). Mirrors the
                  // submitting screen's pulse-ring + spinner loader.
                  if (isUploading)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                      ),
                      child: Center(
                        child: _PulseLoader(color: context.myazaColors.primary),
                      ),
                    ).animate().fadeIn(duration: 200.ms),
                ],
              ),
            ),
          ),
        )
            .animate()
            .scale(
              begin: const Offset(0.85, 0.85),
              end: const Offset(1.0, 1.0),
              duration: 400.ms,
              curve: Curves.easeOutBack,
            )
            .fadeIn(duration: 300.ms),

        if (retrying != null) ...[
          const SizedBox(height: UiSpacing.md),
          retrying,
        ],

        // Out of focus? Said here, where a retake costs two seconds. A notice,
        // never a gate: Continue is unaffected (utils/selfie_sharpness.dart).
        if (done) ...[
          const SizedBox(height: UiSpacing.md),
          Text(
            context.verificationText(imageBytes != null
                ? 'presence.review.doneLabel'
                : 'presence.review.doneDescription'),
            textAlign: TextAlign.center,
            style: context.myazaText.bodySmall.copyWith(
              color: context.myazaColors.textSecondary,
            ),
          ),
        ] else
          photoNote,

        if (failed != null) ...[
          const SizedBox(height: UiSpacing.lg),
          failed,
        ],

        const SizedBox(height: UiSpacing.xl),

        // ── Retake / Continue ─────────────────────────────────────────────────
        actions,
      ],
    );
  }
}

/// The camera getting ready, full screen: the window where the face will be,
/// with a spinner in it, so the step opens on the screen it is going to use.
class _ImmersiveLoading extends StatelessWidget {
  const _ImmersiveLoading();

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    return LivenessImmersiveFrame(
      preview: ColoredBox(color: colors.background),
      cutout: (window) => SizedBox(
        width: window.width + 6,
        height: window.height + 6,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.backgroundSecondary,
            borderRadius: BorderRadius.circular((window.width + 6) / 2),
            border: Border.all(color: colors.primary200, width: 3),
          ),
          child: Center(child: _PulseLoader(color: colors.primary)),
        ),
      ),
      above: (_) => Center(
        child: LivenessFrostedPill(
          child: Text(
            context.verificationText('presence.camera.gettingReady'),
            // White on the document camera's dark glass (2026-12-02).
            style: context.myazaText.label.copyWith(
              color: ImmersiveGlass.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      below: const SizedBox.shrink(),
      footer: const LivenessReassurance(),
    );
  }
}

/// The review's window: the camera's own frame, closed and green, with the
/// saving spinner inside it while the photo uploads.
class _ReviewWindow extends StatelessWidget {
  const _ReviewWindow({required this.size, required this.busy});

  final Size size;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final ends = BorderRadius.circular((size.width + 6) / 2);
    return SizedBox(
      width: size.width + 6,
      height: size.height + 6,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const IgnorePointer(
            child: CustomPaint(
              painter: LivenessWindowGlow(color: UiColors.success),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: ends,
              border: Border.all(color: UiColors.success, width: 3),
            ),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(size.width / 2),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(size.width / 2),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                      ),
                    ),
                    if (busy)
                      ColoredBox(
                        color: Colors.black.withValues(alpha: 0.45),
                        child: Center(
                          child: _PulseLoader(
                              color: context.myazaColors.primary),
                        ),
                      ).animate().fadeIn(duration: 200.ms),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Instruction banner ───────────────────────────────────────────────────────

class _InstructionBanner extends StatelessWidget {
  final LivenessPhase phase;
  final String instruction;
  final bool faceDetected;

  /// 'too_far', 'too_close', or null. When set, overrides [instruction].
  final String? positionGuidance;

  /// True when the user is performing a different gesture than requested.
  final bool wrongGesture;

  /// True when more than one face is in frame (paused).
  final bool multipleFaces;

  /// 'dark', 'bright', or null — poor-lighting guidance.
  final String? lightingGuidance;

  /// The camera shows no colour (liveness/camera_colour.dart).
  final bool noColour;

  /// Over the camera: the instruction is the text colour itself, at every
  /// phase. The gold a gesture wears in the sheet does not read on the pill.
  final bool overCamera;

  /// Over the camera on a short phone: the gesture's picture, drawn inside
  /// the pill because there is no room for it above.
  final Widget? leading;

  const _InstructionBanner({
    this.overCamera = false,
    this.leading,
    required this.phase,
    required this.instruction,
    required this.faceDetected,
    this.positionGuidance,
    this.wrongGesture = false,
    this.multipleFaces = false,
    this.lightingGuidance,
    this.noColour = false,
  });

  @override
  Widget build(BuildContext context) {
    final showNoFace = !faceDetected &&
        phase != LivenessPhase.loading &&
        phase != LivenessPhase.complete &&
        phase != LivenessPhase.failed;

    final hasPositionWarning = positionGuidance != null && faceDetected;
    final isChallenge        = phase == LivenessPhase.challenge;
    final isChallengePassed  = phase == LivenessPhase.challengePassed;
    final isComplete = phase == LivenessPhase.complete;
    final hasWrongGesture    = wrongGesture && isChallenge && faceDetected;

    final colors = context.myazaColors;
    final text   = context.myazaText;

    // Priority: no colour > no-face > multiple faces > lighting > position >
    // wrong > passed. No colour first: an infrared camera still finds the
    // face, and "no face" would hide why nothing starts.
    final String displayText;
    final Color  textColor;

    if (noColour) {
      displayText = presenceInstruction(kNoColourLine, context.verificationText);
      textColor   = UiColors.error;
    } else if (showNoFace) {
      displayText = context.verificationText('presence.camera.noFace');
      textColor   = UiColors.error;
    } else if (multipleFaces) {
      displayText = presenceInstruction(
          LivenessNotifier.multipleFacesGuidance, context.verificationText);
      textColor   = UiColors.error;
    } else if (lightingGuidance != null) {
      displayText = presenceInstruction(
          lightingGuidanceText(lightingGuidance!), context.verificationText);
      textColor = UiColors.error;
    } else if (hasPositionWarning) {
      displayText = presenceInstruction(
          positionGuidanceText(positionGuidance!), context.verificationText);
      textColor = UiColors.error;
    } else if (hasWrongGesture) {
      displayText = context.verificationText('presence.challenge.wrongGesture');
      textColor   = UiColors.error;
    } else if (isChallengePassed || isComplete) {
      // Green on completion too: the ring, the border and the shutter all land
      // there, and the text must not stay a colour that says "still going".
      displayText = instruction;
      textColor   = UiColors.success;
    } else if (isChallenge) {
      displayText = instruction;
      textColor   = overCamera ? colors.textDark : UiColors.secondary;
    } else {
      displayText = instruction;
      textColor   = colors.textDark;
    }

    // Over the camera the words sit on a pill, and with nothing to say there
    // is no pill: an empty one sat above the window after the photo.
    if (overCamera) {
      if (displayText.trim().isEmpty) return const SizedBox.shrink();
      return LivenessInstructionPill(
        text: displayText,
        tone: textColor == UiColors.error
            ? LivenessInstructionTone.warning
            : (isChallengePassed || isComplete)
                ? LivenessInstructionTone.done
                : LivenessInstructionTone.prompt,
        leading: leading,
      );
    }

    return Column(
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.25),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: Text(
            displayText,
            key: ValueKey(displayText),
            style: text.heading3.copyWith(color: textColor),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

// ─── Camera circle ────────────────────────────────────────────────────────────

class _CameraCircle extends StatelessWidget {
  final CameraController? controller;

  /// Android native CameraX preview texture id (null on the Flutter-camera path).
  final int? nativeTextureId;
  final int nativePreviewW;
  final int nativePreviewH;
  final LivenessPhase phase;
  final bool faceDetected;

  /// Wrong gesture or wrong distance — turns the ring red (mirrors the web SDK).
  final bool hasWarning;

  /// Flash-only pre-flash dwell, 0..1. Feeds the progress ring's positioning
  /// and capture segments (see liveness/capture_ring.dart).
  final double flashReadyProgress;

  /// The whole-test progress ring, 0..1, and its colour. Listenables, so the
  /// painter repaints itself each frame without rebuilding this widget.
  final ValueListenable<double> ring;
  final ValueListenable<Color> ringColor;

  /// Width and height, when the caller has decided them (the full-screen
  /// cutout, a tall shape with fully rounded ends). Null keeps the sheet's
  /// own circle.
  final Size? frame;

  /// The camera is drawn BEHIND this, full screen: the circle is then a clear
  /// window onto it and draws only its border, ring, guide and marks.
  final bool cutout;

  /// How many equal parts the test has (positioning, each step, the photo).
  /// Full screen, the frame's line is split into that many, so it also says
  /// what the row of dots says in the sheet.
  final int segments;

  /// The gesture the narrator acts out inside the window, or null for none.
  final NarratorGesture? narratedGesture;

  /// When the person last did anything with their face (the narrator's cue to
  /// come back). Unused without a narrated gesture.
  final int Function()? respondedAt;

  /// Changes when the narrator should act the gesture out again now.
  final int showNarratorAgain;

  /// Head directions, full screen: the line round the window is four sides
  /// ([LivenessSideLine]). Null for any other test.
  final LivenessSides? sides;

  const _CameraCircle({
    super.key,
    this.frame,
    this.narratedGesture,
    this.respondedAt,
    this.showNarratorAgain = 0,
    this.sides,
    this.cutout = false,
    this.segments = 1,
    required this.controller,
    required this.phase,
    required this.faceDetected,
    this.flashReadyProgress = 0,
    this.nativeTextureId,
    this.nativePreviewW = 0,
    this.nativePreviewH = 0,
    this.hasWarning = false,
    required this.ring,
    required this.ringColor,
  });

  bool get _showOval =>
      phase == LivenessPhase.positioning ||
      phase == LivenessPhase.challenge ||
      phase == LivenessPhase.challengePassed;

  Color _borderColor(UiColorScheme colors) {
    if (!faceDetected &&
        phase != LivenessPhase.loading &&
        phase != LivenessPhase.complete &&
        phase != LivenessPhase.failed) {
      return UiColors.error;
    }
    // Red ring for a wrong gesture / wrong distance during an active challenge.
    if (hasWarning &&
        (phase == LivenessPhase.challenge ||
            phase == LivenessPhase.positioning)) {
      return UiColors.error;
    }
    // The ring is on the frame from positioning to the shutter, so for that
    // whole stretch the border is its TRACK. Phase colour stays on the
    // instruction text and the passed flash; a warning still turns the track
    // red under the arc (above).
    return switch (phase) {
      LivenessPhase.loading => colors.gray300,
      LivenessPhase.failed  => UiColors.error,
      _                     => colors.primary200,
    };
  }

  /// Full screen: something is in the way, or the check failed, so the
  /// line's bed turns red under it. No face is not a warning here: the line
  /// breathes instead while the camera looks (the React Native SDK's).
  bool get _cutoutWarning =>
      phase != LivenessPhase.loading &&
      (hasWarning || phase == LivenessPhase.failed);

  /// Full screen, the line's bed is white, as the document camera's lines and
  /// the four-sided line's waiting sides (2026-12-02); red on a warning, and
  /// fainter while the camera loads.
  Color _cutoutTrack() => _cutoutWarning
      ? UiColors.error
      : phase == LivenessPhase.loading
          ? const Color.fromRGBO(255, 255, 255, 0.2)
          : const Color.fromRGBO(255, 255, 255, 0.35);

  @override
  Widget build(BuildContext context) {
    // Window-derived so the circle fits a short phone.
    final circleSize =
        frame?.width ?? livenessLayout(MediaQuery.sizeOf(context)).circle;
    // A circle in the sheet; taller than it is wide when full screen. Either
    // way the ends are half the width round, so one radius describes both.
    final frameHeight = frame?.height ?? circleSize;
    final ends = BorderRadius.circular((circleSize + 6) / 2);
    final colors      = context.myazaColors;
    final borderColor = _borderColor(colors);
    final hasNative   = nativeTextureId != null && nativeTextureId! >= 0;
    final isReady     = hasNative ||
        (controller != null && controller!.value.isInitialized);

    // Two layers: the container CLIPS the preview to a circle behind its
    // border; the ring is painted over that border, outside the clip, so the
    // arc and the border are the same line.
    final sideLine = cutout ? sides : null;
    final lineWarning = cutout && _cutoutWarning;
    return SizedBox(
      width: circleSize + 6,
      height: frameHeight + 6,
      child: Stack(
        fit: StackFit.expand,
        // Full screen, the line runs outside the window (kRingOutset).
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
            width: circleSize + 6,
            height: frameHeight + 6,
            decoration: BoxDecoration(
              borderRadius: ends,
              // Full screen, the painter draws the line (in segments) and the
              // glow sits outside the window: a box shadow would fall inside
              // it too and dim the face.
              border: Border.all(
                color: cutout ? Colors.transparent : borderColor,
                width: 3,
              ),
              boxShadow: cutout
                  ? null
                  : [
                      BoxShadow(
                        color: borderColor.withValues(alpha: 0.25),
                        blurRadius: 12,
                        spreadRadius: 2,
                      ),
                    ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(circleSize / 2),
              child: SizedBox(
                width: circleSize,
                height: frameHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Full screen the window is a hole in the tint with no
                    // hairline inside it and no glow round it (web and React
                    // Native have neither; user 2026-11-18, "remove it"). It
                    // carries the Toden mark, as glass the face is seen
                    // through (user, 2026-12-02).
                    if (cutout)
                      const LivenessWindowMark()
                    else if (hasNative)
                      NativeCameraPreview(
                        textureId: nativeTextureId!,
                        bufferWidth: nativePreviewW,
                        bufferHeight: nativePreviewH,
                      )
                    else if (isReady)
                      _CameraPreviewFill(controller: controller!)
                    else
                      _CameraPlaceholder(phase: phase),

                    // Full screen: the face icon that acts out the gesture,
                    // centred in the window and clipped by it.
                    if (cutout && respondedAt != null)
                      Center(
                        child: GestureNarrator(
                          gesture: narratedGesture,
                          respondedAt: respondedAt!,
                          windowWidth: circleSize,
                          showAgain: showNarratorAgain,
                        ),
                      ),

                    // Dashed oval face guide
                    if (isReady && _showOval && !cutout)
                      CustomPaint(
                        painter: _DashedOvalPainter(
                          color: faceDetected
                              ? UiColors.success
                              : colors.gray300,
                        ),
                      ),


                    // A step landed, a head direction included: the same tick
                    // a document side shows (captured_tick.dart; 2026-12-02).
                    // It pops in, or fades in for less motion, where the old
                    // badge snapped. The side turning green is not enough by
                    // itself to say "done".
                    if (phase == LivenessPhase.challengePassed)
                      CapturedTick(
                        visible: true,
                        borderRadius: BorderRadius.circular(circleSize / 2),
                      ),

                    // The shutter: a white flash as the still is taken. It used
                    // to sit on `capturing` reading "Got it!", announcing a photo
                    // not yet taken and leaving the real wait looking finished.
                    if (phase == LivenessPhase.complete)
                      ColoredBox(
                        color: Colors.white.withValues(alpha: 0.85),
                      ).animate().fadeOut(duration: 600.ms, curve: Curves.easeOut),

                    // Then the tick a document side shows (user, 2026-12-02):
                    // the selfie is taken, and said so. It replaced a pass of
                    // light down the window, which looked as if the phone
                    // were examining the picture.
                    if (phase == LivenessPhase.complete)
                      CapturedTick(
                        visible: true,
                        announcement: 'Selfie taken'.shownWith(context.verificationText),
                        borderRadius: BorderRadius.circular(circleSize / 2),
                      ),
                  ],
                ),
              ),
            ),
          ),
          // Head directions: one part of the line per side, not drawn while
          // the camera loads or on a failure (the web SDK's SideRing).
          // While the face is still being found the line breathes, as the
          // document camera's corners do while it looks (2026-12-02): a
          // still, dark picture still reads as a camera that is looking.
          LivenessLineBreath(
            searching: cutout &&
                phase == LivenessPhase.positioning &&
                !faceDetected,
            warning: lineWarning,
            child: sideLine != null
                ? (phase != LivenessPhase.loading && phase != LivenessPhase.failed
                    ? LivenessSideLine(
                        asked: sideLine.asked,
                        done: sideLine.done,
                        run: sideLine.run,
                        // A warning turns the waiting sides red.
                        warning: lineWarning ? UiColors.error : null,
                        green: UiColors.success,
                      )
                    : const SizedBox.shrink())
                // Only the painter repaints as the ring moves.
                : IgnorePointer(
                    child: CustomPaint(
                      painter: LivenessWindowLinePainter(
                        ring,
                        ringColor,
                        // Full screen, the line is green from its first pixel,
                        // and the painter draws its own track under it,
                        // outside the window.
                        fixed: cutout ? UiColors.success : null,
                        track: cutout ? _cutoutTrack() : null,
                        segments: cutout ? segments : 1,
                        outside: cutout,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Cover-fit camera preview inside the circle.
class _CameraPreviewFill extends StatelessWidget {
  final CameraController controller;

  const _CameraPreviewFill({required this.controller});

  @override
  Widget build(BuildContext context) {
    final previewSize = controller.value.previewSize;
    if (previewSize == null) {
      return Container(color: context.myazaColors.primary50);
    }

    // previewSize is in landscape (width > height on portrait devices).
    // Swap to get correct portrait display dimensions.
    final double w = previewSize.height;
    final double h = previewSize.width;

    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: w,
        height: h,
        child: CameraPreview(controller),
      ),
    );
  }
}

class _CameraPlaceholder extends StatelessWidget {
  final LivenessPhase phase;

  const _CameraPlaceholder({required this.phase});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text   = context.myazaText;
    return Container(
      color: colors.primary50,
      child: Center(
        child: phase == LivenessPhase.complete
            ? const UiIcon(UiIcons.circleCheck,
                    size: 56, color: UiColors.success)
                .animate()
                .scale(
                  begin: const Offset(0.3, 0.3),
                  end: const Offset(1, 1),
                  duration: 400.ms,
                  curve: Curves.elasticOut,
                )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  UiSpinner(
                    color: colors.primary,
                    strokeWidth: 2.5,
                  ),
                  const SizedBox(height: UiSpacing.sm),
                  Text(
                    context.verificationText('presence.camera.loading'),
                    style: text.bodySmall.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// ─── Flash overlay ────────────────────────────────────────────────────────────

/// Paints the fullscreen flash colour with a circular hole at [hole] (the real
/// preview's screen rect), so the live preview shows straight through — fixed in
/// place, never a second preview that pops in at a different spot and shakes.
///
/// The hole is a small fraction of the screen, so it barely dents the emitted
/// light; and because that region looks identical in the neutral and lit frames
/// it cancels in the reflection measurement rather than skewing it.
class _FlashHolePainter extends CustomPainter {
  final Color color;
  final Rect? hole;

  const _FlashHolePainter({required this.color, required this.hole});

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final h = hole;
    if (h == null) {
      canvas.drawRect(bounds, Paint()..color = color);
      return;
    }
    // saveLayer + BlendMode.clear cuts a real transparent hole so whatever is
    // BELOW the overlay (the live preview) is revealed, not just painted over.
    canvas.saveLayer(bounds, Paint());
    canvas.drawRect(bounds, Paint()..color = color);
    // Round ends half the width: a circle for the sheet's preview, the tall
    // frame for the full-screen one.
    canvas.drawRRect(
      RRect.fromRectAndRadius(h, Radius.circular(h.shortestSide / 2)),
      Paint()..blendMode = BlendMode.clear,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FlashHolePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.hole != hole;
}

// ─── Dashed oval face guide ───────────────────────────────────────────────────

class _DashedOvalPainter extends CustomPainter {
  final Color color;

  const _DashedOvalPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    // Oval inset 15 % horizontally and 8 % vertically to frame the face
    final rect = Rect.fromLTWH(
      size.width * 0.15,
      size.height * 0.08,
      size.width * 0.70,
      size.height * 0.84,
    );

    final path = Path()..addOval(rect);
    _drawDashed(canvas, path, paint);
  }

  void _drawDashed(Canvas canvas, Path path, Paint paint) {
    const double dashLen = 8.0;
    const double gapLen = 6.0;

    for (final metric in path.computeMetrics()) {
      double dist = 0;
      bool draw = true;
      while (dist < metric.length) {
        final len = draw ? dashLen : gapLen;
        if (draw) {
          canvas.drawPath(
            metric.extractPath(dist, math.min(dist + len, metric.length)),
            paint,
          );
        }
        dist += len;
        draw = !draw;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedOvalPainter oldDelegate) =>
      oldDelegate.color != color;
}

// ─── Step indicators ──────────────────────────────────────────────────────────
//
// Numbered circles connected by a line — matches the web SDK design.
// Completed = green circle with checkmark
// Active    = primary-outlined circle with number
// Pending   = primary50 filled circle with gray number

class _StepIndicators extends StatelessWidget {
  final int completedCount;
  final int totalCount;
  final LivenessPhase phase;

  const _StepIndicators({
    required this.completedCount,
    required this.totalCount,
    required this.phase,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < totalCount; i++) ...[
          if (i > 0)
            _StepConnector(filled: i <= completedCount),
          _StepDot(
            number: i + 1,
            isCompleted: i < completedCount,
            isActive: i == completedCount &&
                (phase == LivenessPhase.challenge ||
                    phase == LivenessPhase.positioning),
          ),
        ],
      ],
    );
  }
}

class _StepConnector extends StatelessWidget {
  final bool filled;

  const _StepConnector({required this.filled});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: filled ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeInOut,
      builder: (context, animatedFill, _) {
        return Stack(
          children: [
            Container(width: 32, height: 2, color: colors.gray300),
            ClipRect(
              child: SizedBox(
                width: 32 * animatedFill,
                height: 2,
                child: OverflowBox(
                  alignment: AlignmentDirectional.centerStart,
                  maxWidth: 32,
                  child: Container(
                    width: 32,
                    height: 2,
                    color: UiColors.success,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StepDot extends StatelessWidget {
  final int number;
  final bool isCompleted;
  final bool isActive;

  const _StepDot({
    required this.number,
    required this.isCompleted,
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text   = context.myazaText;
    Color bg;
    Color border;
    Widget child;

    if (isCompleted) {
      bg = UiColors.success;
      border = UiColors.success;
      child = const UiIcon(UiIcons.check, size: 14, color: Colors.white);
    } else if (isActive) {
      bg = Colors.transparent;
      border = UiColors.success;
      child = Text(
        '$number',
        style: text.bodySmall.copyWith(
          color: UiColors.success,
          fontWeight: FontWeight.w700,
        ),
      );
    } else {
      bg = colors.primary50;
      border = colors.primary200;
      child = Text(
        '$number',
        style: text.bodySmall.copyWith(
          color: colors.textSecondary,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bg,
        border: Border.all(color: border, width: 1.5),
      ),
      child: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          transitionBuilder: (child, animation) => ScaleTransition(
            scale: CurvedAnimation(parent: animation, curve: Curves.easeOut),
            child: FadeTransition(opacity: animation, child: child),
          ),
          child: KeyedSubtree(
            key: ValueKey(isCompleted ? 'done' : isActive ? 'active' : 'pending'),
            child: child,
          ),
        ),
      ),
    );
  }
}

// ─── Lighting warning banner ─────────────────────────────────────────────────
//
// Shown when the brightness sampler detects poor light (too dark OR too bright)
// for 2 consecutive readings (~1.6 s). Non-blocking informational banner; the
// state machine separately gates challenge start while lighting is poor. Matches
// the web SDK's amber alert style.

class _LightingWarningBanner extends StatelessWidget {
  final bool isDim;
  final bool isBright;

  const _LightingWarningBanner({required this.isDim, required this.isBright});

  @override
  Widget build(BuildContext context) {
    final show = isDim || isBright;
    final message = context.verificationText(
        isBright ? 'presence.lighting.brightNotice' : 'presence.lighting.darkNotice');

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SizeTransition(sizeFactor: animation, child: child),
      ),
      child: show
          ? Container(
              key: ValueKey(isBright ? 'bright' : 'dim'),
              padding: const EdgeInsets.symmetric(
                horizontal: UiSpacing.md,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),   // amber-50
                borderRadius: BorderRadius.circular(UiRadius.sm),
                border: Border.all(color: const Color(0xFFFDE68A)), // amber-200
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const UiIcon(
                    UiIcons.lightbulb,
                    size: 16,
                    color: Color(0xFF92400E), // amber-800
                  ),
                  const SizedBox(width: UiSpacing.sm),
                  Expanded(
                    child: Text(
                      message,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF92400E),
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : const SizedBox.shrink(key: ValueKey('ok')),
    );
  }
}

// ─── Brightness sampler ───────────────────────────────────────────────────────
//
// Mirrors useLightLevel.ts from the web SDK:
//   - Samples luminance every 800 ms (after a 1.5 s warmup)
//   - Requires 2 consecutive dark readings before flagging as dim
//   - Uses ITU-R BT.601 luminance: 0.299·R + 0.587·G + 0.114·B
//   - Threshold: mean luminance < 62 (out of 255)
//
// On Android the camera delivers NV21 frames — the Y (luminance) plane is
// sampled directly. On iOS frames are BGRA8888 — RGB → luma conversion used.

enum _LightLevel { ok, dark, bright }

class _BrightnessSampler {
  static const double dimThreshold    = 62.0;  // 0–255 — below = too dark
  static const double brightThreshold = 200.0; // 0–255 — above = overexposed
  static const int    sampleInterval  = 800;   // ms
  static const int    warmupMs        = 1500;  // ms before first sample
  static const int    confirmCount    = 2;     // consecutive readings needed

  int? _startMs;
  int? _lastSampleMs;
  // Signed streak: negative = consecutive dark readings, positive = bright.
  int  _streak = 0;

  void reset() {
    _startMs       = null;
    _lastSampleMs  = null;
    _streak        = 0;
  }

  /// Classifies the lighting as ok / dark / bright if it is time to sample, or
  /// null if the warmup / throttle interval has not elapsed. Requires
  /// [confirmCount] consecutive out-of-range readings before flagging, so a
  /// single bad frame (e.g. a hand briefly over the lens) is ignored.
  _LightLevel? sample(CameraImage image) {
    if (!_shouldSampleNow()) return null;
    final luma = Platform.isAndroid ? _sampleNv21(image) : _sampleBgra(image);
    return _classify(luma);
  }

  /// Native (Android) path: classify from a mean luma (0–255) already computed
  /// natively, since the raw camera frame isn't available in Dart there.
  _LightLevel? sampleLuma(double luma) {
    if (!_shouldSampleNow()) return null;
    return _classify(luma);
  }

  bool _shouldSampleNow() {
    final now = DateTime.now().millisecondsSinceEpoch;
    _startMs ??= now;
    if (now - _startMs! < warmupMs) return false;
    if (_lastSampleMs != null && now - _lastSampleMs! < sampleInterval) {
      return false;
    }
    _lastSampleMs = now;
    return true;
  }

  _LightLevel _classify(double luma) {
    if (luma < dimThreshold) {
      _streak = _streak <= 0 ? _streak - 1 : -1;
    } else if (luma > brightThreshold) {
      _streak = _streak >= 0 ? _streak + 1 : 1;
    } else {
      _streak = 0;
    }

    if (_streak <= -confirmCount) return _LightLevel.dark;
    if (_streak >= confirmCount) return _LightLevel.bright;
    return _LightLevel.ok;
  }

  // ── Platform-specific luminance extraction ─────────────────────────────────

  /// NV21: the first plane is the Y (luma) channel, one byte per pixel.
  double _sampleNv21(CameraImage image) {
    try {
      final plane  = image.planes[0];
      final bytes  = plane.bytes;
      final stride = plane.bytesPerRow;
      final w = image.width;
      final h = image.height;

      // Sample a 16×12 grid from the central 50 % of the frame.
      final x0 = w ~/ 4;  final x1 = w * 3 ~/ 4;
      final y0 = h ~/ 4;  final y1 = h * 3 ~/ 4;
      final sx = ((x1 - x0) ~/ 16).clamp(1, 999);
      final sy = ((y1 - y0) ~/ 12).clamp(1, 999);

      double total = 0; int count = 0;
      for (int y = y0; y < y1; y += sy) {
        final row = y * stride;
        for (int x = x0; x < x1; x += sx) {
          if (row + x < bytes.length) {
            total += bytes[row + x] & 0xFF;
            count++;
          }
        }
      }
      return count > 0 ? total / count : dimThreshold + 1;
    } catch (_) {
      return dimThreshold + 1;
    }
  }

  /// BGRA8888: interleaved B, G, R, A — 4 bytes per pixel.
  double _sampleBgra(CameraImage image) {
    try {
      final plane      = image.planes[0];
      final bytes      = plane.bytes;
      final bpr        = plane.bytesPerRow;
      final bpp        = (bpr ~/ image.width).clamp(1, 8);
      final w = image.width;
      final h = image.height;

      final x0 = w ~/ 4;  final x1 = w * 3 ~/ 4;
      final y0 = h ~/ 4;  final y1 = h * 3 ~/ 4;
      final sx = ((x1 - x0) ~/ 16).clamp(1, 999);
      final sy = ((y1 - y0) ~/ 12).clamp(1, 999);

      double total = 0; int count = 0;
      for (int y = y0; y < y1; y += sy) {
        final row = y * bpr;
        for (int x = x0; x < x1; x += sx) {
          final p = row + x * bpp;
          if (p + 2 < bytes.length) {
            final b = bytes[p]     & 0xFF;
            final g = bytes[p + 1] & 0xFF;
            final r = bytes[p + 2] & 0xFF;
            total += 0.299 * r + 0.587 * g + 0.114 * b;
            count++;
          }
        }
      }
      return count > 0 ? total / count : dimThreshold + 1;
    } catch (_) {
      return dimThreshold + 1;
    }
  }
}

// ─── The four sides, for head directions ──────────────────────────────────────

/// The side of the window each head direction lights: the person's own left
/// and right, which on the mirrored picture are the screen's.
const Map<LivenessChallenge, WindowSide> kSideOf = {
  LivenessChallenge.turnLeft: WindowSide.left,
  LivenessChallenge.turnRight: WindowSide.right,
  LivenessChallenge.lookUp: WindowSide.top,
  LivenessChallenge.lookDown: WindowSide.bottom,
};

/// What the four-sided line shows.
class LivenessSides {
  const LivenessSides({required this.asked, required this.done, required this.run});

  final WindowSide? asked;
  final List<WindowSide> done;
  final List<WindowSide> run;
}

/// The four-sided line for a run of head directions, or null for any other
/// test. The side asked for lights while a direction is being asked, and not
/// while the person is asked to move back into place; the directions passed
/// (they pass in order) are green.
LivenessSides? sidesFor(LivenessState state) {
  final run = state.directions;
  if (run.isEmpty) return null;
  final outOfPlace = state.positionGuidance != null ||
      state.multipleFaces ||
      state.lightingGuidance != null ||
      state.noColour;
  final asked = state.phase == LivenessPhase.challenge && !outOfPlace
      ? kSideOf[state.activeChallenge]
      : null;
  final passed = math.min(state.completedCount, run.length);
  return LivenessSides(
    asked: asked,
    done: [for (final d in run.take(passed)) kSideOf[d]!],
    run: [for (final d in run) kSideOf[d]!],
  );
}
