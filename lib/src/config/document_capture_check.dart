import '../i18n/translate.dart';
import '../services/api_service.dart' show DocumentCaptureCheckResult;
import '../services/mrz_parser.dart' show MrzScan, mrzScanFromAccessKey;

// ─── Document capture check ───────────────────────────────────────────────────
//
// After a document side uploads, the server reads it with the SAME detectors it
// later decides the verification with: the whole document inside the frame
// (all four corners, on every side), a readable face on the printed photo
// (the front, and only when the workflow compares the selfie with that photo)
// and a readable barcode (the side that carries one, for documents whose
// details are read from a barcode). A miss is caught here, while the applicant
// is still holding the document, instead of as a decline once they have gone.
//
// It also reads the document's machine-readable zone for the country that
// issued it, and says when that is not the country the applicant picked.
//
// A NOTICE, NOT A GATE, WITH TWO EXCEPTIONS. A face or barcode detector can
// miss, so "Continue anyway" is offered past those. Not past a cut-off
// document (user decision 2026-11-21): the server only says so when the
// document clearly runs off the photo, and the verification then fails it
// (`document_cut_off`), so continuing would only spend the attempt. Nor past
// a document from another country (2026-11-27): the server only says so when
// the zone was read with every check digit valid, and the verification then
// declines it (`document_country_mismatch`). Anything the server could not
// answer (null, an error, a timeout) reads as no problem at all.
//
// Mirrored in the web and React Native SDKs: keep the copy word for word.
// Every line is a text (i18n/defaults_config.dart, under the web SDK's keys);
// each helper takes the flow's [TextFn] and reads English without one. The
// constants below are the English, kept for callers and tests.

const String kCaptureCheckTitle = 'Check your photos';
const String kCaptureCheckContinueAnyway = 'Continue anyway';
const String kCaptureCheckChangeCountry = 'Change country';

/// The country picker, on a document from another country. Replaced
/// [kCaptureCheckChangeCountry] on the card (2026-12-01), as in the web and
/// React Native SDKs; that constant stays for callers.
const String kCaptureCheckChooseCountry = 'Choose another country';

/// What the server found wrong on a side: a document issued in another
/// country than the one picked, or something it could not find.
enum CaptureProblemKind { wrongCountry, notComplete, blurry, noFace, noBarcode }

/// One finding: which side (`front` | `back`), and what was missing on it.
class CaptureProblem {
  final String side;
  final CaptureProblemKind kind;

  const CaptureProblem(this.side, this.kind);

  @override
  bool operator ==(Object other) =>
      other is CaptureProblem && other.side == side && other.kind == kind;

  @override
  int get hashCode => Object.hash(side, kind);

  @override
  String toString() => 'CaptureProblem($side, ${kind.name})';
}

/// Report order: the front before the back, since retaking the front starts
/// both sides over.
const List<String> _kSides = ['front', 'back'];

/// The problems to raise. A document from another country comes first, on
/// whichever side: no retake of the same document fixes it, so it outranks
/// everything a retake would. Then front before back and, on each side, a
/// document cut off at the frame (usually why the others failed, and one
/// retake fixes all three), then a missing face, then a missing barcode. Each
/// finding appears once, however many answers carried it.
List<CaptureProblem> captureCheckProblems(
  List<DocumentCaptureCheckResult?> results,
) {
  final answered = results.whereType<DocumentCaptureCheckResult>().toList();
  bool missing(String side, bool? Function(DocumentCaptureCheckResult) flag) =>
      // `== false` on purpose: `true` is fine, and `null` means "not
      // applicable" or "could not look". Neither may ask anyone to retake.
      answered.any((r) => r.side == side && flag(r) == false);

  return [
    for (final side in _kSides)
      if (missing(side, (r) => r.country))
        CaptureProblem(side, CaptureProblemKind.wrongCountry),
    for (final side in _kSides) ...[
      if (missing(side, (r) => r.complete))
        CaptureProblem(side, CaptureProblemKind.notComplete),
      // Too blurry to read: the verification would fail on it (2026-12-08).
      if (missing(side, (r) => r.sharp))
        CaptureProblem(side, CaptureProblemKind.blurry),
      if (missing(side, (r) => r.face))
        CaptureProblem(side, CaptureProblemKind.noFace),
      if (missing(side, (r) => r.barcode))
        CaptureProblem(side, CaptureProblemKind.noBarcode),
    ],
  ];
}

