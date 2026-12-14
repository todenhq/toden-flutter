import 'document_specimen.dart' show SpecimenInput;
import 'document_specimen_parts.dart';

// Ghana's own card in the capture guide: the ECOWAS identity card, laid out as
// the real card is (user, 2026-12-12: "make that document template look like
// it"). Front: a light header with the round ECOWAS mark at the left, the
// card's name in the middle over "REPUBLIC OF GHANA", the flag at the right; the
// chip, a faint second photo and a small gold square down the left; the fields
// in the middle; the photo on the RIGHT; a serial number under it. Back: serial,
// chip and contactless mark, flag; notices, the ID number, the signature box and
// the issuer's lines; the ECOWAS mark and an eagle; three machine-readable lines.
//
// Still a drawing in the house style: flat shapes, the drawn person, grey bars
// for every value, the SPECIMEN machine lines. No crest, no security print.
// The Flutter mirror of the web SDK's lib/ghana-card-specimen.ts and the React
// Native SDK's lib/ghanaCardSpecimen.ts: change a layout in all three.

const int _width = 1000;
const int _inset = 44;
const String _cream = '#FBF1CF';
const String _haze = '#EEEFD9';
const String _sage = '#DCE6D8';
const String _green = '#2F6B45';
const String _gold = '#D9A93A';

/// Cream at the top fading to a soft green-grey, in three flat steps, with fine
/// wavy print.
String _background(int height) {
  final waves = [230, 290, 350, 410, 470]
      .where((y) => y < height - 60)
      .map((y) => 'M6 ${y}q31 -12 62 0${'t62 0' * 15}')
      .join();
  return '<path d="M6 46A40 40 0 0 1 46 6H954A40 40 0 0 1 994 46V200H6Z" fill="$_cream" fill-opacity="0.9"/>'
      '<rect x="6" y="200" width="988" height="160" fill="$_haze" fill-opacity="0.9"/>'
      '<path d="M6 360H994V${height - 46}A40 40 0 0 1 954 ${height - 6}H46A40 40 0 0 1 6 ${height - 46}Z" fill="$_sage" fill-opacity="0.9"/>'
      '<path d="$waves" fill="none" stroke="$_green" stroke-width="2" stroke-opacity="0.12"/>';
}

/// The round ECOWAS mark, as plain rings: no one's real emblem.
String ecowasMark(num cx, num cy, num r) =>
    '<circle cx="$cx" cy="$cy" r="$r" fill="#FFFFFF" stroke="$_green" stroke-width="5"/>'
    '<circle cx="$cx" cy="$cy" r="${r * 0.66}" fill="none" stroke="$_gold" stroke-width="4"/>'
    '<circle cx="$cx" cy="$cy" r="${r * 0.3}" fill="$_green"/>';

/// Ghana's flag at the top right: red, gold and green bands, a black star.
const String _flag =
    '<rect x="830" y="36" width="120" height="27" fill="#CE1126"/><rect x="830" y="63" width="120" height="27" fill="#FCD116"/><rect x="830" y="90" width="120" height="26" fill="#006B3F"/>'
    '<path d="M890.0 63.0L893.1 71.8L902.4 72.0L894.9 77.6L897.6 86.5L890.0 81.2L882.4 86.5L885.1 77.6L877.6 72.0L886.9 71.8Z" fill="$specimenInk"/>'
    '<rect x="830" y="36" width="120" height="80" rx="4" fill="none" stroke="$specimenInk" stroke-width="3"/>';

/// An eagle as a plain pale silhouette, wings raised.
const String _eagle =
    '<circle cx="850" cy="264" r="12" fill="$_green" fill-opacity="0.35"/><path d="M860 258L878 264L860 272Z" fill="$_green" fill-opacity="0.35"/>'
    '<path d="M850 278C838 278 832 286 830 294L780 260C784 292 800 316 828 324L818 360H882L872 324C900 316 916 292 920 260L870 294C868 286 862 278 850 278Z" fill="$_green" fill-opacity="0.35"/>';

