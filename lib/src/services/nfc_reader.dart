// ─── NFC chip reader (interface + types) ──────────────────────────────────────
//
// Pure interface + data types for reading an eMRTD chip — NO native dependency
// here, so the config/step/UI/payload code (and tests) depend only on this. The
// real reader (our own ICAO 9303 BAC/PACE stack from lib/src/nfc/, driven over
// flutter_nfc_kit) lives in nfc_reader_emrtd.dart; tests inject a fake via
// [nfcChipReaderOverride].

import '../i18n/translate.dart';
import '../nfc/emrtd_active_auth.dart';

/// The MRZ-derived Basic Access Control key needed to open a BAC chip session:
/// document number + date of birth + date of expiry (from the document's MRZ).
class NfcMrzKey {
  final String documentNumber;
  final DateTime dateOfBirth;
  final DateTime dateOfExpiry;

  const NfcMrzKey({
    required this.documentNumber,
    required this.dateOfBirth,
    required this.dateOfExpiry,
  });
}

/// What the SDK submits (base64). `chipAuth` is the client-reported session type
/// (`bac`/`pace`/`none`) — informational only; the server does the real passive
/// authentication and never trusts this flag.
class NfcChipData {
  final String dg1Base64;
  final String? sodBase64;

  /// Base64 DG2 — the chip's PORTRAIT — when it could be read. Best-effort like
  /// the SOD: it's the largest data group (a face image, kilobytes), so it's
  /// the most likely to drop if the document is lifted. The server authenticates
  /// it against the SOD's DG2 hash — a passive-auth-verified portrait is bound
  /// to the genuine chip, so (unlike a printed photo) it can be trusted for a
  /// face match. null ⇒ the chip check runs without it, exactly as before.
  final String? dg2Base64;

  /// Base64 DG7 / DG11 / DG12 — the OPTIONAL groups: the displayed signature
  /// image, and additional personal / document details. Read last and
  /// best-effort; the server hash-verifies each against the SOD exactly as it
  /// does DG2 and records what they said. None of them changes a verdict, and
  /// DG3/DG4 (fingerprints, iris) are never read at all — they are
  /// EAC-protected and reserved for government terminals.
  final String? dg7Base64;
  final String? dg11Base64;
  final String? dg12Base64;

  /// Base64 DG15 — the chip's ACTIVE-AUTHENTICATION public key — and its
  /// signature over the challenge the server issued, plus which challenge that
  /// was. Together they are the ANTI-CLONE proof: passive authentication says
  /// the issuing state signed this data, and only these say it is the chip they
  /// signed it onto. Verified SERVER-side against a SOD-bound DG15; a client
  /// that checked its own chip could be patched to say yes. All null on the
  /// many chips that support no Active Authentication at all.
  final String? dg15Base64;
  final String? aaSignatureBase64;
  final String? aaChallengeId;

  final String chipAuth;

  /// Why the session ended up on [chipAuth] — `used`, `notOffered`,
  /// `unsupportedVariant`, `failed` or `notAttempted`. Diagnostic: a chip
  /// reading over BAC because it offers no PACE is fine, one reading over BAC
  /// because our PACE broke is a bug, and the protocol alone cannot tell them
  /// apart.
  final String? paceOutcome;

  /// Free text for [paceOutcome] — the negotiated protocol, or the error.
  final String? paceDetail;

  /// Why EF.SOD couldn't be read, when it couldn't. Diagnostic only — never
  /// submitted. Without the SOD the server has nothing to run passive
  /// authentication against, so the result can only ever be `inconclusive`;
  /// keeping the reason lets the UI say so instead of silently downgrading.
  final String? sodError;

  const NfcChipData({
    required this.dg1Base64,
    this.sodBase64,
    this.dg2Base64,
    this.dg7Base64,
    this.dg11Base64,
    this.dg12Base64,
    this.dg15Base64,
    this.aaSignatureBase64,
    this.aaChallengeId,
    this.chipAuth = 'bac',
    this.sodError,
    this.paceOutcome,
    this.paceDetail,
  });

  /// True when the chip opened but its signed security object didn't come back.
  bool get missingSod => sodBase64 == null;
}

