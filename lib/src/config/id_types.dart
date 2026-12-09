import '../i18n/language_pack.dart' show regionsIn;
import '../i18n/translate.dart';
import 'country_names.g.dart';

// ─── Country names ───────────────────────────────────────────────────────────
//
// Countries are ISO-3166 alpha-2 strings, not a fixed enum — the SDK supports
// "Global Documents" (any ISO country can verify via Document Intelligence / NFC
// where the org is granted access). The full ISO name table lives in the
// generated `country_names.g.dart` (kCountryNames + kRegionByCode).

/// Human label for an ISO-2 country code in [language] (a supported flow
/// language code), falling back to the English name, then the upper-cased
/// code.
String countryLabel(String code, {String language = 'en'}) {
  final iso = code.toUpperCase();
  final translated = language == 'en' ? null : regionsIn(language)?[iso];
  return translated ?? kCountryNames[iso] ?? iso;
}

// ─── Scan sides ───────────────────────────────────────────────────────────────

enum ScanSides {
  frontOnly,
  frontAndBack;
}

/// Parses a server-sent scan-sides token (`front_and_back` / `frontAndBack` /
/// `front` / `front_only`) into a [ScanSides]. Returns null when unset/unknown
/// so the resolver can apply its own default.
ScanSides? parseScanSides(String? raw) {
  if (raw == null) return null;
  final v = raw.replaceAll('-', '_').toLowerCase();
  if (v == 'front_and_back' || v == 'frontandback' || v == 'both') {
    return ScanSides.frontAndBack;
  }
  if (v == 'front' || v == 'front_only' || v == 'frontonly') {
    return ScanSides.frontOnly;
  }
  return null;
}

// ─── ID type definition ───────────────────────────────────────────────────────
//
// A resolved definition for one (country, idType) pair. Curated entries below
// carry the exact truths for the gov-DB provider countries; for any other
// granted pair a definition is synthesized from the server config row (see
// [resolveIdTypeDefinition]). This mirrors the web SDK's `resolveIdTypeDefinition`
// — local curated wins, server row fills the gap.

class IdTypeConfig {
  /// Stable server key, e.g. `bvn`, `drivers-license`, `passport`.
  final String key;
  final String label;

  /// What the user actually types when it differs from the ID's name — e.g.
  /// Tax ID lookups are keyed off the person's NIN, so the input asks for a NIN.
  final String? inputLabel;

  /// The text keys of [label] and [inputLabel] when they are this SDK's own
  /// names for the document (a curated entry), so they read in the flow's
  /// language. Null for a name the server sent, which is shown as it is.
  final String? labelKey;
  final String? inputLabelKey;
  final bool requiresDocumentCapture;
  final ScanSides? scanSides;
  final int? digits;
  final RegExp? pattern;

  /// Whether this document carries an ICAO 9303 eMRTD chip (passports
  /// everywhere, plus curated chip cards like the Ghana Card and CI CNI). Drives
  /// whether the NFC chip step (Phase 2) is offered. Catalogue-driven, never a
  /// hardcoded country map.
  final bool supportsNfc;

  const IdTypeConfig({
    required this.key,
    required this.label,
    this.inputLabel,
    this.labelKey,
    this.inputLabelKey,
    required this.requiresDocumentCapture,
    this.scanSides,
    this.digits,
    this.pattern,
    this.supportsNfc = false,
  });

  /// The document's name in the flow's language.
  String labelIn(TextFn t) {
    if (labelKey != null) return t(labelKey!);
    // An ID named by its acronym alone ("NIN", "BVN"): English keeps the
    // acronym; another language shows the full name translated, acronym kept.
    final full = kShortDocumentNames[label.trim()];
    if (full != null) {
      final translated = t(kServerDocumentNameKeys[full]!);
      return translated == full ? label : translated;
    }
    // A name sent by Core reads through its key when it is one the SDK knows.
    final known = kServerDocumentNameKeys[label.trim()];
    return known == null ? label : t(known);
  }

  /// What the person types, in the flow's language (null when it is the
  /// document's own name).
  String? inputLabelIn(TextFn t) => inputLabel == null
      ? null
      : inputLabelKey == null
          ? inputLabel
          : t(inputLabelKey!);
}

