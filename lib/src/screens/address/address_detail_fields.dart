import 'package:flutter/material.dart';

import '../../config/id_types.dart';
import '../../config/theme.dart';
import '../../i18n/text_scope.dart';
import '../../widgets/country_flag.dart';
import '../../widgets/ui_input.dart';

// ─── The edit-details form primitives ────────────────────────────────────────
//
// 200-line split from address_details_sheet.dart. Mirrors the web SDK's
// DetailsSheetFields and the RN twin — keep the three in lockstep. Every
// field is optional unless the WORKFLOW requires it (address_field_modes.dart):
// an applicant in an unnumbered compound cannot answer a number, so only a
// field the org deliberately required may hold them.

/// The patch a sheet edit produces. Each field is null when untouched, so one
/// write never clears the others.
class AddressDetailsPatch {
  final String? street;
  final String? propertyNumber;
  final String? unit;
  final String? propertyName;
  final String? directions;
  final String? neighbourhood;
  final String? city;
  final String? state;
  final String? postcode;

  const AddressDetailsPatch({
    this.street,
    this.propertyNumber,
    this.unit,
    this.propertyName,
    this.directions,
    this.neighbourhood,
    this.city,
    this.state,
    this.postcode,
  });
}

/// One editable claim field. The controller carries the shown value (typed,
/// else the map's prefill); the parent stores whatever the applicant edits.
class AddressEditField extends StatelessWidget {
  final String label;
  final String? hint;
  final int maxLength;
  final bool multiline;

  /// Workflow-required: the pin step's Continue holds until it shows a value.
  /// Its label is plain; every other field carries the "Optional" pill (the
  /// business form's convention, widgets/ui_field.dart).
  final bool required;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const AddressEditField({
    super.key,
    required this.label,
    required this.maxLength,
    required this.controller,
    required this.onChanged,
    this.hint,
    this.multiline = false,
    this.required = false,
  });

  @override
  Widget build(BuildContext context) => UiInput(
        label: label,
        required: required,
        optionalTag:
            required ? null : context.verificationText('business.optional'),
        hint: hint,
        controller: controller,
        maxLength: maxLength,
        maxLines: multiline ? 4 : 1,
        onChanged: onChanged,
      );
}

/// A grouped-section heading, matching the web sheet's uppercase caption.
class AddressSectionHeading extends StatelessWidget {
  final String title;

  const AddressSectionHeading(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    return Padding(
      padding: const EdgeInsets.only(bottom: UiSpacing.sm),
      // Sentence case, as the chip intro's labels (2026-12-02).
      child: Text(
        title,
        style: text.bodySmall.copyWith(
          color: colors.textSecondary,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
    );
  }
}

/// Read-only country row: the flow's country is a fact of the verification,
/// not an address field — visually distinct from a disabled input.
class AddressCountryRow extends StatelessWidget {
  final String? country;

  const AddressCountryRow({super.key, required this.country});

  @override
  Widget build(BuildContext context) {
    final code = country;
    if (code == null || code.isEmpty) return const SizedBox.shrink();
    final colors = context.myazaColors;
    final text = context.myazaText;
    final t = context.verificationText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The SAME label treatment UiInput gives its own fields, so the
        // tile's box lines up with the input beside it.
        Text(t('address.details.country'), style: text.label),
        const SizedBox(height: UiSpacing.xs),
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: UiSpacing.sm + 4),
          decoration: BoxDecoration(
            color: colors.backgroundSecondary,
            border: Border.all(color: colors.border),
            borderRadius: BorderRadius.circular(UiRadius.md),
          ),
          child: Row(
            children: [
              UiCountryFlag(country: code, size: 20),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  countryDisplayName(code, language: context.flowLanguage),
                  style: text.label.copyWith(fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(t('address.details.country.hint'),
            style: text.bodySmall.copyWith(color: colors.textSecondary)),
      ],
    );
  }
}

/// The country's display name in [language] (the flow's language code) — the
/// SDK's own catalogue label, the same one every picker in the flow uses, with
/// the ISO code standing in for a country it has no name for.
String countryDisplayName(String code, {String language = 'en'}) =>
    countryLabel(code.toUpperCase(), language: language);
