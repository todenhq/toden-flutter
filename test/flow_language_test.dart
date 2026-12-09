import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/i18n/english_texts.dart';
import 'package:toden_flutter/src/i18n/language.dart';
import 'package:toden_flutter/src/i18n/languages.g.dart';
import 'package:toden_flutter/src/i18n/language_pack.dart';
import 'package:toden_flutter/src/i18n/translate.dart';

// The flow's language, against the same answer sheet as the web and React
// Native SDKs (test/language_vectors.json, written by scripts/i18n/generate.mjs).

void main() {
  final vectors =
      jsonDecode(File('test/language_vectors.json').readAsStringSync())
          as Map<String, dynamic>;

  group('resolveLanguage', () {
    for (final raw in vectors['cases'] as List<dynamic>) {
      final c = raw as Map<String, dynamic>;
      test('resolves $c', () {
        final device = (c['device'] as List<dynamic>).cast<String>();
        expect(
            resolveLanguage(c['requested'] as String?, device), c['expected']);
      });
    }

    test('matches every supported code to itself, in any case', () {
      for (final l in kSupportedLanguages) {
        expect(matchLanguage(l.code), l.code);
        expect(matchLanguage(l.code.toUpperCase()), l.code);
      }
    });

    test('knows the right-to-left languages', () {
      expect(['ar', 'he', 'fa'].every(isRightToLeft), isTrue);
      expect(isRightToLeft('en'), isFalse);
    });

    test('holds no pack for English, whose words are the defaults', () {
      expect(languagePack('en'), isNull);
    });
  });

  group('resolveText with a language pack', () {
    final english = kEnglishTexts['common.continue']!;
    final pack = {english: 'Continuer'};

    test('shows the SDK default in the language when the workflow set nothing',
        () {
      expect(resolveText('common.continue', language: 'fr', pack: pack),
          'Continuer');
    });

    test('prefers the workflow copy in that language over the pack', () {
      const texts = {
        'fr': {'common.continue': 'Suivant'},
      };
      expect(
          resolveText('common.continue',
              texts: texts, language: 'fr', pack: pack),
          'Suivant');
    });

    test('prefers the pack over English copy and older fields', () {
      const texts = {
        'en': {'common.continue': 'Next'},
      };
      expect(
        resolveText('common.continue',
            texts: texts, language: 'fr', pack: pack, legacy: 'Go on'),
        'Continuer',
      );
    });

    test('falls back to the English chain for a text the pack lacks', () {
      const texts = {
        'en': {'common.continue': 'Next'},
      };
      expect(
          resolveText('common.continue',
              texts: texts, language: 'fr', pack: const {}),
          'Next');
    });

    test('translates a fallback wording too, and ignores the pack in English',
        () {
      expect(
        resolveText('x.unknown',
            language: 'fr',
            fallback: 'Try again',
            pack: const {'Try again': 'Réessayer'}),
        'Réessayer',
      );
      expect(
          resolveText('common.continue', language: 'en', pack: pack), english);
      expect(createTextFn(null, 'fr', const {}, pack)('common.continue'),
          'Continuer');
    });
  });
}
