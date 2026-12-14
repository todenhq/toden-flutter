import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/photo_save.dart';
import '../config/sample_documents.dart';
import '../config/signature.dart';
import '../config/supporting_documents.dart';
import '../config/theme.dart';
import '../config/upload_limits.dart';
import '../config/upload_capture.dart';
import '../providers/verification_provider.dart';
import '../providers/step_order.dart';
import '../services/api_service.dart';
import '../widgets/photo_saving_preview.dart';
import '../widgets/sample_document_action.dart';
import '../widgets/step_footer.dart';
import '../widgets/upload_error_sheet.dart';
import 'document_pick.dart';
import 'supporting_document_card.dart';
import 'supporting_document_carousel.dart';
import '../providers/business_documents_provider.dart';
import '../utils/display_file_name.dart';
import '../widgets/media_source_sheet.dart';
import '../i18n/text_scope.dart';

// ─── Supporting documents screen ──────────────────────────────────────────────
//
// Artefacts the organisation keeps ON FILE, each one named by the org with its
// own guidance. These are NOT the identity evidence this verification is
// decided on: by the time the applicant reaches this screen they have already
// been checked against the government record, so a document that cannot be
// read costs them nothing. The server records it and the verification stands
// on the lookup.
//
// WHICH documents are asked for depends on the ID they picked — a document may
// exist only because they used a particular ID — so the screen is only in the
// step order when that resolution produced something (step_order.dart).
//
// Each card names the values that will be read off that document, because a
// supporting document is whatever the organisation called it: a slot with a
// title alone says nothing about what handing it over is FOR.
//
// The sources and the Continue rule are the business-documents screen's, 1:1,
// so uploading a document feels the same everywhere in the flow.

class SupportingDocumentsScreen extends ConsumerStatefulWidget {
  final void Function(Object error)? onError;
  const SupportingDocumentsScreen({super.key, this.onError});

  @override
  ConsumerState<SupportingDocumentsScreen> createState() =>
      _SupportingDocumentsScreenState();
}

