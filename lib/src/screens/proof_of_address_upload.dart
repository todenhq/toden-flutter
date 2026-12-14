part of 'proof_of_address_screen.dart';

// ─── Proof of Address — uploading, failing, removing ─────────────────────────
//
// The screen's upload lifecycle, split out of the screen (200-line rule). A
// part rather than a helper because every operation reads and writes the
// screen's own private state (`_uploading`, `_fileName`, the preview) and
// reports through its `ref` and `widget`.

extension _PoaUploadOps on _ProofOfAddressScreenState {
  /// "Take a photo": the SDK's own rear camera, straight away. Its Upload is
  /// the step's own, and is left out when the workflow wants the camera.
  Future<void> _takePhoto() async {
    _rebuild(() => _error = null);
    final shot = await openPhotoCamera(
      context,
      title: context.verificationText('proofOfAddress.title'),
      instruction: context.verificationText(PhotoCopyKeys.fitDocument),
      allowUpload: _cfg.capture != PoaCapture.camera,
    );
    if (!mounted) return;
    switch (shot.exit) {
      case PhotoCameraExit.cancelled:
        return;
      case PhotoCameraExit.upload:
        await _pickFile();
      case PhotoCameraExit.photo:
        // Shown at once from the still; re-encoded and uploaded behind it.
        await _savePhoto(PendingPhoto(
            shot.still!.path, () async => readPoaImage(await shot.prepare())));
    }
  }

  /// A photo off the camera: its preview at once, then prepared and uploaded
  /// behind it. Try again comes back here with the same photo.
  Future<void> _savePhoto(PendingPhoto<PoaPick> photo) async {
    _rebuild(() {
      _error = null;
      _pendingPhoto = photo..retrying();
    });
    final PoaPick picked;
    try {
      picked = await photo.prepared();
    } on PoaPickException catch (e) {
      if (!mounted || _pendingPhoto != photo) return;
      _failUpload(context.verificationText(e.textKey));
      return;
    } catch (_) {
      if (!mounted || _pendingPhoto != photo) return;
      _failUpload(
          context.verificationText('uploadDocument.pick.photoUnreadable'));
      return;
    }
    // Retaken meanwhile: the newer photo is the one saved.
    if (!mounted || _pendingPhoto != photo) return;
    await _upload(picked.bytes, picked.mime, picked.name, UploadCapture.camera);
  }

  /// "Upload a file": a PDF or an image. The native file picker opens the
  /// Files app only, so the photo library is offered beside it (the web's
  /// file input gets that choice from the browser).
  Future<void> _pickFile() async {
    _rebuild(() => _error = null);
    final source = await showMediaSourceSheet(
      context,
      allowCamera: false,
      title: context.verificationText('proofOfAddress.action.file'),
    );
    if (source == null || !mounted) return;
    await _pickFrom(
        () => source == MediaSource.files
            ? pickPoaFile()
            : pickPoaImage(ImageSource.gallery),
        UploadCapture.upload);
  }

  /// [capture]: the SDK's camera took it, or the person picked the file.
  Future<void> _pickFrom(
      Future<PoaPick?> Function() pick, UploadCapture capture) async {
    _rebuild(() => _error = null);
    try {
      final picked = await pick();
      if (picked == null || !mounted) return; // cancelled
      await _upload(picked.bytes, picked.mime, picked.name, capture);
    } on PoaPickException catch (e) {
      if (!mounted) return;
      _failUpload(context.verificationText(e.textKey));
    }
  }

  Future<void> _upload(
      Uint8List bytes, String mime, String name, UploadCapture capture) async {
    final sizeError =
        uploadSizeError(mime, bytes.length, t: context.verificationText);
    if (sizeError != null) {
      _failUpload(sizeError);
      return;
    }
    final isPdf = mime == 'application/pdf';
    _rebuild(() {
      _uploading = true;
      _fileName = name;
      _previewIsPdf = isPdf;
      // Only images are renderable; a PDF falls back to the document tile.
      _previewBytes = isPdf ? null : bytes;
    });
    try {
      final api = ref.read(kYCNotifierProvider.notifier).api;
      final mediaId = await api.upload(bytes, mime, MediaType.proofOfAddress,
          capture: capture);
      if (!mounted) return;
      ref
          .read(kYCNotifierProvider.notifier)
          .setProofOfAddress(mediaId, _type.key);
      _rebuild(() {
        _uploading = false;
        _pendingPhoto = null;
      });
    } on VerificationApiException catch (e) {
      _failUpload(e.message ??
          context.verificationText('uploadDocument.error.uploadRetry'));
      widget.onError?.call(e);
      _showUploadError(e, bytes, mime, name, capture);
    } catch (e) {
      _failUpload(context.verificationText('uploadDocument.error.uploadRetry'));
      _showUploadError(e, bytes, mime, name, capture);
    }
  }

  /// The failure in the upload error sheet, over the step as it was left: Try
  /// again sends the same file (a camera photo through its own retry, so its
  /// preview says Saving again).
  void _showUploadError(Object error, Uint8List bytes, String mime,
      String name, UploadCapture capture) {
    if (!mounted) return;
    final pending = _pendingPhoto;
    unawaited(showUploadErrorSheet(
      context,
      error,
      onRetry: () {
        if (!mounted) return;
        if (pending != null && _pendingPhoto == pending) {
          _savePhoto(pending);
        } else {
          _upload(bytes, mime, name, capture);
        }
      },
      onChooseAnother: _cfg.capture == PoaCapture.camera
          ? null
          : () {
              if (mounted) _pickFile();
            },
    ));
  }

  void _failUpload(String message) {
    if (!mounted) return;
    _rebuild(() {
      _uploading = false;
      _fileName = null;
      _previewBytes = null;
      _previewIsPdf = false;
      // A camera photo keeps its preview, with the message, Try again and
      // Retake on it.
      final pending = _pendingPhoto;
      if (pending != null) {
        pending.fail(message);
      } else {
        _error = message;
      }
    });
  }

  void _remove() {
    ref.read(kYCNotifierProvider.notifier).clearProofOfAddress();
    _rebuild(() {
      _pendingPhoto = null;
      _fileName = null;
      _previewBytes = null;
      _previewIsPdf = false;
      _error = null;
    });
  }
}
