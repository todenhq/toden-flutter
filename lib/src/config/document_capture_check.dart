import '../services/api_service.dart' show DocumentCaptureCheckResult;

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

const String kCaptureCheckTitle = 'Check your photos';
const String kCaptureCheckContinueAnyway = 'Continue anyway';
const String kCaptureCheckChangeCountry = 'Change country';

/// What the server found wrong on a side: a document issued in another
/// country than the one picked, or something it could not find.
enum CaptureProblemKind { wrongCountry, notComplete, noFace, noBarcode }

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
      if (missing(side, (r) => r.face))
        CaptureProblem(side, CaptureProblemKind.noFace),
      if (missing(side, (r) => r.barcode))
        CaptureProblem(side, CaptureProblemKind.noBarcode),
    ],
  ];
}

/// Whether the applicant may go on with the photos as they are. Never with a
/// cut-off document (it must be taken again) or one from another country (it
/// must be another document, or another country).
bool canContinueAnyway(List<CaptureProblem> problems) => !problems.any((p) =>
    p.kind == CaptureProblemKind.notComplete ||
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
String captureProblemMessage(CaptureProblemKind kind, {String country = ''}) =>
    switch (kind) {
      CaptureProblemKind.wrongCountry =>
        "This document isn't from $country. Use a document issued in "
            '$country, or change the country you picked.',
      CaptureProblemKind.notComplete =>
        "We couldn't see the whole of your ID. Retake it with all four "
            'corners inside the frame and a little space around the edges.',
      CaptureProblemKind.noFace =>
        "We couldn't see the face in the photo on the front of your ID. "
            'Retake it in good light, with the ID out of any plastic cover and '
            'no glare over the photo.',
      CaptureProblemKind.noBarcode =>
        "We couldn't read the barcode on the back of your ID. Retake it with "
            'the ID out of any plastic cover, flat, filling the frame and with '
            'no glare over the barcode.',
    };

/// The retake button for [side]. An upload-only flow picked its photos rather
/// than taking them, so it says "Replace", as the review thumbnails do.
String captureRetakeLabel(String side, {required bool uploadOnly}) =>
    '${uploadOnly ? 'Replace' : 'Retake'} ${side == 'back' ? 'back' : 'front'}';