class _SupportingDocumentsScreenState
    extends ConsumerState<SupportingDocumentsScreen> {
  String? _uploadingKey;
  final Map<String, String> _errors = {};

  // In-memory previews for tap-to-check (lost on remount — the row then
  // degrades to the plain uploaded state; the mediaId is what matters).
  final Map<String, Uint8List> _previews = {};
  final Set<String> _pdfKeys = {};

  // A camera photo per document, shown at once and saved behind its preview
  // (config/photo_save.dart) until its upload lands.
  final Map<String, PendingPhoto<PickedDocument>> _pending = {};

  // One document at a time, stacked like the business documents. The open
  // index lives in a provider because the flow's back arrow walks it too.
  bool _pinned = false;

  /// 1 after moving forward, -1 after moving back, 0 before the first move.
  int _direction = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(supportingDocumentIndexProvider.notifier).state = _firstOpen();
      setState(() => _pinned = true);
    });
  }

  // The first document still to provide, so the step opens on it.
  int _firstOpen() {
    final config = ref.read(verificationConfigProvider);
    final state = ref.read(kYCNotifierProvider);
    final slots = resolveSupportingDocuments(
        config.supportingDocuments, verifiedIdComposites(config, state));
    final first = slots.indexWhere(
        (s) => !state.supportingDocuments.any((u) => u.type == s.key));
    return first == -1 ? 0 : first;
  }

  void _open(int index) {
    ref.read(supportingDocumentIndexProvider.notifier).state = index;
  }

  /// A camera document skips the source sheet and opens the camera, with no
  /// Upload in it: the workflow wants it photographed now.
  /// A file document leaves the camera out of the sheet.
  /// [photo]: the card's "Take a photo" tile, the camera straight away with
  /// its Upload, as proof of address (2026-12-12).
  Future<void> _pick(String key,
      {bool camera = false,
      bool photo = false,
      bool allowCamera = true,
      String label = ''}) async {
    setState(() => _errors.remove(key));
    final result = await pickDocument(context,
        slotKey: key,
        source: camera || photo ? MediaSource.camera : null,
        allowCamera: allowCamera,
        cameraTitle: label,
        cameraUpload: !camera);
    if (!mounted) return;
    if (result.error != null) {
      _fail(key, result.error!);
      return;
    }
    final taken = result.photo;
    if (taken != null) {
      await _savePhoto(key, taken);
      return;
    }
    final file = result.file;
    if (file == null) return; // cancelled
    await _upload(key, file);
  }

  /// A photo off the camera: shown at once, then prepared and uploaded behind
  /// its preview. Try again comes back here with the same photo.
  Future<void> _savePhoto(String key, PendingPhoto<PickedDocument> photo) async {
    setState(() {
      _errors.remove(key);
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
    await _upload(key, file);
  }

  Future<void> _upload(String key, PickedDocument file) async {
    final sizeError = uploadSizeError(file.mimeType, file.bytes.length,
        t: context.verificationText);
    if (sizeError != null) {
      _fail(key, sizeError);
      return;
    }
    final isPdf = file.mimeType == 'application/pdf';
    setState(() {
      _uploadingKey = key;
      _previews.remove(key);
      _pdfKeys.remove(key);
      if (isPdf) {
        _pdfKeys.add(key);
      } else {
        _previews[key] = file.bytes;
      }
    });
    try {
      final notifier = ref.read(kYCNotifierProvider.notifier);
      final mediaId = await notifier.api.upload(
          file.bytes, file.mimeType, MediaType.supportingDocument,
          capture: file.capture);
      if (!mounted) return;
      notifier.setSupportingDocument(
        SupportingDocumentUpload(
          type: key,
          mediaId: mediaId,
          fileName: file.fileName,
          previewPath: file.previewPath,
          isPdf: isPdf,
          method: 'uploaded',
        ),
      );
      setState(() {
        _uploadingKey = null;
        _pending.remove(key);
      });
    } on VerificationApiException catch (e) {
      _fail(
          key,
          e.message ??
              context.verificationText('uploadDocument.error.uploadRetry'));
      widget.onError?.call(e);
      _showUploadError(key, e, () => _upload(key, file));
    } catch (e) {
      _fail(key, context.verificationText('uploadDocument.error.uploadRetry'));
      _showUploadError(key, e, () => _upload(key, file));
    }
  }

  /// The failure in the upload error sheet, over the step as it was left: Try
  /// again sends the same file (a camera photo through its own retry, so its
  /// preview says Saving again); [resend] is the picked file's, or the
  /// drawing's ([photo] false: a signature never resends a photo).
  void _showUploadError(String key, Object error, VoidCallback resend,
      {bool photo = true}) {
    if (!mounted) return;
    final pending = photo ? _pending[key] : null;
    final slot = _slotFor(key);
    unawaited(showUploadErrorSheet(
      context,
      error,
      onRetry: () {
        if (!mounted) return;
        if (pending != null && _pending[key] == pending) {
          _savePhoto(key, pending);
        } else {
          resend();
        }
      },
      // A document the workflow wants photographed, or only signed, has no
      // file to choose.
      onChooseAnother: slot == null ||
              slot.capture == SupportingDocumentCapture.camera ||
              slot.capture == SupportingDocumentCapture.draw
          ? null
          : () {
              if (mounted) _pick(key, allowCamera: false, label: slot.label);
            },
    ));
  }

  ResolvedSupportingDocument? _slotFor(String key) {
    final config = ref.read(verificationConfigProvider);
    final slots = resolveSupportingDocuments(config.supportingDocuments,
        verifiedIdComposites(config, ref.read(kYCNotifierProvider)));
    for (final s in slots) {
      if (s.key == key) return s;
    }
    return null;
  }

  Future<void> _sign(
      ResolvedSupportingDocument slot, SignatureDrawing drawing) async {
    final empty =
        context.verificationText('supportingDocuments.error.signatureEmpty');
    final failed =
        context.verificationText('supportingDocuments.error.signatureFailed');
    final key = slot.key;
    if (!drawing.hasSignature) {
      _fail(key, empty);
      return;
    }
    setState(() {
      _errors.remove(key);
      _uploadingKey = key;
    });
    try {
      final notifier = ref.read(kYCNotifierProvider.notifier);
      final mediaId = await notifier.api.uploadSignature(drawing);
      if (!mounted) return;
      notifier.setSupportingDocument(
        SupportingDocumentUpload(
          type: key,
          mediaId: mediaId,
          fileName: slot.label,
          method: 'drawn',
        ),
      );
      setState(() => _uploadingKey = null);
    } on VerificationApiException catch (e) {
      _fail(key, e.error == 'signature_empty' ? empty : failed);
      widget.onError?.call(e);
      // An empty drawing is answered on the pad; the rest in the sheet, whose
      // Try again saves the same drawing.
      if (e.error != 'signature_empty') {
        _showUploadError(key, e, () => _sign(slot, drawing), photo: false);
      }
    } catch (e) {
      _fail(key, failed);
      _showUploadError(key, e, () => _sign(slot, drawing), photo: false);
    }
  }

  void _fail(String key, String message) {
    if (!mounted) return;
    // A camera photo keeps its preview, with the message, Try again and
    // Retake on it.
    final pending = _pending[key];
    if (pending != null) {
      setState(() {
        _uploadingKey = null;
        pending.fail(message);
      });
      return;
    }
    setState(() {
      _uploadingKey = null;
      _previews.remove(key);
      _pdfKeys.remove(key);
      _errors[key] = message;
    });
  }

  void _remove(String key) {
    setState(() {
      _pending.remove(key);
      _previews.remove(key);
      _pdfKeys.remove(key);
      _errors.remove(key);
    });
    ref.read(kYCNotifierProvider.notifier).removeSupportingDocument(key);
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(verificationConfigProvider);
    final state = ref.watch(kYCNotifierProvider);
    final slots = resolveSupportingDocuments(
      config.supportingDocuments,
      verifiedIdComposites(config, state),
    );
    final uploads = state.supportingDocuments;

    SupportingDocumentUpload? uploadFor(String key) {
      for (final u in uploads) {
        if (u.type == key) return u;
      }
      return null;
    }

    final requiredComplete =
        slots.every((s) => !s.required || uploadFor(s.key) != null);
    final stored = ref.watch(supportingDocumentIndexProvider);
    final wanted = _pinned ? stored : _firstOpen();
    final index = slots.isEmpty ? 0 : wanted.clamp(0, slots.length - 1);
    // Another document opened (here or by the flow's back arrow): note which
    // way, for the entrance.
    ref.listen(supportingDocumentIndexProvider, (prev, next) {
      if (!_pinned || prev == null || prev == next) return;
      setState(() => _direction = next > prev ? 1 : -1);
    });
    final slot = slots.isEmpty ? null : slots[index];
    final last = index >= slots.length - 1;
    final provided = slot == null || uploadFor(slot.key) != null;
    final pending = slot == null ? null : _pending[slot.key];
    final saving = pending?.saving ?? false;
    final blocked = (slot != null && slot.required && !provided) ||
        (last && !requiredComplete) ||
        _uploadingKey != null ||
        saving;

    // What a tucked card says it holds, or null when it holds nothing.
    String? heldBy(ResolvedSupportingDocument s) {
      final upload = uploadFor(s.key);
      if (upload == null) return null;
      if (upload.method == 'drawn') {
        return context.verificationText('supportingDocuments.signature.saved');
      }
      return displayFileName(upload.fileName) ??
          context.verificationText('business.documents.uploaded');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (slot != null)
          SupportingDocumentCarousel(
            slots: slots,
            index: index,
            heldBy: heldBy,
            direction: _direction,
            onOpen: _open,
            open: SupportingDocumentCard(
              position: index + 1,
              total: slots.length,
              label: slot.label,
              description: slot.description,
              required: slot.required,
              reads: slot.reads,
              fileName: uploadFor(slot.key)?.fileName,
              previewBytes: _previews[slot.key],
              previewPath: uploadFor(slot.key)?.previewPath,
              // A resumed session's upload: its file is fetched back by it.
              mediaId: uploadFor(slot.key)?.mediaId,
              isPdf: _pdfKeys.contains(slot.key) ||
                  (uploadFor(slot.key)?.isPdf ?? false),
              uploading: _uploadingKey == slot.key,
              error: _errors[slot.key],
              capture: slot.capture,
              drawn: uploadFor(slot.key)?.method == 'drawn',
              onSign: (drawing) => _sign(slot, drawing),
              onTap: () => _pick(slot.key,
                  camera: slot.capture == SupportingDocumentCapture.camera,
                  allowCamera: slot.capture != SupportingDocumentCapture.file,
                  label: slot.label),
              // The empty card's two tiles (2026-12-12): the camera, and the
              // upload sheet without the camera, as proof of address.
              onTakePhoto: () => _pick(slot.key,
                  camera: slot.capture == SupportingDocumentCapture.camera,
                  photo: true,
                  label: slot.label),
              onUpload: () =>
                  _pick(slot.key, allowCamera: false, label: slot.label),
              onRemove: () => _remove(slot.key),
              // A camera photo being saved, in place of the file.
              pending: pending == null
                  ? null
                  : PhotoSavingPreview(
                      photo: pending,
                      label: slot.label,
                      surface: context.myazaColors.background,
                      onRetry: () => _savePhoto(slot.key, pending),
                      onRetake: () => _pick(slot.key,
                          camera:
                              slot.capture == SupportingDocumentCapture.camera,
                          photo: true,
                          label: slot.label),
                    ),
              // Its bytes are known as the sample, so the upload names it
              // and sends nothing (config/sample_documents.dart).
              // Pinned above "Protected by" while this card is the open one
              // and asks for a file (user, 2026-12-12), as on RN and the web.
              sampleAction: StepFooter(
                  child: SampleDocumentAction(
                type: MediaType.supportingDocument,
                document: supportingSampleDocument(slot.key,
                    drawable: slot.capture == SupportingDocumentCapture.draw ||
                        slot.capture == SupportingDocumentCapture.drawOrUpload),
                disabled: _uploadingKey == slot.key || saving,
                onPick: (picked) => _upload(
                  slot.key,
                  PickedDocument(
                    bytes: picked.first.bytes,
                    mimeType: 'image/jpeg',
                    fileName: '${picked.first.sample.id}.jpg',
                    capture: UploadCapture.upload,
                  ),
                ),
              )),
            ),
          ),
        const SizedBox(height: UiSpacing.lg),
        // "Saving…" while a photo is saved behind its preview.
        PhotoSavingButton(
          saving: saving,
          label: context.verificationText(
              slot != null && !slot.required && !provided
                  ? 'common.skip'
                  : 'common.continue'),
          onPressed: blocked
              ? null
              : () => last
                  ? ref.read(kYCNotifierProvider.notifier).nextStep()
                  : _open(index + 1),
        ),
      ],
    );
  }
}
