import 'dart:async';
import 'dart:io' show Directory, File, Platform;
import 'dart:typed_data' show Uint8List;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback, SystemUiOverlayStyle;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart' show getTemporaryDirectory;

import '../services/file_metadata/file_metadata.dart' show originalFileMetadata, rememberFileMetadata;
import '../config/camera_choice.dart'
    show cameraOptions, cameraWireName, chosenCameraName, rememberCamera;
import '../config/capture_cameras.dart' show CameraRole, noteCameraOpened;
import '../config/capture_config.dart';
import '../config/immersive_layout.dart';
import '../config/photo_mode.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../providers/camera_provider.dart';
import '../services/native_document_camera.dart';
import '../utils/permissions.dart';
import '../widgets/camera_permission_priming_view.dart';
import '../widgets/camera_permission_view.dart';
import '../widgets/camera_chooser.dart' show CameraChoice;
import '../widgets/flow_close.dart';
import '../widgets/immersive_controls.dart';
import '../widgets/photo_viewfinder.dart';
import '../widgets/ui_button.dart';
import '../widgets/ui_spinner.dart';

// ─── "Take a photo" inside the SDK ───────────────────────────────────────────
//
// The full-screen document camera's look, minus the scanning (config/
// photo_mode.dart). Used where the flow wants a plain photo (a supporting
// document, a business document, a proof of address, the entrance) and used
// to hand over to the system camera through image_picker.
//
// A full-screen route of its own, as the cropper is: the step under it keeps
// its state, and the camera has every pixel. The caller gets the still back the
// moment it exists, to show at once, and re-encodes it as image_picker's
// `imageQuality: 90` did (PhotoCameraResult.prepare) behind that preview, so
// its existing size check and upload run unchanged. The press itself is
// answered in the same frame (config/photo_mode.dart PhotoShotState).
//
// Back closes only the camera and returns to the step. The X closes the whole
// flow through the flow's own close (widgets/flow_close.dart), and is hidden
// when the flow cannot be closed.
//
// The camera is the scan's: on Android the SDK's own CameraX camera, started
// with its frame analysis off (photoCameraSourceFor), whose preview is upright
// on every phone; the Flutter camera plugin on iOS, and on Android only if the
// native camera cannot start. On the plugin it opens the camera picked from
// "Select camera" this session, and offers the same list, captioned in the
// bottom row (config/camera_choice.dart), as the document camera does.
//
// Mirrors the React Native SDK's components/PhotoCamera.tsx.

/// How the camera was left.
enum PhotoCameraExit {
  /// A photo was taken: [PhotoCameraResult.photo] holds it.
  photo,

  /// The person chose Upload: the caller opens its own picker.
  upload,

  /// Back, or the flow was closed. Nothing to do.
  cancelled,
}

/// The outcome of [openPhotoCamera].
///
/// A photo comes back the moment the camera has written it ([still]), so the
/// caller can show it straight away; the re-encode the upload wants
/// ([prepare]) runs behind that preview, never between the shutter and it.
class PhotoCameraResult {
  final PhotoCameraExit exit;

  /// The still as the camera wrote it, when [exit] is
  /// [PhotoCameraExit.photo]: for the preview at once (Image.file turns it
  /// upright from its EXIF). Upload [prepare]'s photo, not this.
  final XFile? still;

  const PhotoCameraResult._(this.exit, [this.still]);

  static const cancelled = PhotoCameraResult._(PhotoCameraExit.cancelled);
  static const upload = PhotoCameraResult._(PhotoCameraExit.upload);
  factory PhotoCameraResult.taken(XFile still) =>
      PhotoCameraResult._(PhotoCameraExit.photo, still);

  static final _prepared = Expando<Future<XFile>>('photo');

  /// The photo the callers upload: [still] as a JPEG at quality 90, upright
  /// ([photoAsJpeg90]). Made once, however often it is asked for.
  Future<XFile> prepare() => _prepared[this] ??= photoAsJpeg90(still!);
}

/// What the camera's route pops with. Null is Back (the button or the system
/// gesture): the camera closes and nothing else happens.
sealed class PhotoCameraPop {
  const PhotoCameraPop();
}

class PhotoCameraClosed extends PhotoCameraPop {
  const PhotoCameraClosed();
}

class PhotoCameraUpload extends PhotoCameraPop {
  const PhotoCameraUpload();
}

