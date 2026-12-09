import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/i18n/english_texts.dart';

// i18n/sources.json (repo root) is what gets translated. If this SDK's English
// changed without re-extracting, the new wording would never be translated.
// Fix: pnpm i18n:extract (then pnpm i18n:translate and pnpm i18n:generate).

void main() {
  // The public repo carries this package alone; the sources live at the
  // monorepo root, whose own CI runs this.
  final file = File('../../i18n/sources.json');
  test('translation sources hold exactly this SDK\'s current English',
      skip: file.existsSync() ? null : 'outside the monorepo', () {
    final sources =
        (jsonDecode(file.readAsStringSync()) as Map<String, dynamic>);
    final inSources = <String, String>{};
    sources.forEach((english, keys) {
      for (final k in (keys as List<dynamic>).cast<String>()) {
        if (k.startsWith('flutter:')) {
          inSources[k.substring('flutter:'.length)] = english;
        }
      }
    });
    final shown = {
      for (final e in kEnglishTexts.entries)
        if (e.value.trim().isNotEmpty) e.key: e.value,
    };
    expect(inSources, shown);
  });
}
