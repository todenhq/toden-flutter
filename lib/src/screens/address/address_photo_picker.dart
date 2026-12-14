import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

import '../../config/address_collection.dart';
import '../../config/photo_mode.dart';
import '../../config/upload_capture.dart';
import '../../config/upload_limits.dart';
import '../../i18n/text_scope.dart';
import '../../i18n/translate.dart';
import '../../widgets/media_source_sheet.dart';
import '../photo_camera.dart';

// ─── Getting the entrance photo off the device ───────────────────────────────
//
// Camera or photo library only: the entrance photo is a PICTURE of a place, so
// there is no PDF or Files case. The camera is the SDK's own. Mirrors the RN
// SDK's address photo picker.

/// What came back from the picker: the bytes to upload, their type, and the
/// local path the review step renders as a preview.
class PickedAddressPhoto {
  final Uint8List bytes;
  final String mimeType;
  final String path;

  /// The SDK's own camera took it, or the person picked it from the library.
  final UploadCapture capture;

  const PickedAddressPhoto(this.bytes, this.mimeType, this.path, this.capture);
}

/// The result of asking for a photo: one of a pick, a refusal to explain, or
/// nothing at all (the applicant backed out, which is not an error).
class AddressPhotoPickResult {
  final PickedAddressPhoto? photo;
  final String? error;

  const AddressPhotoPickResult({this.photo, this.error});
}

String _mimeFor(String? name) => switch (name?.split('.').last.toLowerCase()) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };

/// Ask for an entrance photo: pick a source, then read and vet the file.
///
/// "Take a photo" is the SDK's own camera (screens/photo_camera.dart); its
/// Upload is the photo library, the sheet's other option.
Future<AddressPhotoPickResult> pickAddressPhoto(BuildContext context) async {
  final t = context.verificationText;
  final source = await showMediaSourceSheet(context, allowFiles: false);
  if (source == null) return const AddressPhotoPickResult();
  if (source == MediaSource.camera) {
    if (!context.mounted) return const AddressPhotoPickResult();
    final shot = await openPhotoCamera(
      context,
      title: context.verificationText(PhotoCopyKeys.entranceTitle),
      instruction: context.verificationText(PhotoCopyKeys.fitEntrance),
    );
    switch (shot.exit) {
      case PhotoCameraExit.cancelled:
        return const AddressPhotoPickResult();
      case PhotoCameraExit.photo:
        // The entrance photo is vetted as it was: the re-encoded photo.
        return _vet(await shot.prepare(), t, UploadCapture.camera);
      case PhotoCameraExit.upload:
        return _pickFromLibrary(t);
    }
  }
  return _pickFromLibrary(t);
}

Future<AddressPhotoPickResult> _pickFromLibrary(TextFn t) async {
  final XFile? picked;
  try {
    picked = await ImagePicker()
        .pickImage(source: ImageSource.gallery, imageQuality: 90);
  } catch (_) {
    return AddressPhotoPickResult(error: t('address.photo.error.read'));
  }
  if (picked == null) return const AddressPhotoPickResult();
  return _vet(picked, t, UploadCapture.upload);
}

/// Reads a picked or taken photo and checks it is one we take.
Future<AddressPhotoPickResult> _vet(
    XFile picked, TextFn t, UploadCapture capture) async {
  try {
    final bytes = await picked.readAsBytes();
    final mime = picked.mimeType ?? _mimeFor(picked.name);
    // The picker's media filter is advisory on some platforms, so what came
    // back is re-checked rather than trusted.
    if (!isAcceptedAddressPhotoMimeType(mime)) {
      return AddressPhotoPickResult(error: t('address.photo.error.type'));
    }
    if (bytes.length > kImageMaxBytes) {
      return AddressPhotoPickResult(error: t('address.photo.error.tooLarge'));
    }
    return AddressPhotoPickResult(
        photo: PickedAddressPhoto(bytes, mime, picked.path, capture));
  } catch (_) {
    return AddressPhotoPickResult(error: t('address.photo.error.read'));
  }
}