/// Typed chip-read failure. [code] is one of `unavailable` | `auth_failed`
/// (wrong MRZ key / BAC failed) | `tag_lost` | `read_failed` | `cancelled`.
class NfcReadException implements Exception {
  final String code;
  final String message;
  const NfcReadException(this.code, this.message);

  @override
  String toString() => 'NfcReadException($code): $message';
}

/// Where a chip read has got to.
///
/// iOS narrates these in the system NFC sheet (`setIosAlertMessage`), which is
/// why an iPhone shows the read progressing all the way down to the photo.
/// Android has NO system NFC UI at all — the OS shows nothing — so without
/// these the user watches a spinner with no idea whether the chip has even been
/// detected. Reporting the stages lets the SDK draw the same narration itself.
enum NfcReadStage {
  /// Session open, waiting for the user to actually present the chip. On
  /// Android this is where a read sits until the document touches the phone.
  waiting,

  /// The document is almost certainly already against the phone, but Android
  /// never handed the tag to our reader: its own dispatch consumed it first,
  /// and it does not re-deliver a tag that has stayed in the field.
  ///
  /// Only a physical lift-and-replace recovers, so this exists to SAY that.
  /// Before it, the read sat on the "hold still" instruction for the full poll
  /// timeout and then failed with `408 Polling tag timeout`, having asked the
  /// user to keep doing the one thing that could not work.
  repositionNeeded,

  /// Chip detected; opening the BAC session with the MRZ key.
  authenticating,

  /// Reading DG1 — the document's printed details.
  readingData,

  /// Reading EF.SOD — the signed security object. Kilobytes, so this is the
  /// long one, and the step users tend to abandon by lifting the document.
  readingSecurity,

  /// Reading DG2 — the chip's portrait.
  readingPhoto,

  /// Everything that could be read has been.
  done,
}

extension NfcReadStageLabel on NfcReadStage {
  /// Short label for the step list, in English. Deliberately the same wording
  /// the iOS sheet uses, so the two platforms narrate the read identically.
  String get label => labelIn(defaultText);

  /// [label] in the flow's language.
  String labelIn(TextFn t) => t(switch (this) {
        NfcReadStage.waiting => 'nfc.waiting',
        NfcReadStage.repositionNeeded => 'nfc.stage.reposition',
        NfcReadStage.authenticating => 'nfc.stage.unlocking',
        NfcReadStage.readingData => 'nfc.stage.readingData',
        NfcReadStage.readingSecurity => 'nfc.stage.readingSecurity',
        NfcReadStage.readingPhoto => 'nfc.stage.readingPhoto',
        NfcReadStage.done => 'nfc.stage.done',
      });

  /// One line on what the phone is actually doing, in English. A chip read is
  /// invisible (no shutter, no preview), so the detail is what stops a pause
  /// reading as a failure and prompting the user to lift the document.
  String get detail => detailIn(defaultText);

  /// [detail] in the flow's language. The reposition line says WHAT to do, not
  /// what went wrong: nothing has failed from the user's point of view, and
  /// "error" there would be both alarming and untrue.
  String detailIn(TextFn t) => t(switch (this) {
        NfcReadStage.waiting => 'nfc.stage.waiting.detail',
        NfcReadStage.repositionNeeded => 'nfc.stage.reposition.detail',
        NfcReadStage.authenticating => 'nfc.stage.unlocking.detail',
        NfcReadStage.readingData => 'nfc.stage.readingData.detail',
        NfcReadStage.readingSecurity => 'nfc.stage.readingSecurity.detail',
        NfcReadStage.readingPhoto => 'nfc.stage.readingPhoto.detail',
        NfcReadStage.done => 'nfc.stage.done.detail',
      });

  /// Position in the read, 0..1 — drives the sheet's progress bar.
  double get progress => switch (this) {
        NfcReadStage.waiting => 0,
        // Still waiting for the chip, so no progress has been made: moving the
        // bar here would imply the read had started.
        NfcReadStage.repositionNeeded => 0,
        NfcReadStage.authenticating => 0.15,
        NfcReadStage.readingData => 0.35,
        NfcReadStage.readingSecurity => 0.6,
        NfcReadStage.readingPhoto => 0.85,
        NfcReadStage.done => 1,
      };
}

/// The document a chip read is of, as the iOS sheet names it.
enum ChipDocument { passport, card }