/// Whether the applicant may go on with the photos as they are. Never with a
/// cut-off or blurry document (it must be taken again) or one from another country (it
/// must be another document, or another country).
bool canContinueAnyway(List<CaptureProblem> problems) => !problems.any((p) =>
    p.kind == CaptureProblemKind.notComplete ||
    p.kind == CaptureProblemKind.blurry ||
    p.kind == CaptureProblemKind.wrongCountry);

/// Whether the document was issued in another country than the one picked.
bool isWrongCountry(List<CaptureProblem> problems) =>
    problems.any((p) => p.kind == CaptureProblemKind.wrongCountry);

/// The sides that need a retake, in report order, each once.
List<String> captureProblemSides(List<CaptureProblem> problems) => [
      for (final side in _kSides)
        if (problems.any((p) => p.side == side)) side,
    ];

/// What to tell the applicant. Each line names the cause and the fix.
/// [country] is the picked country's name (countryLabel), read only by
/// [CaptureProblemKind.wrongCountry].
String captureProblemMessage(
  CaptureProblemKind kind, {
  String country = '',
  TextFn t = defaultText,
}) =>
    switch (kind) {
      CaptureProblemKind.wrongCountry =>
        t('uploadDocument.check.wrongCountry', vars: {'country': country}),
      CaptureProblemKind.notComplete => t('uploadDocument.check.notComplete'),
      CaptureProblemKind.blurry => t('uploadDocument.check.blurry'),
      CaptureProblemKind.noFace => t('uploadDocument.check.noFace'),
      CaptureProblemKind.noBarcode => t('uploadDocument.check.noBarcode'),
    };

/// The retake button for [side]. An upload-only flow picked its photos rather
/// than taking them, so it says "Replace", as the review thumbnails do.
String captureRetakeLabel(
  String side, {
  required bool uploadOnly,
  TextFn t = defaultText,
}) {
  final back = side == 'back';
  return t(uploadOnly
      ? (back ? 'uploadDocument.replaceBack' : 'uploadDocument.replaceFront')
      : (back ? 'uploadDocument.retakeBack' : 'uploadDocument.retakeFront'));
}

/// The country the document names (ISO alpha-2), from the first answer that
/// said the document is from another country and named one. Null from an
/// older server, or when no answer named one.
String? detectedIssuingCountry(List<DocumentCaptureCheckResult?> results) {
  for (final r in results) {
    if (r != null && r.country == false && r.issuingCountry != null) {
      return r.issuingCountry;
    }
  }
  return null;
}

/// The holder's nationality (ISO alpha-2) from the first answer, on any side,
/// that named one, or null when none did: where it is not the document's own
/// country (a residence card held by a foreign national), the liveness voice
/// follows it (kyc-core docs/VOICE_GUIDANCE.md, "Who speaks", 2026-12-08).
/// Personal data: held only in the flow's state, never logged or sent.
String? holderNationality(List<DocumentCaptureCheckResult?> results) {
  for (final r in results) {
    final code = r?.nationality;
    if (code != null) return code;
  }
  return null;
}

/// The chip's access key the check read off the zone (Core 2026-12-01), as
/// the scan the chip step reads: from the first answer that carried a usable
/// one, usually the front's. Null from an older server, or when none did. A
/// [passport] reads as a TD3 zone, any other ID as TD1.
MrzScan? chipAccessScan(
  List<DocumentCaptureCheckResult?> results, {
  required bool passport,
  DateTime? now,
}) =>
    chipAccessRead(results, passport: passport, now: now)?.scan;

