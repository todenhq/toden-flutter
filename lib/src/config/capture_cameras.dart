// Which camera took each capture, sent to the server as the upload's `camera`
// field, and the face camera block on `metadata.device.integrity.camera`.
// Names come from config/camera_choice.dart (cameraWireName), normalised by
// config/camera_name.dart. Mirrors the web SDK's lib/capture-cameras.ts and
// React Native's lib/capture-cameras.ts.
//
// Kept by role, never as "the last camera": a document's photo must not take
// the selfie camera's name. Two roles:
//   face      the front camera (selfie, liveness recording and depth map, the
//             silent frames, which this SDK takes from the front camera);
//   document  the document camera (ID sides and their recordings, proof of
//             address, address, supporting and company document photos).
// An upload from a file, a signature or a Sandbox sample has no camera, so it
// never carries one.

import 'camera_name.dart';
import 'upload_capture.dart';

enum CameraRole { face, document }

final Map<CameraRole, String> _opened = {};

/// Notes the camera opened for a role, by its name. No usable name clears
/// the role.
void noteCameraOpened(CameraRole role, String? name) {
  final clean = normaliseCameraName(name);
  if (clean != null) {
    _opened[role] = clean;
  } else {
    _opened.remove(role);
  }
}

/// The name of the camera last opened for a role in this session, if known.
String? cameraOpenedFor(CameraRole role) => _opened[role];

const _faceTypes = {'selfie', 'liveness_video', 'liveness_depth', 'silent_capture'};
const _documentRecordings = {'document_front_video', 'document_back_video'};

/// PURE. Which camera took an upload of this [type], by role, or null when it
/// came from no camera: a Sandbox sample, a file the person picked, or a type
/// the SDK never captures live unless it says so ([UploadCapture.camera]).
CameraRole? uploadCameraRole(String type,
    {UploadCapture? capture, bool sample = false}) {
  if (sample || capture == UploadCapture.upload) return null;
  if (_faceTypes.contains(type)) return CameraRole.face;
  if (_documentRecordings.contains(type)) return CameraRole.document;
  return capture == UploadCapture.camera ? CameraRole.document : null;
}

/// The camera name an upload carries: its role's camera; null when none
/// applies or none is known.
String? uploadCamera(String type, {UploadCapture? capture, bool sample = false}) {
  final role = uploadCameraRole(type, capture: capture, sample: sample);
  return role == null ? null : cameraOpenedFor(role);
}

/// PURE. The face camera as `metadata.device.integrity.camera` carries it
/// from a phone, or null when no name is known.
///
/// `label` is the camera USED: the camera the face check opened. `expected`
/// is the camera a genuine capture is expected to come from: the phone's own
/// camera on the side the face check asks for (the front one). Never
/// `suspect`: this SDK has no virtual-camera heuristics, and the server reads
/// a missing `suspect` as no claim, where `false` would read as a clean
/// camera.
Map<String, dynamic>? faceCameraIntegrity(String? used, String? expected) {
  final label = normaliseCameraName(used);
  final own = normaliseCameraName(expected);
  if (label == null && own == null) return null;
  return {
    'signals': <String>[],
    if (label != null) 'label': label,
    if (own != null) 'expected': own,
  };
}

/// Forgets every camera (a new session).
void resetCaptureCameras() => _opened.clear();