/// IDs the SDK names by acronym alone, to their full name (a key below).
const Map<String, String> kShortDocumentNames = {
  'BVN': 'Bank Verification Number (BVN)',
  'NIN': 'National Identification Number (NIN)',
};

/// The full names Core's ID catalogue sends (kyc-core
/// lib/documents/catalog-curated.ts), by their English wording, to the key
/// that translates them. Any other name from Core shows as it came.
const Map<String, String> kServerDocumentNameKeys = {
  'Bank Verification Number (BVN)': 'document.name.bankVerificationNumber',
  'National Identification Number (NIN)':
      'document.name.nationalIdentificationNumber',
  'Tax Identification Number (Tax ID)': 'document.name.taxIdentificationNumber',
  'Voter ID (EPIC)': 'document.name.voterIdEpic',
  'PAN (Permanent Account Number)': 'document.name.permanentAccountNumber',
  // Both spellings: Core sent the US one before 2026-12-09, and the name made
  // up from the `drivers-license` key has no apostrophe.
  "Driver's Licence": 'document.name.driversLicense',
  "Driver's License": 'document.name.driversLicense',
  'Drivers Licence': 'document.name.driversLicense',
  'Drivers License': 'document.name.driversLicense',
};

// ─── Curated definitions (keyed by ISO-2 country) ─────────────────────────────

const Map<String, List<IdTypeConfig>> kCuratedIdTypes = {
  'NG': [
    IdTypeConfig(
      key: 'bvn',
      label: 'BVN',
      requiresDocumentCapture: false,
      digits: 11,
    ),
    IdTypeConfig(
      key: 'bvn-premium',
      label: 'BVN Premium',
      labelKey: 'document.name.bvnPremium',
      requiresDocumentCapture: false,
      digits: 11,
    ),
    IdTypeConfig(
      key: 'tax-id',
      label: 'Tax ID',
      labelKey: 'document.name.taxId',
      inputLabel: 'NIN',
      requiresDocumentCapture: false,
      digits: 11,
    ),
    IdTypeConfig(
      key: 'nin',
      label: 'NIN',
      requiresDocumentCapture: false,
      digits: 11,
    ),
    IdTypeConfig(
      key: 'vnin',
      label: 'vNIN',
      requiresDocumentCapture: false,
      digits: 16,
    ),
    // Both looked up by a Nigerian mobile number: the phone check, and the NIN
    // record found by the number. Two IDs, each billed on its own.
    IdTypeConfig(
      key: 'phone-number',
      label: 'Phone Number',
      labelKey: 'document.name.phoneNumber',
      inputLabel: 'Phone number',
      inputLabelKey: 'document.input.phoneNumber',
      requiresDocumentCapture: false,
    ),
    IdTypeConfig(
      key: 'nin-phone',
      label: 'NIN (phone number)',
      labelKey: 'document.name.ninPhoneNumber',
      inputLabel: 'Phone number',
      inputLabelKey: 'document.input.phoneNumber',
      requiresDocumentCapture: false,
    ),
    IdTypeConfig(
      key: 'nin-slip',
      label: 'NIN (Slip)',
      labelKey: 'document.name.ninSlip',
      requiresDocumentCapture: true,
      scanSides: ScanSides.frontOnly,
    ),
    IdTypeConfig(
      key: 'passport',
      label: 'International Passport',
      labelKey: 'document.name.internationalPassport',
      requiresDocumentCapture: true,
      scanSides: ScanSides.frontOnly,
      supportsNfc: true,
    ),
    IdTypeConfig(
      key: 'drivers-license',
      label: "Driver's Licence",
      labelKey: 'document.name.driversLicense',
      requiresDocumentCapture: true,
      scanSides: ScanSides.frontAndBack,
    ),
    IdTypeConfig(
      key: 'pvc',
      label: "Voter's Card",
      labelKey: 'document.name.votersCard',
      requiresDocumentCapture: true,
      scanSides: ScanSides.frontAndBack,
    ),
  ],
  'GH': [
    IdTypeConfig(
      key: 'ghana-card',
      label: 'Ghana Card',
      labelKey: 'document.name.ghanaCard',
      requiresDocumentCapture: true,
      scanSides: ScanSides.frontAndBack,
      supportsNfc: true,
    ),
    IdTypeConfig(
      key: 'voters',
      label: "Voter's Card",
      labelKey: 'document.name.votersCard',
      requiresDocumentCapture: true,
      scanSides: ScanSides.frontAndBack,
    ),
    IdTypeConfig(
      key: 'drivers-license',
      label: "Driver's Licence",
      labelKey: 'document.name.driversLicense',
      requiresDocumentCapture: true,
      scanSides: ScanSides.frontAndBack,
    ),
    IdTypeConfig(
      key: 'ssnit',
      label: 'SSNIT',
      requiresDocumentCapture: true,
      scanSides: ScanSides.frontOnly,
    ),
    IdTypeConfig(
      key: 'passport',
      label: 'Passport',
      labelKey: 'document.name.passport',
      requiresDocumentCapture: true,
      scanSides: ScanSides.frontOnly,
      supportsNfc: true,
    ),
  ],
  'KE': [
    IdTypeConfig(
      key: 'national-id',
      label: 'National ID',
      labelKey: 'document.name.nationalId',
      requiresDocumentCapture: true,
      scanSides: ScanSides.frontAndBack,
    ),
    IdTypeConfig(
      key: 'passport',
      label: 'Passport',
      labelKey: 'document.name.passport',
      requiresDocumentCapture: true,
      scanSides: ScanSides.frontOnly,
      supportsNfc: true,
    ),
  ],
  'ZA': [
    IdTypeConfig(
      key: 'national-id',
      label: 'National ID',
      labelKey: 'document.name.nationalId',
      requiresDocumentCapture: true,
      scanSides: ScanSides.frontAndBack,
    ),
  ],
  'CI': [
    IdTypeConfig(
      key: 'cni',
      label: 'CNI',
      requiresDocumentCapture: true,
      scanSides: ScanSides.frontAndBack,
      supportsNfc: true,
    ),
    IdTypeConfig(
      key: 'residence-card',
      label: 'Residence Card',
      labelKey: 'document.name.residenceCard',
      requiresDocumentCapture: true,
      scanSides: ScanSides.frontAndBack,
    ),
  ],
};

