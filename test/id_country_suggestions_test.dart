import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/id_country_suggestions.dart';
import 'package:toden_flutter/src/widgets/dial_code_rows.dart';

// ─── The shared vectors (test/id_country_suggestions_vectors.json) ───────────
//
// The ID's country is suggested, never picked for the person (user decision
// 2026-12-08: Nigerians in South Africa kept the South Africa it opened on).
// The web and RN mirrors run the same file. The second group pins this SDK's
// screens to the rule.

Map<String, dynamic> _vectors() => jsonDecode(
      File('test/id_country_suggestions_vectors.json').readAsStringSync(),
    ) as Map<String, dynamic>;

List<String?> _list(dynamic v) => v == null ? const [] : (v as List).cast<String?>();

String read(String rel) => File('lib/src/$rel').readAsStringSync();

void main() {
  final data = _vectors();

  group('idCountrySuggestions (shared vectors)', () {
    for (final raw in data['suggestions'] as List) {
      final v = raw as Map<String, dynamic>;
      final input = v['input'] as Map<String, dynamic>;
      test(v['name'] as String, () {
        expect(
          idCountrySuggestions(
            offered: (input['offered'] as List).cast<String>(),
            appCountry: input['appCountry'] as String?,
            phoneCountries: _list(input['phoneCountries']),
            geoCountry: input['geoCountry'] as String?,
            localeRegions: _list(input['localeRegions']),
            primaryCountry: input['primaryCountry'] as String?,
          ),
          (v['expect'] as List).cast<String>(),
        );
      });
    }
    for (final raw in data['preselect'] as List) {
      final v = raw as Map<String, dynamic>;
      final input = v['input'] as Map<String, dynamic>;
      test('opens on: ${v['name']}', () {
        expect(
          idCountryPreselect(
            offered: (input['offered'] as List).cast<String>(),
            appCountry: input['appCountry'] as String?,
            phoneCountries: _list(input['phoneCountries']),
            primaryCountry: input['primaryCountry'] as String?,
          ),
          v['expect'],
        );
      });
    }
    for (final raw in data['phones'] as List) {
      final v = raw as Map<String, dynamic>;
      test('reads the country of ${jsonEncode(v['phone'])}', () {
        expect(phoneCountry(v['phone'] as String?), v['expect']);
      });
    }
  });

  group('the country sheet', () {
    DialCodeEntry e(String iso) => (iso: iso, name: iso, dial: '');
    List<String> order(List<DialCodeItem> items) =>
        [for (final i in items) if (i is DialCodeRowItem) i.entry.iso];
    final entries = [e('GH'), e('KE'), e('NG'), e('ZA')];

    test('lists the suggestions first, in their order, then the answer held, then the rest', () {
      final items = buildDialCodeItems(entries, null,
          grouped: false, pinSelected: 'GH', suggested: ['ZA', 'NG']);
      expect(order(items), ['ZA', 'NG', 'GH', 'KE']);
      final first = items.first as DialCodeRowItem;
      expect(first.suggestedPin, isTrue);
    });

    test('does not list a held answer twice when it was suggested', () {
      final items = buildDialCodeItems(entries, null,
          grouped: false, pinSelected: 'NG', suggested: ['NG']);
      expect(order(items), ['NG', 'GH', 'KE', 'ZA']);
      expect(items.whereType<DialCodeRowItem>().where((i) => i.selectedPin), isEmpty);
    });
  });

  group('pinning the suggestions in a list', () {
    test('lifts them out in the order suggested and keeps the rest in theirs', () {
      final split = pinSuggestedRows(['GH', 'KE', 'NG', 'ZA'], ['ZA', 'NG']);
      expect(split.pinned, ['ZA', 'NG']);
      expect(split.rest, ['GH', 'KE']);
    });

    test('does not pin a suggestion the search left out', () {
      final split = pinSuggestedRows(['NG'], ['ZA', 'NG']);
      expect(split.pinned, ['NG']);
      expect(split.rest, isEmpty);
    });
  });

  group('nothing is picked for the person', () {
    test("the combined ID step opens on the person's country or none, its sheet listing the suggestions first", () {
      final field = read('screens/id_country_field.dart');
      // Filled in only from the person (the app's country or their phone).
      expect(field, contains('idCountryPreselectFor(ref.read(verificationConfigProvider), state, options)'));
      expect(field, contains('setCountryAuto(preselect)'));
      expect(field, contains('value: state.selectedCountry?.toUpperCase(),'));
      expect(field, contains('suggested: suggestions,'));
      expect(read('widgets/country_summary_select.dart'), contains('suggested: suggested,'));
      final screen = read('screens/id_type_screen.dart');
      expect(screen, matches(RegExp(r"if \(countryHere && state\.selectedCountry == null\) \{[\s\S]*?selectDocument\.country\.suggestedHint")));
    });

    test("the country step marks no row until a pick, the app's country included", () {
      final screen = read('screens/country_select_screen.dart');
      expect(screen, contains('final selected = state.selectedCountry;'));
      expect(screen, isNot(contains('config.appCountry')));
      expect(screen, contains('idCountrySuggestionsFor(config, state, codes)'));
    });
  });
}
