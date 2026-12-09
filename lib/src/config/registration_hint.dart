import '../i18n/translate.dart';
import 'business.dart';
import 'id_types.dart' show countryLabel;

// ─── Registration-number guidance ─────────────────────────────────────────────
//
// Country-aware guidance for the registration-number input. Nigeria's registry
// (CAC) prefixes every number by entity type — the provider rejects a number
// whose prefix is missing or separated from the digits — so NG gets explicit
// prefix guidance AND format validation. Other registries get a placeholder +
// tip only; no format is enforced outside Nigeria.
//
// Ported from the web SDK's `lib/registration-hint.ts` — keep the two in step
// (country examples/tips are registry-verified there).

class RegistrationHint {
  final String placeholder;

  /// Guidance rendered beneath the input (null = nothing to show).
  final String? tip;

  /// Format check for the typed value (null = only non-empty is required).
  final bool Function(String value)? isValidFormat;

  /// Inline error when [isValidFormat] fails.
  final String? formatError;

  const RegistrationHint({
    required this.placeholder,
    this.tip,
    this.isValidFormat,
    this.formatError,
  });
}

final _ngPrefixRe = RegExp(r'^(RC|BN|IT|LP|LLP)\d+$', caseSensitive: false);

/// Countries whose English name takes a definite article ("the United States").
const _theCountries = {
  'US', 'GB', 'AE', 'NL', 'PH', 'CZ', 'GM', 'BS', 'MV', 'CD', 'CF', 'DO', //
  'KM', 'MH', 'SB', 'CG',
};

/// The country's name in [language]; in English with "the" where the name
/// takes it. Other languages' names stand alone in the sentence.
String _countryName(String code, String language) {
  final name = countryLabel(code, language: language);
  return language == 'en' && _theCountries.contains(code.toUpperCase())
      ? 'the $name'
      : name;
}

const _countryExamples = {
  // Ghana's Office of the Registrar of Companies: CS (company), BN (business
  // name), PL (public company).
  'GH': 'CS043840225',
  'KE': 'PVT-JZUA6Z663',
  'ZA': '201133333323',
};

/// Text keys of the registry-confirmed per-country tips.
const _countryTips = {
  'GH': 'business.registration.tipGhana',
  'KE': 'business.registration.tipKenya',
  'ZA': 'business.registration.tipSouthAfrica',
};

/// The guidance for [country]'s registration number, in the flow's language
/// ([t], [language]; English by default).
RegistrationHint registrationNumberHint(
  String country,
  BusinessProduct product, {
  TextFn t = defaultText,
  String language = 'en',
}) {
  // TIN-keyed products keep their own placeholder/format (not a registry number).
  if (product.inputLabel == 'TIN') {
    return RegistrationHint(
      placeholder: product.placeholderIn(t),
      tip: t('business.registration.tipTin'),
    );
  }

  if (country == 'NG') {
    return RegistrationHint(
      placeholder: t('business.registration.placeholderNigeria'),
      tip: t('business.registration.tipNigeria'),
      isValidFormat: (value) => _ngPrefixRe.hasMatch(value.trim()),
      formatError: t('business.registration.errorNigeria'),
    );
  }

  final cc = country.toUpperCase();
  final example = _countryExamples[cc];
  final tipKey = _countryTips[cc];
  return RegistrationHint(
    placeholder: example != null
        ? t('business.registration.placeholderExample',
            vars: {'example': example})
        : t('business.registration.placeholderGeneric'),
    tip: tipKey != null
        ? t(tipKey)
        : t('business.registration.tipGeneric',
            vars: {'country': _countryName(country, language)}),
  );
}
