import 'dart:async';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:camera/camera.dart';

import '../config/camera_choice.dart' show cameraWireName;
import '../config/capture_cameras.dart';
import '../liveness/depth_frame.dart';
import 'combined_cameras.dart' show loadSystemCameraNames;
import 'file_metadata/file_metadata.dart'
    show cameraFacingName, cameraStillMetadata, frameCaptureMetadata, rememberFileMetadata;
import 'image_service.dart';

// ─── Silent capture: one headless front-camera frame ─────────────────────────
//
// Taken on the document review (config/silent_capture.dart): the rear camera
// has been released and the person is looking at the photo they just took.
// The front camera is opened with no preview widget, given a moment for
// exposure to settle, and one frame is taken, then the camera is closed.
//
//   • iOS reads a frame off the image stream: `takePicture` goes through
//     AVCapturePhotoOutput, which plays the shutter sound.
//   • Android takes a still: CameraX makes no sound, and a still avoids a
//     YUV conversion.
//
// Everything is best-effort: no front camera, a device that is still busy, a
// timeout or any camera error returns null, and the flow never waits on it
// beyond the review it runs behind.

/// How long the front camera runs before the frame is taken.
const Duration kSilentFrontSettle = Duration(milliseconds: 900);

/// The longest a grab may take, opening and closing included.
const Duration kSilentFrontTimeout = Duration(seconds: 6);

/// Takes one JPEG from the front camera, or null. [cancelled] is polled
/// between steps: once it returns true the camera is closed and nothing is
/// returned (the screen needs the camera back, or has gone).
Future<Uint8List?> grabSilentFrontFrame({required bool Function() cancelled}) async {
  CameraController? controller;
  try {
    return await _grab(cancelled, (c) => controller = c).timeout(kSilentFrontTimeout);
  } catch (_) {
    return null;
  } finally {
    final c = controller;
    if (c != null) {
      try {
        if (c.value.isStreamingImages) await c.stopImageStream();
      } catch (_) {/* closing anyway */}
      try {
        await c.dispose();
      } catch (_) {/* already gone */}
    }
  }
}

Future<Uint8List?> _grab(
  bool Function() cancelled,
  void Function(CameraController) opened,
) async {
  // Never under an iPhone depth frame, which holds the same front camera.
  await depthCameraFree();
  final cameras = await availableCameras();
  // iOS's own camera names, for the silent frame's camera name below.
  await loadSystemCameraNames();
  final front = cameras.where((c) => c.lensDirection == CameraLensDirection.front);
  if (front.isEmpty || cancelled()) return null;

  final controller = CameraController(
    front.first,
    ResolutionPreset.medium,
    enableAudio: false,
    imageFormatGroup: Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.jpeg,
  );
  opened(controller);
  await controller.initialize();
  // The front camera's name, for the silent frame (config/capture_cameras.dart).
  noteCameraOpened(CameraRole.face, cameraWireName(front.first));
  if (cancelled()) return null;

  final facing = cameraFacingName(front.first.lensDirection);
  if (Platform.isIOS) {
    CameraImage? latest;
    DateTime? latestAt;
    await controller.startImageStream((image) {
      latest = image;
      latestAt = DateTime.now();
    });
    await Future<void>.delayed(kSilentFrontSettle);
    await controller.stopImageStream();
    final image = latest;
    if (image == null || cancelled() || image.planes.isEmpty) return null;
    final plane = image.planes.first;
    return encodeSilentStreamFrame(
      bytes: plane.bytes,
      width: image.width,
      height: image.height,
      bytesPerRow: plane.bytesPerRow,
      takenAt: latestAt ?? DateTime.now(),
      facing: facing,
    );
  }

  await Future<void>.delayed(kSilentFrontSettle);
  if (cancelled()) return null;
  final takenAt = DateTime.now();
  final file = await controller.takePicture();
  final bytes = await file.readAsBytes();
  if (cancelled() || bytes.isEmpty) return null;
  return encodeSilentStill(bytes, takenAt: takenAt, facing: facing);
}

/// iOS: the silent frame encoded from a BGRA stream frame. A stream frame
/// carries no EXIF, so what the capture knows (the frame's size, the moment,
/// the camera's facing) is kept for its upload (services/file_metadata).
Future<Uint8List?> encodeSilentStreamFrame({
  required Uint8List bytes,
  required int width,
  required int height,
  required int bytesPerRow,
  required DateTime takenAt,
  String? facing,
}) async {
  final jpeg = await processSelfieFrame(
    bytes: bytes,
    width: width,
    height: height,
    bytesPerRow: bytesPerRow,
    bgra: true,
    mirror: false,
  );
  if (jpeg != null) {
    rememberFileMetadata(
        jpeg,
        frameCaptureMetadata(
            takenAt: takenAt, width: width, height: height, facing: facing));
  }
  return jpeg;
}

/// Android: the silent frame re-encoded from the camera's still. The still's
/// own details (EXIF, type, size) are read from it before the re-encode drops
/// them, the moment and the camera's facing filling what it leaves out, and
/// kept for its upload (services/file_metadata), read in a later turn so it
/// never holds the frame.
Future<Uint8List> encodeSilentStill(Uint8List still,
    {required DateTime takenAt, String? facing}) async {
  final jpeg = await processSelfieStreamStill(still);
  rememberFileMetadata(
      jpeg,
      Future(() =>
          cameraStillMetadata(still, takenAt: takenAt, facing: facing)));
  return jpeg;
}
