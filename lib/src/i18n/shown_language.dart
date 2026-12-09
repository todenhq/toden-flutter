import 'language.dart';
import 'language_pack.dart';

// The language the flow was shown in, sent with the submission so the
// verification's result can say which language the person read
// (`metadata.device.flowLanguage`, user decision 2026-12-08). Mirrors the web
// SDK's i18n/shown-language.ts and the React Native SDK's shown-language.ts.

/// The flow's language as the screens showed it at submit: the configured or
/// picked `language` (`auto` reads the device's), matched to a supported one,
/// or English where its translations never arrived (the screens were English).
/// [deviceLocales] defaults to the device's languages, as the screens read them.
String shownLanguage(String? requested, {List<String>? deviceLocales}) {
  final code = resolveLanguage(requested, deviceLocales ?? deviceLanguageTags());
  return code != kFallbackLanguage && languagePack(code) != null
      ? code
      : kFallbackLanguage;
}
