// ─── Upload refusals the SDK words itself ────────────────────────────────────
//
// The server refuses some uploads with a `code` beside its English sentence.
// For these the SDK shows its own wording, in the flow's language, where the
// person picked the file.

/// A PDF that needs a password to open: 400 `{ error, code }` from the upload.
const String kPdfPasswordProtected = 'pdf_password_protected';

/// Refusal code to the key of the sentence the SDK shows for it.
const Map<String, String> kUploadRefusalTextKeys = {
  kPdfPasswordProtected: 'general.error.pdfPasswordProtected',
};

/// The refusal code a response body carries in `code`, when the SDK has its
/// own words for it; null for any other body. Pure, so it is testable
/// without a network.
String? uploadRefusalCode(Map<String, dynamic> data) {
  final code = data['code'];
  return code is String && kUploadRefusalTextKeys.containsKey(code)
      ? code
      : null;
}
