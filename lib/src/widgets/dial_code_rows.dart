import '../config/regions.dart' show groupCountriesByRegion, pinGeoRow;

// ─── What the country sheet lists, as data ───────────────────────────────────
//
// Extracted from dial_code_picker.dart (200-line rule) so the ListView only
// renders: the pinned geo row and the optional REGION grouping decide here,
// and a unit test reads the result without pumping a sheet. Grouping is what
// the address-scope country control asks for (user decision 2026-09-06): its
// sheet reads like the web's region menu and the country-select step — a
// continent header, then its countries A–Z — rather than one 240-row
// alphabet. Mirrors the RN SDK's dialCodeRows.ts.

/// One country in the sheet: ISO-2, display name, and the dialling code
/// without its '+' (empty on the plain country picker).
typedef DialCodeEntry = ({String iso, String name, String dial});

sealed class DialCodeItem {
  const DialCodeItem();
}

/// A country row; [pinned] marks a row lifted above the list: the visitor's
/// own ("Your location"), the current answer when [selectedPin] ("Selected"),
/// or a likely country when [suggestedPin] ("Suggested").
final class DialCodeRowItem extends DialCodeItem {
  final DialCodeEntry entry;
  final bool pinned;
  final bool selectedPin;
  final bool suggestedPin;
  const DialCodeRowItem(this.entry,
      {this.pinned = false, this.selectedPin = false, this.suggestedPin = false});
}

/// A region label above the rows that follow it.
final class DialCodeHeaderItem extends DialCodeItem {
  final String region;
  const DialCodeHeaderItem(this.region);
}

/// The sheet's items over the ALREADY-FILTERED entries: where they appear to
/// be first (lifted out of the alphabet, still subject to the search), then
/// the rest — flat in the given order, or under region headers when [grouped].
///
/// [pinSelected], the country summary row's sheet (CountrySummarySelect),
/// lifts the current answer above the visitor's own as well, tagged
/// "Selected", so neither is a hunt through two hundred rows. Mirrors the
/// web SDK's CountrySummarySelect pins.
///
/// [suggested], the ID's likely countries (config/id_country_suggestions.dart;
/// user decision 2026-12-08), come first of all, in their order, each tagged
/// "Suggested"; none is listed twice.
List<DialCodeItem> buildDialCodeItems(
  List<DialCodeEntry> visible,
  String? geoCountry, {
  required bool grouped,
  String? pinSelected,
  String language = 'en',
  List<String> suggested = const [],
}) {
  final byCode = {for (final e in visible) e.iso.toUpperCase(): e};
  final firsts = <DialCodeEntry>[
    for (final code in suggested.map((c) => c.toUpperCase()).toSet())
      if (byCode[code] != null) byCode[code]!,
  ];
  final chosen = pinGeoRow(
      [for (final e in visible) if (!firsts.contains(e)) e], pinSelected, (e) => e.iso);
  final current = chosen.pinned;
  final geoCode = geoCountry?.trim().toUpperCase();
  final split = pinGeoRow(
    chosen.rest,
    current != null && current.iso.toUpperCase() == geoCode ? null : geoCountry,
    (e) => e.iso,
  );
  final geo = split.pinned;
  final items = <DialCodeItem>[
    for (final e in firsts) DialCodeRowItem(e, pinned: true, suggestedPin: true),
    if (current != null) DialCodeRowItem(current, pinned: true, selectedPin: true),
    if (geo != null) DialCodeRowItem(geo, pinned: true),
  ];
  if (!grouped) {
    items.addAll([for (final e in split.rest) DialCodeRowItem(e)]);
    return items;
  }
  final byIso = {for (final e in split.rest) e.iso.toUpperCase(): e};
  final groups = groupCountriesByRegion(
    [for (final e in split.rest) e.iso],
    language: language,
  );
  for (final group in groups) {
    items.add(DialCodeHeaderItem(group.region));
    for (final c in group.countries) {
      final entry = byIso[c.code];
      if (entry != null) items.add(DialCodeRowItem(entry));
    }
  }
  return items;
}

