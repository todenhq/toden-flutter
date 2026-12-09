import 'dart:ui' show PlatformDispatcher;

import 'languages.g.dart';

// The flow's language. A port of the web SDK's i18n/language.ts with the same
// answers (both are tested against test/language_vectors.json).

/// The language used when nothing else is asked for or nothing matches.
const String kFallbackLanguage = 'en';

/// Asks for the person's own language, read from their device.
const String kAutoLanguage = 'auto';

final Map<String, String> _codes = {
  for (final l in kSupportedLanguages) l.code.toLowerCase(): l.code,
};
final Map<String, String> _aliases = {
  for (final e in kLanguageAliases.entries) e.key.toLowerCase(): e.value,
};
final Set<String> _rtl = {
  for (final l in kSupportedLanguages)
    if (l.rtl) l.code,
};

final RegExp _numericRegion = RegExp(r'^\d{3}$');

/// The supported language a locale tag names, or null. Tries the whole tag,
/// then language plus script (zh-Hant), then language plus region (pt-BR),
/// then the language alone (pt-PT reads as pt), each also against the aliases.
String? matchLanguage(String? tag) {
  final parts = (tag ?? '')
      .trim()
      .replaceAll('_', '-')
      .split('-')
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return null;
  final language = parts.first;
  final rest = parts.skip(1);
  final script = rest.where((p) => p.length == 4).firstOrNull;
  final region = rest
      .where((p) => p.length == 2 || _numericRegion.hasMatch(p))
      .firstOrNull;
  final candidates = [
    parts.join('-'),
    if (script != null) '$language-$script',
    if (region != null) '$language-$region',
    language,
  ];
  for (final candidate in candidates) {
    final key = candidate.toLowerCase();
    final found = _codes[key] ?? _aliases[key];
    if (found != null) return found;
  }
  return null;
}

/// The language to show the flow in. Nothing asked for keeps English, as every
/// flow did before languages existed. `auto` takes the first of the person's
/// own languages the flow supports. A code the flow does not support also
/// falls back to the person's languages, then English.
String resolveLanguage(String? requested, List<String> deviceLocales) {
  final asked = requested?.trim();
  if (asked == null || asked.isEmpty) return kFallbackLanguage;
  if (asked.toLowerCase() != kAutoLanguage) {
    final match = matchLanguage(asked);
    if (match != null) return match;
  }
  for (final locale in deviceLocales) {
    final match = matchLanguage(locale);
    if (match != null) return match;
  }
  return kFallbackLanguage;
}

/// Whether the language is written right to left.
bool isRightToLeft(String code) => _rtl.contains(code);

/// The device's languages, most preferred first.
List<String> deviceLanguageTags() {
  try {
    return PlatformDispatcher.instance.locales
        .map((l) => l.toLanguageTag())
        .toList();
  } catch (_) {
    return const [];
  }
}
