import 'dart:ui' show PlatformDispatcher;

import 'package:phone_numbers_parser/phone_numbers_parser.dart';

// ─── The countries suggested for the ID ───────────────────────────────────────
//
// On a flow that offers several countries (user decision 2026-12-08). A mirror
// of the web SDK's lib/id-country-suggestions.ts and the React Native SDK's;
// the three run the shared vectors in test/id_country_suggestions_vectors.json.
//
// The ID's country used to open already picked: the app's country, else the
// visitor's IP country. People took it as answered. Nigerians in South Africa
// got South Africa and verified a Nigerian ID against it. So nothing is picked
// for them now: the likely countries are OFFERED, side by side, and the person
// taps the one on their ID.
//
// The signals, in the order they are offered, the ones about WHO the person is
// before the ones about WHERE they are:
//  1. the country the app passed (`country` on a multi-country flow);
//  2. the country of a phone number the person gave or the app passed;
//  3. the workflow's primary country (first in its list, starred in the
//     builder): the business's own word on who its users are (2026-12-08);
//  4. the visitor's IP country;
//  5. the device's region setting.
// Only countries the flow offers, each once, at most
// [kMaxIdCountrySuggestions].
// Signals that disagree are the point: a Nigerian number on a South African
// connection shows both.

/// How many countries are suggested at most: past three it is a list, not a
/// suggestion.
const int kMaxIdCountrySuggestions = 3;

final RegExp _iso2 = RegExp(r'^[A-Z]{2}$');

/// PURE. The countries to suggest, in the order to show them; upper-case ISO-2.
List<String> idCountrySuggestions({
  required List<String> offered,
  String? appCountry,
  List<String?> phoneCountries = const [],
  String? geoCountry,
  List<String?> localeRegions = const [],
  String? primaryCountry,
}) {
  final on = {for (final code in offered) code.trim().toUpperCase()};
  final picked = <String>[];
  void add(String? raw) {
    final code = raw?.trim().toUpperCase();
    if (code == null || !_iso2.hasMatch(code) || !on.contains(code)) return;
    if (picked.contains(code) || picked.length >= kMaxIdCountrySuggestions) return;
    picked.add(code);
  }

  add(appCountry);
  phoneCountries.forEach(add);
  add(primaryCountry);
  add(geoCountry);
  localeRegions.forEach(add);
  return picked;
}

/// PURE. The country the ID row opens on, or null to open empty (user
/// decision 2026-12-08). Only the person or the business may fill it in: the
/// country the app passed, else the country of a phone number they gave, else
/// the workflow's primary country. The IP country and the device region only suggest: they say where the person
/// is, not where their ID is from, which is the mistake that started this.
String? idCountryPreselect({
  required List<String> offered,
  String? appCountry,
  List<String?> phoneCountries = const [],
  String? primaryCountry,
}) {
  final on = {for (final code in offered) code.trim().toUpperCase()};
  for (final raw in [appCountry, ...phoneCountries, primaryCountry]) {
    final code = raw?.trim().toUpperCase();
    if (code != null && _iso2.hasMatch(code) && on.contains(code)) return code;
  }
  return null;
}

/// PURE. The country of an international phone number (+234…), or null.
String? phoneCountry(String? phone) {
  final trimmed = phone?.trim();
  if (trimmed == null || !trimmed.startsWith('+')) return null;
  try {
    return PhoneNumber.parse(trimmed).isoCode.name.toUpperCase();
  } catch (_) {
    return null;
  }
}

/// The regions of the device's locales (en_NG → NG), best first.
List<String> deviceLocaleRegions() => [
      for (final locale in PlatformDispatcher.instance.locales)
        if (locale.countryCode != null && _iso2.hasMatch(locale.countryCode!.toUpperCase()))
          locale.countryCode!.toUpperCase(),
    ];

/// PURE. The suggested countries lifted out of [visible], in the order they
/// are suggested, and the rest in their own order. A suggestion the search
/// (or the flow) has left out is not pinned, so typing still narrows to what
/// was asked.
({List<String> pinned, List<String> rest}) pinSuggestedRows(
  List<String> visible,
  List<String> suggested,
) {
  final byCode = {for (final code in visible) code.toUpperCase(): code};
  final pinned = [
    for (final code in suggested)
      if (byCode[code.toUpperCase()] != null) byCode[code.toUpperCase()]!,
  ];
  return (pinned: pinned, rest: [for (final code in visible) if (!pinned.contains(code)) code]);
}
