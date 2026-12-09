/// How a document's bytes came to be, sent with the upload as `capture`.
///
/// [camera]: a photo the SDK's own live camera took (cropped or re-encoded
/// after, it is still a camera photo). [upload]: a file the person picked (the
/// photo library, Files, a PDF). Only documents carry it; a selfie, recording
/// or signature never does. Mirrors the web and React Native SDKs.
enum UploadCapture {
  camera,
  upload;

  /// The value the upload form carries.
  String get wireValue => name;
}
