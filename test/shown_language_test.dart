// The language the flow was shown in, sent with the submission (user decision 2026-12-08).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/i18n/language_pack.dart';
import 'package:toden_flutter/src/i18n/shown_language.dart';

import 'helpers/language_packs.dart';

void main() {
  const device = ['fr-FR', 'en-GB'];

  setUp(resetLanguagePacksForTests);
  tearDown(resetLanguagePacksForTests);

  group('the language the flow was shown in', () {
    test('is the picked or configured language once its translations are in', () {
      holdTestPack('pt-BR', texts: const {'Hello': 'Olá'});
      expect(shownLanguage('pt-BR', deviceLocales: device), 'pt-BR');
    });

    test('reads the device for auto', () {
      holdTestPack('fr', texts: const {'Hello': 'Bonjour'});
      expect(shownLanguage('auto', deviceLocales: device), 'fr');
    });

    test('is English where the translations never arrived, because the screens were English', () {
      expect(shownLanguage('fr', deviceLocales: device), 'en');
      expect(shownLanguage(null, deviceLocales: device), 'en');
    });

    test('travels with every submission in metadata.device', () {
      // The individual, business and applicant submissions all build their
      // device block through _collectDeviceMetadata.
      final source = File('lib/src/providers/verification_provider.dart').readAsStringSync();
      expect(source, contains('final flowLanguage = shownLanguage(_config.language);'));
      expect(source, contains("'flowLanguage': flowLanguage,"));
      expect(source, contains("return {'flowLanguage': flowLanguage};"));
      // Each kept in a local first, so the signed capture can be added once
      // the request says which files it carries (_signRequest).
      expect(
          RegExp(r'(?:deviceMetadata|businessDevice|applicantDevice) =\s+(?:withSilentCaptureDevice\()?await _collectDeviceMetadata\(')
              .allMatches(source)
              .length,
          3);
    });
  });
}
