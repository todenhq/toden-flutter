import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../i18n/text_scope.dart';

import '../config/theme.dart';
import '../providers/verification_provider.dart';
import '../providers/step_order.dart' show countrySelectOptions;
import '../config/id_country_suggestions.dart' show pinSuggestedRows;
import '../widgets/country_option_tile.dart';
import 'id_country_field.dart' show idCountrySuggestionsFor;
import '../widgets/country_region_picker.dart';
import '../utils/click_log.dart';
import '../utils/journey_client.dart' show recordCountryChoice;

// ─── Country select screen ────────────────────────────────────────────────────
//
// Shown when a workflow offers more than one country. ≤5 countries render as a
// flat tappable list; above that a searchable region-grouped picker
// (SEARCH_THRESHOLD = 5, matching the web SDK). Picking a country sets it as the
// effective country and advances — the ID list then reflects that country.

const int _kSearchThreshold = 5;

class CountrySelectScreen extends ConsumerWidget {
  const CountrySelectScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(verificationConfigProvider);
    final state = ref.watch(kYCNotifierProvider);
    final notifier = ref.read(kYCNotifierProvider.notifier);
    // Multi-region flows carry `countries`; the KYB applicant leg does not,
    // so it offers the org's GRANTED countries — see countrySelectOptions.
    final codes = countrySelectOptions(config, state);
    // Only an actual pick is marked. The country the app passed used to be,
    // and people took a marked row as answered (user decision 2026-12-08). It
    // is suggested instead, with the person's phone country, IP country and
    // device region (idCountrySuggestionsFor), on top.
    final selected = state.selectedCountry;
    final suggested = idCountrySuggestionsFor(config, state, codes);

    void pick(String code) {
      logChoice('country');
      recordCountryChoice(ref.read(kYCNotifierProvider).selectedCountry, code);
      notifier.setCountry(code);
      notifier.nextStep();
    }

    if (codes.length > _kSearchThreshold) {
      return CountryRegionPicker(
        codes: codes,
        selected: selected,
        suggested: suggested,
        onSelect: pick,
      );
    }

    final split = pinSuggestedRows(codes, suggested);
    // The step body is in fill mode (see VerificationBottomSheet.fillsViewport), so this
    // short list owns its scroll too — keeps it safe on small screens.
    return ListView(
      // The list runs to the PoweredBy footer, which owns the home-indicator
      // clearance for the whole sheet — so only the visual gap is needed here.
      padding: const EdgeInsets.only(bottom: UiSpacing.md),
      children: [
        // The suggestions first and tagged, the rest in the flow's order.
        for (final code in [...split.pinned, ...split.rest])
          Padding(
            padding: const EdgeInsets.only(bottom: UiSpacing.sm),
            child: CountryOptionTile(
              code: code,
              label: context.countryName(code),
              isSelected: selected?.toUpperCase() == code.toUpperCase(),
              badge: split.pinned.contains(code)
                  ? context.verificationText('selectDocument.country.suggested')
                  : null,
              onTap: () => pick(code),
            ),
          ),
      ],
    );
  }
}
