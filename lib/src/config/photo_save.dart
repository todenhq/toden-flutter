// ─── A photo shown at once and saved behind its preview ─────────────────────
//
// The SDK's camera hands its still back the moment it exists
// (screens/photo_camera.dart). The step shows it straight away, from the
// still on disk, and only then re-encodes it, checks its size and uploads it.
// Meanwhile the step's Continue says "Saving…" and holds. A failure stays on
// the preview, with Try again (the same photo, sent again) and Retake (the
// camera again), never as a silent wait on the camera.
//
// Used by proof of address, the supporting documents and the business
// documents (widgets/photo_saving_preview.dart draws it).

/// Where a photo's save is.
enum PhotoSaveStatus { saving, failed }

/// A failure the person can read, from preparing the photo (it could not be
/// read, or it is too large).
class PhotoSaveException implements Exception {
  final String message;
  const PhotoSaveException(this.message);

  @override
  String toString() => message;
}

/// A photo just taken, shown from [stillPath] while [prepared] makes what the
/// upload sends. [T] is the step's own shape of a picked file.
class PendingPhoto<T> {
  PendingPhoto(this.stillPath, Future<T> Function() prepare)
      : _prepare = prepare;

  /// The still as the camera wrote it: the preview, at once.
  final String stillPath;
  final Future<T> Function() _prepare;
  Future<T>? _prepared;

  PhotoSaveStatus _status = PhotoSaveStatus.saving;
  String? _error;

  PhotoSaveStatus get status => _status;
  bool get saving => _status == PhotoSaveStatus.saving;
  bool get failed => _status == PhotoSaveStatus.failed;

  /// What went wrong, shown on the preview; null while saving.
  String? get error => _error;

  /// The photo as the upload wants it, made once, so Try again sends the
  /// same photo without making it again. A prepare that failed is tried
  /// afresh.
  Future<T> prepared() => _prepared ??= _run();

  Future<T> _run() async {
    try {
      return await _prepare();
    } catch (_) {
      _prepared = null;
      rethrow;
    }
  }

  /// Saving (again, after Try again).
  void retrying() {
    _status = PhotoSaveStatus.saving;
    _error = null;
  }

  /// The save failed: the preview stays, with the message.
  void fail(String message) {
    _status = PhotoSaveStatus.failed;
    _error = message;
  }
}
