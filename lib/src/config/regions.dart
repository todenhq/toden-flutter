import '../i18n/translate.dart';
import 'country_names.g.dart';
import 'id_types.dart' show countryLabel;

// ─── Region grouping ──────────────────────────────────────────────────────────
//
// Groups ISO-2 country codes into continents for the searchable country-select
// picker (used once a workflow offers more than ~5 countries). A direct port of
// the web SDK's lib/regions.ts `groupCountriesByRegion`: Africa first, "Other"
// last, names A→Z within each region. Region membership + names come from the
// generated `country_names.g.dart` (kRegionByCode + kCountryNames).

const List<String> kRegionOrder = [
  'Africa',
  'Europe',
  'Americas',
  'Middle East',
  'Asia & Pacific',
  'Other',
];

/// The text key for each region's header (the web SDK's keys).
const Map<String, String> kRegionTextKeys = {
  'Africa': 'selectDocument.region.africa',
  'Europe': 'selectDocument.region.europe',
  'Americas': 'selectDocument.region.americas',
  'Middle East': 'selectDocument.region.middleEast',
  'Asia & Pacific': 'selectDocument.region.asiaPacific',
  'Other': 'selectDocument.region.other',
};

/// A region's header in the flow's language. [region] is one of
/// [kRegionOrder], the English name that groups the countries.
String regionLabel(String region, TextFn t) {
  final key = kRegionTextKeys[region];
  return key == null ? region : t(key);
}

/// One country in the picker: its ISO-2 code + display name.
class CountryOption {
  final String code;
  final String name;
  const CountryOption(this.code, this.name);
}

/// A region header + its countries (already sorted A→Z).
class RegionGroup {
  final String region;
  final List<CountryOption> countries;
  const RegionGroup(this.region, this.countries);
}

/// Groups [codes] by region (Africa first, "Other" last), names A→Z within,
/// each name in [language] (a flow language code; English by default).
List<RegionGroup> groupCountriesByRegion(
  List<String> codes, {
  String language = 'en',
}) {
  final buckets = <String, List<CountryOption>>{};
  for (final raw in codes) {
    final code = raw.toUpperCase();
    final region = kRegionByCode[code] ?? 'Other';
    (buckets[region] ??= [])
        .add(CountryOption(code, countryLabel(code, language: language)));
  }
  final groups = <RegionGroup>[];
  for (final region in kRegionOrder) {
    final list = buckets[region];
    if (list == null) continue;
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    groups.add(RegionGroup(region, list));
  }
  return groups;
}

/// Lift the visitor's IP country out of its region (or the alphabet) to the
/// top of a picker, so the one country most likely to be theirs is the first
/// thing they see rather than something to scroll for.
///
/// Takes the ALREADY-FILTERED list: the pin stays subject to the search, so
/// typing narrows to what was asked for rather than keeping a row that does
/// not match it. Generic over the row shape because the country-select step
/// pins bare ISO codes and the dial-code sheet pins its entry records; one
/// rule, two callers. Mirrors the web SDK's CountryRegionPicker +
/// PhoneNumberInput and the RN SDK's `pinGeoRow`.
({T? pinned, List<T> rest}) pinGeoRow<T>(
  List<T> visible,
  String? geoCountry,
  String Function(T item) codeOf,
) {
  final geo = geoCountry?.trim().toUpperCase();
  if (geo == null || geo.isEmpty) return (pinned: null, rest: List.of(visible));
  T? hit;
  for (final item in visible) {
    if (codeOf(item).toUpperCase() == geo) {
      hit = item;
      break;
    }
  }
  if (hit == null) return (pinned: null, rest: List.of(visible));
  return (
    pinned: hit,
    rest: [
      for (final item in visible)
        if (item != hit) item
    ],
  );
}
