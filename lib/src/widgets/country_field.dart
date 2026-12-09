import 'package:flutter/material.dart';

import '../i18n/text_scope.dart';
import '../config/theme.dart';
import 'country_flag.dart';
import 'icons/icons.dart';
import 'dial_code_picker.dart' show showCountryPicker;

// ─── Country field ────────────────────────────────────────────────────────────
//
// A country select field: a UiSelect-styled collapsed trigger (flag + name
// + chevron) that opens THE country sheet — the phone field's dial-code picker
// minus the dial codes (keyboard-aware, autofocused search, results pinned
// above the keys). Used wherever a country is picked from a flat list (the
// key-person "where their ID was issued", the KYB "Country of registration"),
// so every country picker in the flow feels identical.

class CountryField extends StatelessWidget {
  /// ISO-2 of the current pick; empty shows the placeholder.
  final String country;
  final ValueChanged<String> onChanged;

  /// Restricts the pickable list (a workflow's registry countries).
  /// Null ⇒ every named ISO country.
  final Iterable<String>? codes;

  /// Shown with no country; null reads "Select a country" in the flow's
  /// language.
  final String? placeholder;

  /// The visitor's inferred country, pinned on top of the sheet as
  /// "Your location".
  final String? geoCountry;

  /// Region headers between the rows, the country-select step's way.
  final bool grouped;

  const CountryField({
    super.key,
    required this.country,
    required this.onChanged,
    this.codes,
    this.placeholder,
    this.geoCountry,
    this.grouped = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final hasValue = country.isNotEmpty;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(UiRadius.sm),
        onTap: () async {
          final picked = await showCountryPicker(
            context,
            hasValue ? country : null,
            codes: codes,
            pinned: geoCountry,
            grouped: grouped,
          );
          if (picked != null) onChanged(picked);
        },
        child: Container(
          // The 32px flag mark takes the height the text line and padding do
          // without it, so the field keeps its height either way.
          padding: EdgeInsets.symmetric(
            horizontal: UiSpacing.md,
            vertical: hasValue ? 10 : UiSpacing.md,
          ),
          decoration: BoxDecoration(
            color: colors.background,
            border: Border.all(color: colors.border),
            borderRadius: BorderRadius.circular(UiRadius.sm),
          ),
          child: Row(
            children: [
              if (hasValue) ...[
                UiFlagMark(country: country, size: 32),
                const SizedBox(width: UiSpacing.sm),
              ],
              Expanded(
                child: Text(
                  hasValue
                      ? context.countryName(country)
                      : placeholder ??
                          context.verificationText(
                              'general.countryPicker.placeholder'),
                  overflow: TextOverflow.ellipsis,
                  style: hasValue
                      ? text.label
                      : text.label.copyWith(color: colors.textMuted),
                ),
              ),
              const SizedBox(width: UiSpacing.sm),
              UiIcon(UiIcons.chevronDown,
                  size: 18, color: colors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