/// The contactless mark beside the chip: three arcs.
const String _contactless =
    '<path d="M552 64A22 22 0 0 1 552 96M566 54A36 36 0 0 1 566 106M580 44A50 50 0 0 1 580 116" fill="none" stroke="$specimenInk" stroke-width="5" stroke-linecap="round"/>';

/// The fields as the card stacks them: surname, first names, previous names,
/// nationality with sex, date of birth with height, the personal ID number,
/// the document number with the place of issue, then the two dates.
const List<List<(num, num)>> _fields = [
  [(100, 300)],
  [(120, 360)],
  [(130, 240)],
  [(110, 170), (50, 40)],
  [(120, 200), (60, 70)],
  [(150, 300)],
  [(130, 160), (120, 180)],
  [(120, 150), (110, 150)],
];

String ghanaCardFront(SpecimenInput i, int height) {
  const title = 'ECOWAS IDENTITY CARD';
  const country = 'REPUBLIC OF GHANA';
  return [
    _background(height),
    ecowasMark(100, 84, 44),
    specimenLabel(title, _width / 2, 74, fitSize(title, 600, 40, tracking: 2),
        font: i.sans, weight: 800, tracking: 2, anchor: 'middle'),
    specimenPrintLine(340, 90, 320, height: 10, pale: true),
    specimenLabel(
        country, _width / 2, 140, fitSize(country, 480, 30, tracking: 3),
        font: i.sans, weight: 800, tracking: 3, anchor: 'middle'),
    _flag,
    '<rect x="$_inset" y="156" width="${_width - _inset * 2}" height="4" rx="2" fill="$specimenInk" fill-opacity="0.18"/>',
    specimenChip(56, 196),
    '<g opacity="0.4">${specimenPortrait(66, 298, 84, 104, i.accent, 'gcg')}</g>',
    '<rect x="78" y="${height - 104}" width="40" height="40" rx="6" fill="#E9C46A" stroke="$specimenInk" stroke-width="3"/>',
    fieldRows(196, 180, _fields, step: 52),
    specimenPortrait(
        640, 180, _width - _inset - 640, height - 264, i.accent, 'gcp'),
    specimenPrintLine(_width - _inset - 150, height - 62, 150, height: 12),
  ].join();
}

String ghanaCardBack(SpecimenInput i, int height) {
  const lines = [
    'I<<<000000000<0<<<<<<<<<<<<<<<',
    '0000000<0000000<<<<<<<<<<<<<<0',
    'SPECIMEN<<SAMPLE<<<<<<<<<<<<<<',
  ];
  return [
    _background(height),
    specimenPrintLine(_inset, 50, 160, height: 12),
    specimenChip(420, 40),
    _contactless,
    _flag,
    specimenPrintLine(_inset, 150, 560, height: 10, pale: true),
    specimenPrintLine(_inset, 172, 500, height: 10, pale: true),
    specimenPrintLine(_inset, 194, 380, height: 10, pale: true),
    specimenPrintLine(_inset, 222, 280),
    '<rect x="$_inset" y="252" width="360" height="110" rx="12" fill="#FFFFFF" fill-opacity="0.6" stroke="$specimenInk" stroke-width="3"/>',
    specimenSignature(_inset + 46, 272, 1.1),
    specimenPrintLine(_inset, 378, 330, height: 10, pale: true),
    specimenPrintLine(_inset, 398, 240, height: 10, pale: true),
    ecowasMark(560, 300, 60),
    _eagle,
    '<rect x="24" y="${height - 196}" width="952" height="178" rx="20" fill="#FFFFFF" fill-opacity="0.7"/>',
    specimenMrz(
        _inset, height - 150, lines, _width - _inset * 2, 36, 56, i.mono),
  ].join();
}
