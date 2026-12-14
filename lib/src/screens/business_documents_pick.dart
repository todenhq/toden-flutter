part of 'business_documents_screen.dart';

// ─── Business documents: picking, uploading and removing a group's file ──────
//
// The picking itself is shared (document_pick.dart) so every screen that asks
// for a document offers the same three sources. What stays here is the part that
// reads this screen's own state (`mounted`, the previews, the error), which is
// why it is a `part` rather than a helper.
//
// The upload names its GROUP: the applicant never says which document it is,
// and the server recognises it from its text. Until then its `type` is the
// group's first document. A group holds one document, so an upload replaces
// whatever the group held.

extension _BusinessDocumentPickOps on _BusinessDocumentsScreenState {
  /// Picks the file for [group]: the source sheet offers the photo library,
  /// the camera (the SDK's own, titled with the group) and Files.
  /// [source] skips the sheet (the "Take a photo" tile opens the camera);
  /// [allowCamera] false leaves the camera out of it (the "Upload a file"
  /// tile, 2026-12-12).
  Future<void> _pick(BusinessDocumentGroup group,
      {MediaSource? source, bool allowCamera = true}) async {
    _rebuild(() => _error = null);
    final result = await pickDocument(context,
        slotKey: group.key,
        cameraTitle: group.title,
        source: source,
        allowCamera: allowCamera);
    if (!mounted) return;
    if (result.error != null) {
      _fail(group.key, result.error!);
      return;
    }
    final taken = result.photo;
    if (taken != null) {
      await _savePhoto(group, taken);
      return;
    }
    final file = result.file;
    if (file == null) return; // cancelled
    await _upload(group, file);
  }

  /// A photo off the camera: shown at once, then prepared and uploaded behind
  /// its preview. Try again comes back here with the same photo.
  Future<void> _savePhoto(
      BusinessDocumentGroup group, PendingPhoto<PickedDocument> photo) async {
    final key = group.key;
    _rebuild(() {
      _error = null;
      _pending[key] = photo..retrying();
    });
    final PickedDocument file;
    try {
      file = await photo.prepared();
    } on PhotoSaveException catch (e) {
      if (_pending[key] == photo) _fail(key, e.message);
      return;
    } catch (_) {
      if (!mounted || _pending[key] != photo) return;
      _fail(key,
          context.verificationText('uploadDocument.pick.photoUnreadable'));
      return;
    }
    // Retaken meanwhile: the newer photo is the one saved.
    if (!mounted || _pending[key] != photo) return;
    await _upload(group, file);
  }

  /// A Sandbox sample (widgets/sample_document_action.dart): its bytes are
  /// known as the sample, so the upload names it and sends nothing
  /// (config/sample_documents.dart). Filed as the group's document it is, and
  /// read for its people as any upload is. Mirrors the web SDK's takeSample.
  Future<void> _takeSample(BusinessDocumentGroup group, PickedSample picked) {
    final documentType =
        groupDocumentOf(picked.sample, [for (final type in group.types) type.key]);
    return _upload(
      group,
      PickedDocument(
        bytes: picked.bytes,
        mimeType: 'image/jpeg',
        fileName: '${picked.sample.id}.jpg',
        capture: UploadCapture.upload,
      ),
      documentType: documentType,
    );
  }

  /// [documentType] files the upload as that document of the group (a
  /// sample, whose document is known); otherwise the group's first, until the
  /// server recognises it.
  Future<void> _upload(BusinessDocumentGroup group, PickedDocument file,
      {String? documentType}) async {
    final key = group.key;
    final bytes = file.bytes;
    final sizeError = uploadSizeError(file.mimeType, bytes.length,
        t: context.verificationText);
    if (sizeError != null) {
      _fail(key, sizeError);
      return;
    }
    final isPdf = file.mimeType == 'application/pdf';
    _rebuild(() => _uploadingKey = key);
    final t = context.verificationText;
    try {
      final notifier = ref.read(kYCNotifierProvider.notifier);
      final mediaId = await notifier.api.upload(
          bytes, file.mimeType, MediaType.businessDocument,
          capture: file.capture);
      if (!mounted) return;
      notifier.setBusinessDocuments(withGroupUpload(
        group,
        ref.read(kYCNotifierProvider).businessDocuments,
        BusinessDocumentUpload(
          type: documentType ?? group.types.first.key,
          group: key,
          mediaId: mediaId,
          fileName: file.fileName,
          size: bytes.length,
          // On the record, so the thumbnail survives leaving the step:
          // screen-local preview state dies with the widget.
          previewPath: file.previewPath,
          isPdf: isPdf,
        ),
      ));
      // Read it for the people it names, so the key-people step opens with
      // them. In the background: the applicant carries on meanwhile.
      unawaited(notifier.readDocumentPeople(group, mediaId));
      _rebuild(() {
        _uploadingKey = null;
        _pending.remove(key);
        _forget(key);
        if (isPdf) {
          _pdfKeys.add(key);
        } else {
          _previews[key] = bytes;
        }
      });
    } on VerificationApiException catch (e) {
      _fail(key, e.message ?? t('business.documents.errorUpload'));
      widget.onError?.call(e);
      _showUploadError(group, e, file, documentType);
    } catch (e) {
      _fail(key, t('business.documents.errorUpload'));
      _showUploadError(group, e, file, documentType);
    }
  }

  /// The failure in the upload error sheet, over the step as it was left: Try
  /// again sends the same file (a camera photo through its own retry, so its
  /// preview says Saving again); "Choose another file" opens the file sources.
  void _showUploadError(BusinessDocumentGroup group, Object error,
      PickedDocument file, String? documentType) {
    if (!mounted) return;
    final pending = _pending[group.key];
    unawaited(showUploadErrorSheet(
      context,
      error,
      onRetry: () {
        if (!mounted) return;
        if (pending != null && _pending[group.key] == pending) {
          _savePhoto(group, pending);
        } else {
          _upload(group, file, documentType: documentType);
        }
      },
      onChooseAnother: () {
        if (mounted) _pick(group, allowCamera: false);
      },
    ));
  }

  void _forget(String key) {
    _previews.remove(key);
    _pdfKeys.remove(key);
  }

  void _fail(String key, String message) {
    if (!mounted) return;
    // A camera photo keeps its preview, with the message, Try again and
    // Retake on it.
    final pending = _pending[key];
    if (pending != null) {
      _rebuild(() {
        _uploadingKey = null;
        pending.fail(message);
      });
      return;
    }
    // The group keeps whatever it held: a failed replacement is not a removal.
    _rebuild(() {
      _uploadingKey = null;
      _error = message;
    });
  }

  void _remove(BusinessDocumentGroup group) {
    final notifier = ref.read(kYCNotifierProvider.notifier);
    _rebuild(() {
      _error = null;
      _pending.remove(group.key);
      _forget(group.key);
    });
    notifier.setBusinessDocuments(withoutGroupUpload(
        group, ref.read(kYCNotifierProvider).businessDocuments));
  }
}
