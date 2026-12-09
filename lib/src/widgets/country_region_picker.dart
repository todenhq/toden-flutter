import 'package:flutter/material.dart';

import '../config/id_country_suggestions.dart' show pinSuggestedRows;
import '../config/id_types.dart' show countryLabel;
import '../config/regions.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'country_option_tile.dart';
import 'ui_input.dart';
import 'icons/icons.dart';

// ─── Country region picker ────────────────────────────────────────────────────
//
// Searchable, region-grouped country list — used by the country-select step
// when a workflow offers more than 5 countries (below that it's a flat list).
// Mirrors the web SDK's CountryRegionPicker: a pinned search box over a
// scrollable list grouped by continent (Africa first, "Other" last, A→Z within).
//
// LAYOUT: the search box is pinned and the list takes ALL remaining height via
// [Expanded] — the web SDK's `flex-1 min-h-0`. That needs a bounded height,
// which the step body supplies through `VerificationBottomSheet.fillsViewport`. Don't
// render this inside a scroll view: the list would get an unbounded height and
// the Expanded would throw.

class CountryRegionPicker extends StatefulWidget {
  /// ISO-2 codes to offer.
  final List<String> codes;

  /// Currently selected code (highlighted), if any.
  final String? selected;

  /// Called with the picked ISO-2 code.
  final void Function(String code) onSelect;

  /// The likely countries for the ID (config/id_country_suggestions.dart):
  /// lifted out of their continents to the very top and tagged "Suggested",
  /// so the countries most likely to be the person's are the first thing they
  /// see rather than something to scroll for. None is picked for them.
  final List<String> suggested;

  const CountryRegionPicker({
    super.key,
    required this.codes,
    required this.selected,
    required this.onSelect,
    this.suggested = const [],
  });

  @override
  State<CountryRegionPicker> createState() => _CountryRegionPickerState();
}

class _CountryRegionPickerState extends State<CountryRegionPicker> {
  String _query = '';

  /// The shown name, the English one (typed in a translated flow), or the
  /// code.
  bool _matches(String code, String q, String language) =>
      countryLabel(code, language: language).toLowerCase().contains(q) ||
      countryLabel(code).toLowerCase().contains(q) ||
      code.toLowerCase().contains(q);

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final q = _query.trim().toLowerCase();
    final t = context.verificationText;
    final language = context.flowLanguage;

    // Filter first, THEN pin: the geo row stays subject to the search, so
    // typing narrows to what was asked for rather than keeping a row that
    // does not match it.
    final visible = [
      for (final code in widget.codes)
        if (q.isEmpty || _matches(code, q, language)) code.toUpperCase(),
    ];
    final split = pinSuggestedRows(visible, widget.suggested);
    final pinned = split.pinned;
    final groups = groupCountriesByRegion(split.rest, language: language);
    final empty = groups.isEmpty && pinned.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiInput(
          hint: t('selectDocument.country.search'),
          prefix: UiIcon(UiIcons.search, size: 18, color: colors.textSecondary),
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: UiSpacing.md),
        Expanded(
          child: empty
              ? Center(
                  child: Text(t('general.countryPicker.noMatches'),
                      style: text.bodyMedium),
                )
              : ListView(
                  // The list runs to the PoweredBy footer, which owns the
                  // home-indicator clearance for the whole sheet — so only the
                  // visual gap is needed here.
                  padding: const EdgeInsets.only(bottom: UiSpacing.md),
                  children: [
                    for (final code in pinned)
                      Padding(
                        padding:
                            const EdgeInsets.only(bottom: UiSpacing.sm),
                        child: CountryOptionTile(
                          code: code,
                          label: countryLabel(code, language: language),
                          isSelected:
                              widget.selected?.toUpperCase() == code,
                          badge: t('selectDocument.country.suggested'),
                          onTap: () => widget.onSelect(code),
                        ),
                      ),
                    for (final g in groups) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          UiSpacing.xs,
                          UiSpacing.sm,
                          UiSpacing.xs,
                          UiSpacing.sm,
                        ),
                        child: Text(
                          regionLabel(g.region, t).toUpperCase(),
                          style: text.bodySmall.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                      for (final c in g.countries)
                        Padding(
                          padding:
                              const EdgeInsets.only(bottom: UiSpacing.sm),
                          child: CountryOptionTile(
                            code: c.code,
                            label: c.name,
                            isSelected:
                                widget.selected?.toUpperCase() == c.code,
                            onTap: () => widget.onSelect(c.code),
                          ),
                        ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}