/// Back-compat alias for the old constant name.
const Map<String, List<IdTypeConfig>> kIdTypesByCountry = kCuratedIdTypes;

// ─── Lookups & resolution ─────────────────────────────────────────────────────

/// All curated [IdTypeConfig]s for the given ISO-2 [country] (empty when the
/// country has no curated entries — Global-Document countries resolve from the
/// server config instead).
List<IdTypeConfig> curatedIdTypesForCountry(String country) =>
    kCuratedIdTypes[country.toUpperCase()] ?? const [];

/// Curated definition for a (country, key) pair, or null when not curated.
IdTypeConfig? curatedIdType(String country, String key) {
  for (final c in curatedIdTypesForCountry(country)) {
    if (c.key == key) return c;
  }
  return null;
}

/// Title-cases a raw server ID key for a synthesized label, e.g.
/// `national-id` → `National Id`, `residence_permit` → `Residence Permit`.
String humanizeIdType(String key) {
  final words = key.replaceAll(RegExp(r'[-_]+'), ' ').trim().split(' ');
  return words
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');
}

/// Resolves the definition for a (country, key) pair: a curated entry wins;
/// otherwise a definition is synthesized from the server config row's metadata
/// (label / requiresDocumentCapture / scanSides / supportsNfc). Document capture
/// defaults on for synthesized types (the safe assumption for an unknown
/// document ID); the row's flags narrow it. Mirrors the web SDK resolver.
IdTypeConfig resolveIdTypeDefinition(
  String country,
  String key, {
  String? label,
  bool? requiresDocumentCapture,
  String? scanSides,
  bool? supportsNfc,
}) {
  final curated = curatedIdType(country, key);
  if (curated != null) return curated;

  final needsCapture = requiresDocumentCapture ?? true;
  return IdTypeConfig(
    key: key,
    label: (label != null && label.isNotEmpty) ? label : humanizeIdType(key),
    requiresDocumentCapture: needsCapture,
    scanSides: needsCapture
        ? (parseScanSides(scanSides) ?? ScanSides.frontOnly)
        : null,
    supportsNfc: supportsNfc ?? false,
  );
}
