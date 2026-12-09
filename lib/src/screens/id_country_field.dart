import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/id_country_suggestions.dart';
import '../config/verification_config.dart';
import '../i18n/text_scope.dart';
import '../providers/verification_provider.dart';
import '../providers/verification_state.dart';
import '../widgets/country_summary_select.dart';
import '../utils/click_log.dart';
import '../utils/journey_client.dart' show recordCountryChoice;

// ─── The ID's country, on the ID-type step ────────────────────────────────────
//
// The country that issued the ID, at the top of the ID-type step: the
// `combined` layout (config/id_selection_layout.dart), in the summary row the
// Proof of Address step uses. Changing it swaps the ID list beneath, as the
// country step would have. Mirrors the web SDK's steps/IdCountryField.
//
// It used to open on the app's country, else the visitor's IP country, and
// people took that as answered: Nigerians in South Africa verified against
// South Africa. Now (user decisions 2026-12-08) it opens on a country only when
// the PERSON names it: the app's country, else their phone's
// ([idCountryPreselectFor]). The IP and the device region never fill it in;
// with only those it opens empty. Either way the likely countries
// ([idCountrySuggestionsFor]) are listed first in its sheet, each tagged
// "Suggested", the row itself looking as it always did. The opening pick is
// marked automatic (setCountryAuto) and is not recorded as the applicant's
// choice.

/// The countries suggested for the ID on this flow
/// (config/id_country_suggestions.dart), from what the flow already holds:
/// the app's country, the phone the person verified or the app passed, the IP
/// country and the device's region. Shared by the combined ID step and the
/// country step so both suggest the same.
List<String> idCountrySuggestionsFor(
  VerificationConfig config,
  VerificationState state,
  List<String> offered,
) =>
    idCountrySuggestions(
      offered: offered,
      appCountry: config.appCountry,
      phoneCountries: [
        phoneCountry(state.phoneNumber),
        phoneCountry(config.userData?.phoneNumber),
      ],
      geoCountry: state.serverConfig.geoCountry,
      localeRegions: deviceLocaleRegions(),
      primaryCountry: primaryCountryOf(config),
    );

/// The country the combined ID row opens on, or null to open empty: the app's
/// country, the person's phone country, else the workflow's primary country
/// (idCountryPreselect), never the IP or the device region alone.
String? idCountryPreselectFor(
  VerificationConfig config,
  VerificationState state,
  List<String> offered,
) =>
    idCountryPreselect(
      offered: offered,
      appCountry: config.appCountry,
      phoneCountries: [
        phoneCountry(state.phoneNumber),
        phoneCountry(config.userData?.phoneNumber),
      ],
      primaryCountry: primaryCountryOf(config),
    );

/// The workflow's primary country: the first in its list (starred in the
/// builder), else its own country.
String? primaryCountryOf(VerificationConfig config) {
  final countries = config.countries;
  return (countries != null && countries.isNotEmpty) ? countries.first.country : config.country;
}

/// A country the applicant chose for the ID, from the row or a suggestion.
void pickIdCountry(WidgetRef ref, String code) {
  final current = ref.read(kYCNotifierProvider).selectedCountry;
  if (code == current) return;
  logChoice('country');
  recordCountryChoice(current, code);
  ref.read(kYCNotifierProvider.notifier).setCountry(code);
}

class IdCountryField extends ConsumerWidget {
  /// ISO-2 codes on offer (upper case).
  final List<String> options;

  /// The likely countries ([idCountrySuggestionsFor]), listed first in the
  /// sheet.
  final List<String> suggestions;

  const IdCountryField({
    super.key,
    required this.options,
    required this.suggestions,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.verificationText;
    final state = ref.watch(kYCNotifierProvider);
    final preselect = state.selectedCountry == null
        ? idCountryPreselectFor(ref.read(verificationConfigProvider), state, options)
        : null;
    if (preselect != null) {
      // After the frame: a provider may not be written during build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (ref.read(kYCNotifierProvider).selectedCountry != null) return;
        ref.read(kYCNotifierProvider.notifier).setCountryAuto(preselect);
      });
    }
    return CountrySummarySelect(
      countries: options,
      value: state.selectedCountry?.toUpperCase(),
      label: t('selectDocument.country.label'),
      suggested: suggestions,
      onPick: (code) => pickIdCountry(ref, code),
      copy: CountrySummaryCopy(
        placeholder: t('selectDocument.country.placeholder'),
        change: t('selectDocument.country.change'),
        choose: t('selectDocument.country.choose'),
        search: t('selectDocument.country.search'),
        noMatches: t('selectDocument.country.noResults'),
        selected: t('selectDocument.country.selected'),
        yourLocation: t('selectDocument.country.yourLocation'),
        suggested: t('selectDocument.country.suggested'),
      ),
    );
  }
}
