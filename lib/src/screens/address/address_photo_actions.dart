import 'package:flutter/foundation.dart';

import '../../config/upload_capture.dart';
import '../../i18n/translate.dart';
import '../../providers/verification_provider.dart';
import '../../services/api_service.dart';

// ─── The entrance photo ──────────────────────────────────────────────────────
//
// Upload a picked entrance photo and remember its local path so the review
// step can show it. Split from address_flow_controller.dart (200-line rule).

mixin AddressPhotoActions on ChangeNotifier {
  // ── Provided by the controller ─────────────────────────────────────────────
  VerificationApiService get api;
  VerificationNotifier get notifier;
  bool get alive;
  void setError(String? message);

  /// The flow's texts, in its language.
  TextFn get flowText;

  bool _uploading = false;
  bool get uploading => _uploading;

  /// The path is a display artefact and never serialised. [capture] says
  /// whether the SDK's camera took it or it was picked from the library.
  Future<void> uploadPhoto(
    Uint8List bytes,
    String mimeType,
    String previewPath, {
    required UploadCapture capture,
  }) async {
    setError(null);
    _uploading = true;
    notifyListeners();
    try {
      final mediaId = await api.upload(bytes, mimeType, MediaType.addressPhoto,
          capture: capture);
      if (!alive) return;
      notifier.setAddressPhoto(mediaId);
      notifier.setAddressPhotoPreview(previewPath);
    } catch (_) {
      if (!alive) return;
      setError(flowText('address.photo.error.upload'));
    } finally {
      if (alive) {
        _uploading = false;
        notifyListeners();
      }
    }
  }

  void removePhoto() {
    notifier.clearAddressPhoto();
    notifier.setAddressPhotoPreview(null);
  }
}
