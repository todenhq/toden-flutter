import '../i18n/translate.dart';
import '../services/document_framing_gate.dart';

// ─── Capture hint copy ────────────────────────────────────────────────────────
//
// One instruction per rejection reason. Deliberately imperative and specific:
// the previous single message ("Align your ID within the frame") told the user
// nothing about WHICH way to move, and the commonest failure — holding the
// document too close — is the one people can't guess, because the instinct on
// "it isn't reading" is to move nearer still.
//
// Copy is document-agnostic. [label] is the ID's own name so the same strings
// serve a passport, a card or a licence without special-casing any of them.

/// The text key for each hint. `{document}` is the ID's name.
const Map<DocumentHint, String> kDocumentHintKeys = {
  DocumentHint.searching: 'uploadDocument.hint.searching',
  DocumentHint.moreLight: 'uploadDocument.hint.tooDark',
  // Fixed, and the liveness says the same (liveness/camera_colour.dart).
  DocumentHint.noColour: 'general.camera.noColour',
  // "your", not "a": an article chosen by letter misreads labels said as
  // letters or acronyms ("an SSNIT", "a NIN").
  DocumentHint.wrongDocument: 'uploadDocument.hint.wrongDocument',
  DocumentHint.showMrz: 'uploadDocument.hint.includeCodeStrip',
  DocumentHint.moveCloser: 'uploadDocument.hint.moveCloser',
  // The one users don't reach for on their own.
  DocumentHint.moveBack: 'uploadDocument.hint.moveBackFit',
  DocumentHint.centre: 'uploadDocument.hint.centreDocument',
  DocumentHint.placeInFrame: 'uploadDocument.hint.placeDocument',
  DocumentHint.fitCorners: 'uploadDocument.hint.fitCorners',
  DocumentHint.spaceAround: 'uploadDocument.hint.spaceAround',
  DocumentHint.showBack: 'uploadDocument.hint.turnOver',
  DocumentHint.holdStill: 'uploadDocument.hint.holdStill',
  DocumentHint.captured: 'uploadDocument.hint.gotIt',
};

/// The instruction for [hint], in the flow's language ([t]; English by
/// default). [label] is the document's name, already in that language.
String documentHintText(
  DocumentHint hint, {
  required String label,
  TextFn t = defaultText,
}) =>
    t(kDocumentHintKeys[hint]!, vars: {'document': label});

/// True when the hint is asking the user to change something, so the UI can
/// give it more weight than the neutral prompts.
bool documentHintIsAction(DocumentHint hint) =>
    hint == DocumentHint.moreLight ||
    hint == DocumentHint.noColour ||
    hint == DocumentHint.wrongDocument ||
    hint == DocumentHint.showMrz ||
    hint == DocumentHint.moveCloser ||
    hint == DocumentHint.moveBack ||
    hint == DocumentHint.centre ||
    hint == DocumentHint.placeInFrame ||
    hint == DocumentHint.fitCorners ||
    hint == DocumentHint.spaceAround ||
    hint == DocumentHint.showBack;
