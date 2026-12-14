import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../widgets/country_summary_select.dart';
import '../widgets/ui_field.dart';
import '../widgets/ui_field_input.dart';
import '../i18n/text_scope.dart';

// ─── Business-details field parts ─────────────────────────────────────────────
//
// The country of registration row and the key-people contact email, split
// out of business_details_screen.dart to keep that screen readable. The
// company profile section lives in business_company_info_fields.dart.

/// Optional contact email used to send key-people (director/owner) verification
/// invites. Shown only when the workflow emails invites for a full-KYC role.
/// Mirrors the web SDK's BusinessContactEmailField.
class BusinessContactEmailField extends StatelessWidget {
  final TextEditingController controller;
  final bool valid;
  final ValueChanged<String> onChanged;

  const BusinessContactEmailField({
    super.key,
    required this.controller,
    required this.valid,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    return UiField(
      label: t('business.contactEmail.label'),
      optionalTag: t('business.optional'),
      hint: t('business.contactEmail.hint'),
      error: valid ? null : t('business.error.invalidEmail'),
      prefilled: controller.text.isNotEmpty,
      child: UiFieldInput(
        controller: controller,
        hint: t('business.contactEmail.placeholder'),
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        autofillHints: const [AutofillHints.email],
        onChanged: onChanged,
      ),
    );
  }
}

/// The country of registration, in the summary row the Proof of Address and
/// ID steps use (CountrySummarySelect). Mirrors the web SDK's
/// BusinessDetailsStep.
class BusinessCountryRow extends StatelessWidget {
  final List<String> countries;

  /// The current pick (empty shows the placeholder).
  final String country;

  /// The visitor's own country, pinned in the list as "Your location".
  final String? geoCountry;

  final ValueChanged<String> onPick;

  const BusinessCountryRow({
    super.key,
    required this.countries,
    required this.country,
    required this.onPick,
    this.geoCountry,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    return CountrySummarySelect(
      countries: countries,
      value: country.isEmpty ? null : country,
      label: t('business.details.countryCaption'),
      geoCountry: geoCountry,
      onPick: onPick,
      // Lined up with the product select and company fields under it.
      horizontalPadding: UiSpacing.md,
      copy: CountrySummaryCopy(
        placeholder: t('business.country.placeholder'),
        change: t('business.country.change'),
        choose: t('business.country.choose'),
        search: t('business.country.searchPlaceholder'),
        noMatches: t('business.country.noMatch'),
        selected: t('business.country.selected'),
        yourLocation: t('business.details.countryPinnedLocation'),
      ),
    );
  }
}