class PhotoCameraTaken extends PhotoCameraPop {
  final XFile shot;
  const PhotoCameraTaken(this.shot);
}

/// Opens the in-SDK camera over the flow and waits for it.
///
/// [allowUpload] false hides Upload (a document the workflow wants
/// photographed). The X is drawn only when the flow can be closed; tapping it
/// asks "Leave verification?" over the camera where the flow says so, then
/// closes the camera, then the flow, through the same handler as the header's.
Future<PhotoCameraResult> openPhotoCamera(
  BuildContext context, {
  required String title,
  String? instruction,
  double? guideAspect,
  bool allowUpload = true,
}) async {
  final flowClose = FlowClose.of(context);
  final confirmLeave = FlowClose.confirmOf(context);
  // The route sits outside the flow, so it is handed the flow's Theme (the
  // workflow's colours) and scope (its texts and providers), as the cropper is.
  final flowTheme = Theme.of(context);
  final flowScope = flowScopeOf(context);
  final popped = await Navigator.of(context).push<PhotoCameraPop>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => inFlowScope(
        flowScope,
        Theme(
          data: flowTheme,
          child: PhotoCameraScreen(
            title: title,
            instruction: instruction,
            guideAspect: guideAspect,
            allowUpload: allowUpload,
            canClose: flowClose != null,
            confirmLeave: confirmLeave,
          ),
        ),
      ),
    ),
  );
  switch (popped) {
    case null:
      return PhotoCameraResult.cancelled;
    case PhotoCameraClosed():
      // The camera's route is gone, so the flow's close finds the flow on top,
      // exactly as the header's X does.
      flowClose?.call();
      return PhotoCameraResult.cancelled;
    case PhotoCameraUpload():
      return PhotoCameraResult.upload;
    case PhotoCameraTaken(:final shot):
      // Straight back: the re-encode is the caller's, behind its preview.
      return PhotoCameraResult.taken(shot);
  }
}

/// The still as image_picker's `imageQuality: 90` handed it back: a JPEG at
/// quality 90, full size, turned upright from its EXIF. The callers' size check
/// and upload were written for that. Falls back to the still as taken if the
/// re-encode fails, so a photo is never lost to it.
Future<XFile> photoAsJpeg90(XFile shot) async {
  final raw = await shot.readAsBytes();
  var bytes = raw;
  try {
    final out = await FlutterImageCompress.compressWithList(
      raw,
      quality: kPhotoJpegQuality,
      // Larger than any sensor: the photo is never scaled down here.
      minWidth: 1 << 15,
      minHeight: 1 << 15,
      format: CompressFormat.jpeg,
    );
    if (out.isNotEmpty) bytes = out;
  } catch (_) {
    bytes = raw;
  }
  // The camera's own details (EXIF), read from the still before the re-encode
  // drops them, kept for the photo's upload (services/file_metadata).
  rememberFileMetadata(bytes, originalFileMetadata(raw, name: shot.name));
  final name = 'photo_${DateTime.now().millisecondsSinceEpoch}.jpg';
  try {
    final path = '${File(shot.path).parent.path}/$name';
    await File(path).writeAsBytes(bytes, flush: true);
    return XFile(path, mimeType: 'image/jpeg', name: name);
  } catch (_) {
    return XFile.fromData(bytes, mimeType: 'image/jpeg', name: name);
  }
}

enum _Phase { checking, primer, denied, camera }

/// The camera's screen: the permission states, then the viewfinder. The scan's
/// own permission handling and screens, each with the way out (back, close)
/// the camera itself has.
class PhotoCameraScreen extends ConsumerStatefulWidget {
  final String title;
  final String? instruction;
  final double? guideAspect;
  final bool allowUpload;

  /// Whether the flow can be closed, which draws the X.
  final bool canClose;

  /// Asked before the X closes the flow, over the camera, so Keep going
  /// returns to it still running. Null closes at once.
  final Future<bool> Function(BuildContext context)? confirmLeave;

  const PhotoCameraScreen({
    super.key,
    required this.title,
    this.instruction,
    this.guideAspect,
    this.allowUpload = true,
    this.canClose = false,
    this.confirmLeave,
  });

  @override
  ConsumerState<PhotoCameraScreen> createState() => _PhotoCameraScreenState();
}

