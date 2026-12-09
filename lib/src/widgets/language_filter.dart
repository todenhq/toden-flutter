import '../i18n/languages.g.dart';

/// The languages whose native name, English name or code contains the query
/// (the code from its start). Mirrors the React Native SDK's
/// components/languageFilter.ts.
List<SupportedLanguage> filterLanguages(
    List<SupportedLanguage> languages, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return List.of(languages);
  return languages
      .where((l) =>
          l.native.toLowerCase().contains(q) ||
          l.english.toLowerCase().contains(q) ||
          l.code.toLowerCase().startsWith(q))
      .toList();
}

/// How the header names a language: its code in capitals ("EN", "PT-BR").
String languageBadge(String code) => code.toUpperCase();
