// ─── The registry region's answers ───────────────────────────────────────────
//
// For the countries that file companies per state or region
// (`GET /business/regions` lists them). Besides a listed region the applicant
// can answer "My state or region isn't listed" (the select's last option).
// That is the typed-in path: the full form, no register check, and the
// submission says `regionNotListed: true` instead of a `subdivisionCode`, so
// Core skips the register and lets the workflow's not-found rule decide. A
// listed region chosen afterwards clears it. The submission carries exactly
// one of the two, and neither where the country has no regions
// (VerifyBusiness.toJson).
//
// A federal register sits in the list beside the provinces (a code ending in
// `-FD`, Canada's "Canada Federal Companies"); the field names it under the
// select, since a federally incorporated company is in neither its province
// nor "not listed".
//
// Mirrors the web SDK's lib/business-region.ts and the RN SDK's
// config/businessRegion.ts. Change all three together.

import '../services/api_service.dart' show BusinessRegion;

/// The select's value for "My state or region isn't listed". Never a region
/// code (those are ISO 3166-2, `XX-YY`), and never sent.
const String kRegionNotListed = 'region-not-listed';

/// The federal register in the list, if it has one: the region whose code
/// ends in `-FD`.
BusinessRegion? federalRegion(List<BusinessRegion> regions) {
  for (final r in regions) {
    if (r.code.trim().toUpperCase().endsWith('-FD')) return r;
  }
  return null;
}

/// What the region select shows as chosen (null: nothing yet).
String? regionFieldValue(String? subdivisionCode, bool notListed) {
  if (notListed) return kRegionNotListed;
  final code = subdivisionCode ?? '';
  return code.isEmpty ? null : code;
}

/// Whether the region question is answered: no regions to ask about, a
/// listed region, or "isn't listed".
bool regionAnswered(
  List<BusinessRegion> regions,
  String? subdivisionCode,
  bool notListed,
) =>
    regions.isEmpty || notListed || (subdivisionCode ?? '').trim().isNotEmpty;