/// The line shown on iOS's system NFC sheet while a stage runs.
///
/// The sheet is iOS's own and COVERS the app during the read: its look is
/// fixed, so its words are the only narration an iOS user gets. Terse (the
/// sheet truncates), the long transfers say to keep holding, because lifting
/// during them is how the security file and the photo get lost, and each line
/// carries how far the read is, so a person holding still can see it move
/// (redesign 2026-12-02). A percentage rather than a bar of symbols:
/// VoiceOver reads it as words. Mirrors the React Native SDK's
/// emrtd/stages.ts `nfcSheetMessage`.
String nfcSheetMessage(
  NfcReadStage stage, [
  ChipDocument document = ChipDocument.passport,
  TextFn t = defaultText,
]) {
  String withProgress(String key) =>
      '${t(key)}\n${t('nfc.sheet.progress', vars: {
            'percent': (stage.progress * 100).round(),
          })}';
  return switch (stage) {
    NfcReadStage.waiting => nfcSheetWaitingMessage(document, t),
    NfcReadStage.repositionNeeded => t('nfc.sheet.reposition'),
    NfcReadStage.authenticating => withProgress('nfc.sheet.unlocking'),
    NfcReadStage.readingData => withProgress('nfc.sheet.readingData'),
    NfcReadStage.readingSecurity => withProgress('nfc.sheet.readingSecurity'),
    NfcReadStage.readingPhoto => withProgress('nfc.sheet.readingPhoto'),
    NfcReadStage.done => t(kNfcSheetDoneKey),
  };
}

/// The sheet's opening line: which document, and where the phone goes.
String nfcSheetWaitingMessage([
  ChipDocument document = ChipDocument.passport,
  TextFn t = defaultText,
]) =>
    t(document == ChipDocument.card
        ? 'nfc.sheet.waiting.card'
        : 'nfc.sheet.waiting.passport');

/// The sheet's line when the security file needs a second try: the read is
/// nearly there, and lifting now forfeits it. English; the key is
/// [kNfcSheetFinishingKey].
const String kNfcSheetFinishing =
    'Almost done. Keep your document against your phone to finish';

/// The key of [kNfcSheetFinishing].
const String kNfcSheetFinishingKey = 'nfc.sheet.finishing';

/// The sheet's closing line on a read that worked: the in-app tick's words.
/// English; the key is [kNfcSheetDoneKey].
const String kNfcSheetDone = 'Chip read';

/// The key of [kNfcSheetDone].
const String kNfcSheetDoneKey = 'nfc.sheet.done';

/// One of the sheet's fixed English lines ([kNfcSheetDone],
/// [kNfcSheetFinishing]) in the flow's language.
String nfcSheetLine(String english, TextFn t) => switch (english) {
      kNfcSheetDone => t(kNfcSheetDoneKey),
      kNfcSheetFinishing => t(kNfcSheetFinishingKey),
      _ => english,
    };

abstract class NfcChipReader {
  /// Whether the device has an enabled NFC radio. False ⇒ the step auto-skips.
  Future<bool> isAvailable();

  /// Opens a BAC session with [key] and reads DG1 (+ EF.SOD when present).
  /// Throws [NfcReadException] on failure.
  ///
  /// [onStage] reports progress as the read moves through the chip's data
  /// groups — the SDK's own substitute for the system sheet Android doesn't
  /// have. Called on the calling isolate; safe to drive setState from.
  Future<NfcChipData> read(
    NfcMrzKey key, {
    String iosAlertMessage,

    /// Which document the iOS sheet names ("passport" or "ID card").
    ChipDocument document,

    /// The flow's texts, for the iOS sheet's lines.
    TextFn text,
    void Function(NfcReadStage stage)? onStage,

    /// The Active-Authentication challenge issued by the SERVER. Absent ⇒ the
    /// anti-clone step is skipped and the read is exactly what it was before —
    /// the capability null-degrades rather than failing.
    AaChallenge? aaChallenge,
  });
}

/// Test/override hook — when set, `createNfcChipReader()` (in
/// nfc_reader_emrtd.dart) returns this instead of the real chip reader. Lets
/// unit tests exercise the step without an NFC radio.
NfcChipReader? nfcChipReaderOverride;
