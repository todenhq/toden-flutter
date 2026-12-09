import 'package:toden_flutter/src/i18n/language_pack.dart';

/// Holds a language pack in memory as if downloaded (i18n/language_pack.dart):
/// the packs are fetched from the server, so a test seeds the words it needs.
void holdTestPack(String code,
    {Map<String, String> texts = const {}, Map<String, String> regions = const {}}) {
  holdLanguagePackForTests(
      DownloadedPack(code: code, version: 'test', texts: texts, regions: regions));
}
