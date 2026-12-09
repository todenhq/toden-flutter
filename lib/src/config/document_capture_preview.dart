/// The photos a document capture's review showed, kept for the back journey on
/// a multi-ID flow.
///
/// The capture screen holds its photos in its own state, which dies with the
/// step. On a multi-ID flow each ID is committed (and its working capture
/// cleared) when the person leaves it, so Back into that ID would otherwise
/// reopen the camera for a document that is still perfectly good. The screen
/// hands its review here as it leaves, the commit carries it in the ID's slot,
/// and Back restores it, so the capture reopens on the same review.
///
/// In memory only: never saved with the session's progress and never sent.
/// The photos are the review's own compressed bytes (the same objects, not
/// copies), and the recordings are the local clip paths the review would have
/// uploaded, so a retake of one side still sends the other side's clip.
library;

import 'dart:typed_data';

import '../providers/verification_state.dart' show VerificationState;
import 'upload_capture.dart';

class DocumentCapturePreview {
  /// The ID these photos are of, so they are never shown for another one.
  final String idType;
  final Uint8List front;
  final Uint8List? back;
  final String? frontRecording;
  final String? backRecording;

  /// How each photo was taken, so a retake of the other side still says it.
  final UploadCapture? frontSource;
  final UploadCapture? backSource;

  const DocumentCapturePreview({
    required this.idType,
    required this.front,
    this.back,
    this.frontRecording,
    this.backRecording,
    this.frontSource,
    this.backSource,
  });
}

/// The review the capture screen should reopen on, or null for the camera.
///
/// Only a review that is still the working ID's, with its front photo still
/// uploaded, comes back: anything else is a capture to take afresh.
DocumentCapturePreview? documentPreviewToRestore(VerificationState state) {
  final preview = state.documentPreview;
  if (preview == null) return null;
  if (state.selectedIdType?.key != preview.idType) return null;
  if (state.mediaIds.documentFront == null) return null;
  if (preview.back != null && state.mediaIds.documentBack == null) return null;
  return preview;
}