/// [chipAccessScan] with the side of the answer it came from (`front` /
/// `back`, or whatever an older server sent), so a retake of the other side
/// keeps it.
({MrzScan scan, String side})? chipAccessRead(
  List<DocumentCaptureCheckResult?> results, {
  required bool passport,
  DateTime? now,
}) {
  for (final r in results) {
    final access = r?.chipAccess;
    if (r == null || access == null) continue;
    final scan = mrzScanFromAccessKey(
      format: passport ? 'TD3' : 'TD1',
      documentNumber: access.documentNumber,
      dateOfBirth: access.dateOfBirth,
      dateOfExpiry: access.dateOfExpiry,
      now: now,
    );
    if (scan != null) return (scan: scan, side: r.side);
  }
  return null;
}

// ─── A document from another country: the card's words ───────────────────────
//
// Names the country the document is from when Core said (2026-12-01), so the
// applicant reads what happened rather than a rule, and is offered the one
// tap that fixes it. Country arguments are names (countryLabel), not codes.

/// How the card names the document: "passport", "driver's licence", or "ID".
String captureDocumentNoun(String? idTypeKey, {TextFn t = defaultText}) =>
    t(switch (idTypeKey) {
      'passport' => 'uploadDocument.check.doc.passport',
      'drivers-license' => 'uploadDocument.check.doc.driversLicence',
      _ => 'uploadDocument.check.doc.id',
    });

/// The card's title: the country the document is from, else the one it is not.
String wrongCountryTitle({
  required String doc,
  required String picked,
  String? detected,
  TextFn t = defaultText,
}) =>
    detected == null
        ? t('uploadDocument.check.issuedIn.unknownTitle',
            vars: {'picked': picked})
        : t('uploadDocument.check.issuedIn.title',
            vars: {'doc': doc, 'country': detected});

/// The line under the title.
String wrongCountrySubtitle(String picked, {TextFn t = defaultText}) =>
    t('uploadDocument.check.issuedIn.picked', vars: {'picked': picked});

/// What to do about it. [canSwitch]: "Switch to {detected}" is offered.
/// [canChangeCountry]: the flow lets the applicant pick another country.
String wrongCountryBody({
  required String doc,
  required String picked,
  String? detected,
  required bool canSwitch,
  required bool canChangeCountry,
  TextFn t = defaultText,
}) {
  if (detected != null && canSwitch) {
    return t('uploadDocument.check.issuedIn.switchBody',
        vars: {'country': detected, 'doc': doc});
  }
  if (detected != null && canChangeCountry) {
    return t('uploadDocument.check.issuedIn.notOffered',
        vars: {'country': detected, 'picked': picked});
  }
  if (canChangeCountry) {
    return t('uploadDocument.check.issuedIn.useOrChoose',
        vars: {'picked': picked});
  }
  return t('uploadDocument.check.issuedIn.useOnly', vars: {'picked': picked});
}

/// The one-tap switch.
String captureSwitchCountryLabel(String detected, {TextFn t = defaultText}) =>
    t('uploadDocument.check.switchCountry', vars: {'country': detected});

/// The comparison's caption over the picked country.
const String kCaptureCheckYouChose = 'You chose';

/// The comparison's caption over the country the document names.
String captureYourDocumentCaption(String doc, {TextFn t = defaultText}) =>
    t('uploadDocument.check.yourDoc', vars: {'doc': doc});

/// The reminder's button, left on the review when the sheet is put away.
const String kCaptureCheckSeeOptions = 'See options';

/// The retake, for a document from another country: a different document.
/// Short enough for a 320pt phone; the button's flag says which country.
String captureOtherDocumentLabel({
  required bool uploadOnly,
  TextFn t = defaultText,
}) =>
    t(uploadOnly
        ? 'uploadDocument.check.uploadFrom'
        : 'uploadDocument.check.scanFrom');
