import 'business_variants.dart';
import 'customisable_texts.dart';
import 'english_texts.dart';

// ─── Custom texts ─────────────────────────────────────────────────────────────
//
// A port of the web SDK's i18n/translate.ts, with the same semantics, so a
// workflow's custom copy reads the same on every SDK. The KEY is the contract
// (test/customisable_texts_vectors.json); the wording of each default is this
// SDK's own, so a workflow that sets nothing sees exactly what it always saw.

/// The language every workflow falls back to, and the one the defaults are in.
const String kBaseTextLanguage = 'en';

/// A workflow's custom copy: language (BCP-47) to key to text.
typedef WorkflowTexts = Map<String, Map<String, String>>;

/// Values for `{name}` placeholders.
typedef TextVars = Map<String, Object?>;

/// Looks a text up by key. [legacy] is an older dedicated config field that
/// already held this text (e.g. `consent.title`): it wins over English custom
/// copy and the default, but another language's own text still wins there.
/// [fallback] is the wording for a key this SDK has no default for (a variant
/// the workflow cannot change, which still takes the legacy value).
typedef TextFn = String Function(
  String key, {
  TextVars? vars,
  String? legacy,
  String? fallback,
});

final RegExp _placeholder = RegExp(r'\{([a-zA-Z][a-zA-Z0-9]*)\}');
final RegExp _spaces = RegExp(r'[ \t]{2,}');

/// Fills `{name}` placeholders. A named value that is null becomes '' so no
/// brace leaks to the screen; a name not passed at all stays visible.
String fillPlaceholders(String template, [TextVars vars = const {}]) =>
    template.replaceAllMapped(_placeholder, (m) {
      final name = m.group(1)!;
      if (!vars.containsKey(name)) return m.group(0)!;
      final value = vars[name];
      return value == null ? '' : '$value';
    });

String? _usable(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

/// The text for [key]. In English: the [legacy] field, else the workflow's
/// English copy, else this SDK's default. In another [language] the
/// workflow's copy in that language comes first, then the default's
/// translation from the language [pack]; only then the English chain, so a
/// text nobody translated yet still reads. Workflow copy counts only for a
/// customisable key; a blank value counts as unset. Runs of spaces collapse
/// and the ends are trimmed.
String resolveText(
  String key, {
  WorkflowTexts? texts,
  String? language,
  TextVars? vars,
  String? legacy,
  String? fallback,
  Map<String, String>? pack,
}) {
  final lang = language ?? kBaseTextLanguage;
  // A scoped business variant takes the org's words for the text it stands
  // in for (i18n/business_variants.dart); otherwise only a customisable key
  // reads them.
  final base = businessVariantBase(key);
  final source = kCustomisableTextKeys.contains(key)
      ? key
      : base != null && kCustomisableTextKeys.contains(base)
          ? base
          : null;
  String? pick(String l) => source == null ? null : _usable(texts?[l]?[source]);
  final foreign = lang != kBaseTextLanguage;
  final english = kEnglishTexts[key] ?? fallback;
  final own = foreign ? pick(lang) : null;
  final translated =
      foreign && english != null ? _usable(pack?[english]) : null;
  final template = own ??
      translated ??
      _usable(legacy) ??
      pick(kBaseTextLanguage) ??
      english ??
      key;
  return fillPlaceholders(template, vars ?? const {})
      .replaceAll(_spaces, ' ')
      .trim();
}

/// A [TextFn] bound to one workflow's texts, language, fixed variables and
/// language pack.
TextFn createTextFn(
  WorkflowTexts? texts,
  String? language, [
  TextVars baseVars = const {},
  Map<String, String>? pack,
]) =>
    (key, {vars, legacy, fallback}) => resolveText(
          key,
          texts: texts,
          language: language,
          legacy: legacy,
          fallback: fallback,
          pack: pack,
          vars: {...baseVars, ...?vars},
        );

/// The defaults only, for code that runs with no workflow in reach. A
/// function (not a closure) so it can be a constant default argument.
String defaultTextFn(String key,
        {TextVars? vars, String? legacy, String? fallback}) =>
    resolveText(key, vars: vars, legacy: legacy, fallback: fallback);

/// [defaultTextFn], as a [TextFn] value.
const TextFn defaultText = defaultTextFn;

/// Reads a `texts` block off a config payload defensively: anything that is
/// not a map of maps of strings is dropped, never thrown on.
WorkflowTexts? parseWorkflowTexts(Object? raw) {
  if (raw is! Map) return null;
  final out = <String, Map<String, String>>{};
  raw.forEach((lang, entries) {
    if (lang is! String || entries is! Map) return;
    final inner = <String, String>{};
    entries.forEach((k, v) {
      if (k is String && v is String) inner[k] = v;
    });
    out[lang] = inner;
  });
  return out;
}