class _PhotoCameraScreenState extends ConsumerState<PhotoCameraScreen>
    with WidgetsBindingObserver {
  _Phase _phase = _Phase.checking;
  bool _initializing = false;
  bool _hasTorch = false;
  bool _torchOn = false;

  /// True while a still is being taken. The shutter is never disabled; this
  /// drops a second tap so two captures never contend for the camera.
  bool _capturing = false;

  /// The press being answered: flash, veil, frozen frame and pill.
  PhotoShotState _shot = PhotoShotState.live;
  Timer? _slowTimer;

  /// Set once the route has been popped, so nothing pops it twice.
  bool _leaving = false;

  // Android's native camera, the scan's, with no frame analysis. Null on iOS
  // and on the Android fallback, where the camera plugin drives the feed.
  NativeDocumentCamera? _native;
  int? _nativeTextureId;
  int _nativePreviewW = 0;
  int _nativePreviewH = 0;

  // Set when the native camera failed to start, so the plugin fallback sticks
  // for the rest of the screen.
  bool _nativeFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _slowTimer?.cancel();
    // The controller is released by the camera provider when this route, its
    // only listener, goes. The native camera is ours to close.
    final native = _native;
    _native = null;
    if (native != null) unawaited(native.dispose());
    super.dispose();
  }

  /// The camera, straight away when access is already granted; otherwise the
  /// "Allow camera access" primer first, as the scan does.
  Future<void> _check() async {
    bool granted;
    try {
      granted = await hasCameraPermission();
    } catch (_) {
      granted = false;
    }
    if (!mounted) return;
    if (granted) {
      _start();
    } else {
      setState(() => _phase = _Phase.primer);
    }
  }

  Future<void> _start() async {
    if (_initializing || !mounted) return;
    _initializing = true;
    setState(() => _phase = _Phase.camera);
    try {
      // Android: an explicit permission gate before the camera opens. iOS is
      // left to the camera controller's own denial signal, as on the scan.
      if (Platform.isAndroid) {
        bool granted;
        try {
          granted = await requestCameraPermission();
        } catch (_) {
          granted = false;
        }
        if (!mounted) return;
        if (!granted) {
          setState(() => _phase = _Phase.denied);
          return;
        }
      }
      // Android's normal path; the plugin below is the fallback.
      if (photoCameraSourceFor(defaultTargetPlatform) ==
              PhotoCameraSource.native &&
          !_nativeFailed &&
          await _startNative()) {
        return;
      }
      if (!mounted) return;
      final notifier = ref.read(cameraNotifierProvider.notifier);
      // A photo only: no sound, no clip, no frame stream.
      await notifier.initialize(
        direction: CameraLensDirection.back,
        resolution: CaptureConfig.documentResolution,
        // The camera picked from "Select camera" this session, if any.
        cameraName: chosenCameraName(),
      );
      if (!mounted) return;
      final state = ref.read(cameraNotifierProvider);
      setState(() {
        if (state.isPermissionDenied) _phase = _Phase.denied;
        _hasTorch = notifier.hasTorch;
        _torchOn = false;
      });
    } finally {
      _initializing = false;
    }
  }

  /// Starts the native camera with no frame analysis: preview, torch and
  /// still only. Returns false when it could not start, which latches
  /// [_nativeFailed] so the caller falls back to the plugin.
  Future<bool> _startNative() async {
    final camera = NativeDocumentCamera();
    try {
      // The camera picked from "Select camera" this session, if any.
      final textureId =
          await camera.start(analyze: false, cameraId: chosenCameraName());
      if (!mounted) {
        unawaited(camera.dispose());
        return true; // the screen is gone; nothing to fall back to
      }
      if (textureId < 0) {
        unawaited(camera.dispose());
        _nativeFailed = true;
        return false;
      }
      final hasTorch = await camera.hasTorch();
      if (!mounted) {
        unawaited(camera.dispose());
        return true;
      }
      setState(() {
        _native = camera;
        _nativeTextureId = textureId;
        _nativePreviewW = camera.previewWidth;
        _nativePreviewH = camera.previewHeight;
        _hasTorch = hasTorch;
        _torchOn = false;
      });
      // The camera's name, for the uploads it takes (config/capture_cameras.dart).
      noteCameraOpened(CameraRole.document, cameraWireName(camera.currentCamera));
      return true;
    } catch (_) {
      unawaited(camera.dispose());
      _nativeFailed = true;
      return false;
    }
  }

  // The camera is released when the app is backgrounded (Settings, the OS
  // prompt). On iOS the controller is dead on return, so it is reopened, only
  // while the camera is showing. On Android both the native camera and the
  // plugin reopen by themselves.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted || state != AppLifecycleState.resumed) return;
    if (!Platform.isIOS) return;
    if (_phase != _Phase.camera || _initializing) return;
    _start();
  }

  /// The "Select camera" list, as the document camera builds it: Android's
  /// native camera lists its own cameras, the plugin the plugin's.
  CameraChoice? _cameraChoice({required bool pluginLive}) {
    final native = _native;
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
  /// of the session, so the document camera opens it too. On Android the
  /// native camera is closed and started again on the pick.
  Future<void> _chooseCamera(String name) async {
    if (!mounted || _initializing || _capturing || _leaving) return;
    rememberCamera(name);
    final native = _native;
    setState(() {
      _torchOn = false;
      if (native != null) {
        _native = null;
        _nativeTextureId = null;
      }
    });
    if (native != null) {
      await native.dispose();
      if (!mounted) return;
    }
    await _start();
  }

  Future<void> _toggleTorch() async {
    final next = !_torchOn;
    setState(() => _torchOn = next);
    final native = _native;
    if (native != null) {
      await native.setTorch(next);
    } else {
      await ref.read(cameraNotifierProvider.notifier).setTorch(next);
    }
  }

  /// The press, answered in the same frame: the haptic, the flash (or the
  /// veil's fade under reduced motion) and the dimmed feed. "Hold still…"
  /// follows only if the still is slow to come.
  void _pressed() {
    HapticFeedback.mediumImpact();
    _slowTimer?.cancel();
    setState(() => _shot = _shot.pressed());
    _slowTimer = Timer(kPhotoHoldStillAfter, () {
      if (mounted) setState(() => _shot = _shot.late());
    });
  }

  /// The camera has the picture: the frame freezes and the pill says the
  /// document can be put down.
  void _taken({Uint8List? frozen}) {
    _slowTimer?.cancel();
    if (!mounted) return;
    setState(() => _shot = _shot.taken(frozen: frozen));
  }

  /// The still failed: the live feed again, and the shutter works.
  void _missed() {
    _slowTimer?.cancel();
    if (!mounted) return;
    setState(() => _shot = _shot.failed());
  }

  Future<void> _capture() async {
    if (_capturing || _leaving) return;
    final native = _native;
    if (native != null) return _captureNative(native);
    final controller = ref.read(cameraNotifierProvider.notifier).controller;
    if (controller == null || !controller.value.isInitialized) return;
    _capturing = true;
    _pressed();
    // iOS: the preview is paused as soon as the still is asked for, so the
    // frame stops where the shutter was pressed while the photo is written.
    // Not on Android's plugin fallback, where pausing unbinds the preview
    // from the session taking the still.
    final pause = defaultTargetPlatform == TargetPlatform.iOS;
    var paused = false;
    try {
      final taking = controller.takePicture();
      if (pause) {
        try {
          await controller.pausePreview();
          paused = true;
          _taken();
        } catch (_) {
          // A preview that cannot pause only loses the frozen frame.
        }
      }
      final shot = await taking;
      if (!mounted) return;
      _taken();
      _leave(PhotoCameraTaken(shot));
    } catch (_) {
      // A failed shutter: the live feed again, and the person can tap again.
      if (paused) unawaited(controller.resumePreview().catchError((_) {}));
      _missed();
    } finally {
      _capturing = false;
    }
  }

  /// The native still: upright JPEG bytes (the rotation is baked in
  /// natively), kept as a file so the caller gets the same XFile the plugin
  /// gives. Quality 100 here: [photoAsJpeg90] makes the one lossy pass.
  ///
  /// Its preview cannot be paused, so the veil holds until the still arrives,
  /// which is then drawn over the feed as the frozen frame.
  Future<void> _captureNative(NativeDocumentCamera native) async {
    _capturing = true;
    _pressed();
    try {
      final bytes = await native.captureStill(quality: 100);
      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) {
        _missed();
        return;
      }
      _taken(frozen: bytes);
      final shot = await _stillFile(bytes);
      if (!mounted) return;
      _leave(PhotoCameraTaken(shot));
    } catch (_) {
      // A failed shutter: the live feed again, and the person can tap again.
      _missed();
    } finally {
      _capturing = false;
    }
  }

  static Future<XFile> _stillFile(List<int> bytes) async {
    Directory dir;
    try {
      dir = await getTemporaryDirectory();
    } catch (_) {
      dir = Directory.systemTemp;
    }
    final name = 'CAP_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final path = '${dir.path}/$name';
    await File(path).writeAsBytes(bytes, flush: true);
    return XFile(path, mimeType: 'image/jpeg', name: name);
  }

  void _leave([PhotoCameraPop? result]) {
    if (_leaving || !mounted) return;
    _leaving = true;
    Navigator.of(context).pop(result);
  }

  VoidCallback? get _onClose => widget.canClose ? _close : null;

  bool _askingLeave = false;

  Future<void> _close() async {
    final ask = widget.confirmLeave;
    if (ask != null) {
      // A second tap while the question is up changes nothing.
      if (_askingLeave) return;
      _askingLeave = true;
      final leave = await ask(context);
      _askingLeave = false;
      if (!leave) return;
    }
    _leave(const PhotoCameraClosed());
  }

  VoidCallback? get _onUpload =>
      widget.allowUpload ? () => _leave(const PhotoCameraUpload()) : null;

  @override
  Widget build(BuildContext context) {
    final cameraState = ref.watch(cameraNotifierProvider);
    if (_phase == _Phase.camera) {
      final controller = ref.read(cameraNotifierProvider.notifier).controller;
      return AnnotatedRegion<SystemUiOverlayStyle>(
        // Light icons: the camera feed behind the status bar is dark.
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: PhotoViewfinder(
            controller: cameraState.isReady ? controller : null,
            nativeTextureId: _nativeTextureId,
            nativePreviewW: _nativePreviewW,
            nativePreviewH: _nativePreviewH,
            // A live native texture owns the feed; the plugin's state is
            // irrelevant then.
            isLoading: _nativeTextureId == null &&
                (cameraState.isLoading || _initializing),
            error: _nativeTextureId == null &&
                    cameraState.status == CameraStatus.error
                ? cameraState.errorIn(context.verificationText)
                : null,
            title: widget.title,
            instruction: widget.instruction,
            guideAspect: widget.guideAspect,
            onCapture: () => unawaited(_capture()),
            onBack: _leave,
            onClose: _onClose,
            onUpload: _onUpload,
            torchOn: _torchOn,
            onToggleTorch: _hasTorch ? () => unawaited(_toggleTorch()) : null,
            cameraChoice: _cameraChoice(
                pluginLive: cameraState.isReady && controller != null),
            shot: _shot,
          ),
        ),
      );
    }
    return _buildPreCamera(context);
  }

  /// Before the camera runs: the same screens the scan shows, under the
  /// camera's own top bar.
  Widget _buildPreCamera(BuildContext context) {
    final colors = context.myazaColors;
    final insets = MediaQueryData.fromView(View.of(context)).viewPadding;
    final t = context.verificationText;
    final Widget content = switch (_phase) {
      _Phase.primer => CameraPermissionPrimingView(
          message: t('primer.camera.body'),
          onGrant: () => unawaited(_start()),
        ),
      _Phase.denied => CameraPermissionView(
          message: widget.allowUpload
              ? t(PhotoCopyKeys.permissionDenied)
              : t(PhotoCopyKeys.permissionDeniedNoUpload),
          onOpenSettings: openDeviceAppSettings,
          // iOS: only Settings can grant, and that relaunches the app.
          onRetry: Platform.isIOS ? null : () => unawaited(_start()),
          secondaryAction: _onUpload == null
              ? null
              : UiButton.ghost(
                  label: t('uploadDocument.camera.uploadInstead'),
                  onPressed: _onUpload,
                ),
        ),
      _ => Center(
          child: SizedBox.square(
            dimension: kViewfinderSpinnerSize,
            child: UiSpinner(color: colors.primary, strokeWidth: 2),
          ),
        ),
    };
    return Scaffold(
      backgroundColor: colors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: EdgeInsets.only(
              left: UiSpacing.lg,
              right: UiSpacing.lg,
              top: immersiveTopBarTop(insets.top) + kImmersiveTopBarHeight,
              bottom: insets.bottom,
            ),
            child: content,
          ),
          Positioned(
            key: kDocumentTopBarKey,
            top: immersiveTopBarTop(insets.top),
            left: 0,
            right: 0,
            height: kImmersiveTopBarHeight,
            child: ImmersiveTopBar(
              onBack: _leave,
              country: null,
              documentLabel: widget.title,
              onClose: _onClose,
            ),
          ),
        ],
      ),
    );
  }
}
