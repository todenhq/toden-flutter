import 'package:flutter/material.dart';

import '../config/business.dart';
import '../config/theme.dart';
import '../config/business_details_validity.dart';
import '../config/website.dart';
import '../widgets/phone_number_input.dart';
import '../widgets/ui_field.dart';
import '../widgets/ui_field_input.dart';
import 'business_company_date_field.dart';
import 'business_company_type_field.dart';
import '../i18n/text_scope.dart';

// ─── The company profile a KYB workflow asks for ─────────────────────────────
//
// Each field's mode comes from the workflow and must match the server's
// resolution exactly — a field marked optional here but required there
// produces a 422 the user cannot act on. The last five are registry facts the
// applicant STATES: asked as their own answer rather than filled from the
// register, because where the two differ that is the finding. Field list,
// labels, placeholders and controls mirror the web SDK's
// BusinessCompanyInfoFields 1:1; each field is a UiField (widgets/ui_field.dart).

class BusinessCompanyInfoFields extends StatelessWidget {
  final Map<CompanyInfoField, CompanyInfoMode> modes;
  final Map<CompanyInfoField, TextEditingController> controllers;

  /// Seeds the phone dial code: the company's country of registration.
  final String country;

  /// The visitor's IP country: the dial-code seed of last resort, and the
  /// row pinned to the top of the picker.
  final String? geoCountry;

  /// The current E.164 business phone — the phone control keeps its own text,
  /// so the register's number reaches it through this rather than the
  /// controller map.
  final String phoneValue;

  /// Whether to say the details are checked against the register's record:
  /// not when nothing came from a register (registerRecordNoteShown).
  final bool showRegisterNote;
  final void Function(CompanyInfoField field, String value) onChanged;

  const BusinessCompanyInfoFields({
    super.key,
    required this.modes,
    required this.controllers,
    required this.country,
    required this.phoneValue,
    required this.onChanged,
    this.geoCountry,
    this.showRegisterNote = true,
  });

  @override
  Widget build(BuildContext context) {
    final text = context.myazaText;
    final colors = context.myazaColors;
    final visible = CompanyInfoField.values
        .where((f) => modes[f] != CompanyInfoMode.off)
        .toList(growable: false);
    if (visible.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(context.verificationText('business.companyInfo.title'),
              style: text.label),
        ),
        if (showRegisterNote) ...[
          const SizedBox(height: 2),
          Text(
            context.verificationText('business.companyInfo.description'),
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
        ],
        for (final field in visible) ...[
          const SizedBox(height: UiSpacing.md),
          _field(context, field),
        ],
      ],
    );
  }

  Widget _field(BuildContext context, CompanyInfoField field) {
    final t = context.verificationText;
    final required = modes[field] == CompanyInfoMode.required;
    final ctrl = controllers[field]!;
    final value = ctrl.text.trim();
    // Emptiness holds Continue rather than showing an error; a malformed
    // email or website shows one once the person leaves the box.
    final error = switch (field) {
      CompanyInfoField.email
          when value.isNotEmpty && !isValidContactEmail(value) =>
        t('business.error.invalidEmail'),
      CompanyInfoField.website when value.isNotEmpty && !isValidWebsite(value) =>
        t('business.error.invalidWebsite'),
      _ => null,
    };
    // Keyed, so each field keeps its own blur state as others come and go.
    return UiField(
      key: ValueKey('company-${field.key}'),
      label: field.labelIn(t),
      // A required field has a plain label, an optional one the pill.
      optionalTag: required ? null : t('business.optional'),
      error: error,
      prefilled: field == CompanyInfoField.phone
          ? phoneValue.isNotEmpty
          : value.isNotEmpty,
      // No company is incorporated after today: a later date already held (a
      // resumed session) shows in the error colour and holds Continue.
      invalid: field == CompanyInfoField.dateOfIncorporation &&
          isFutureIsoDate(ctrl.text),
      child: _control(context, field, ctrl),
    );
  }

  Widget _control(
      BuildContext context, CompanyInfoField field, TextEditingController ctrl) {
    final t = context.verificationText;
    switch (field) {
      case CompanyInfoField.phone:
        // The same control the phone-verification step uses: dial-code picker,
        // as-you-type national formatting, E.164 out. A business number is a
        // phone number, and a bare text box gets back a dozen different
        // shapes of the same digits. `value` carries the register's number
        // when the lookup returned one.
        return PhoneNumberInput(
          defaultCountry: country.isNotEmpty ? country : (geoCountry ?? 'NG'),
          geoCountry: geoCountry,
          value: phoneValue,
          autofocus: false,
          onChanged: (e164, _) => onChanged(field, e164),
        );
      case CompanyInfoField.dateOfIncorporation:
        // The picker, not a text box (strict YYYY-MM-DD); no later day than
        // today can be picked.
        return BusinessDateField(
          value: ctrl.text.trim().isEmpty ? null : ctrl.text.trim(),
          placeholder: field.placeholderIn(t),
          title: field.labelIn(t),
          onChanged: (iso) {
            ctrl.text = iso;
            onChanged(field, iso);
          },
        );
      case CompanyInfoField.companyType:
        // The register country's own types when it has some.
        return BusinessCompanyTypeField(
          country: country,
          controller: ctrl,
          onChanged: (v) => onChanged(field, v),
        );
      default:
        return UiFieldInput(
          controller: ctrl,
          hint: field.placeholderIn(t),
          keyboardType: switch (field) {
            CompanyInfoField.email => TextInputType.emailAddress,
            CompanyInfoField.website => TextInputType.url,
            CompanyInfoField.address => TextInputType.streetAddress,
            _ => TextInputType.text,
          },
          // Names, IDs and URLs are proper nouns: autocorrect rewrites
          // them right before submission.
          autocorrect: field == CompanyInfoField.address ||
              field == CompanyInfoField.natureOfBusiness,
          autofillHints: companyInfoAutofill(field),
          onChanged: (v) => onChanged(field, v),
        );
    }
  }
}

/// What the keyboard may fill in (web autocomplete); never a tax number.
List<String>? companyInfoAutofill(CompanyInfoField field) => switch (field) {
      CompanyInfoField.address => const [AutofillHints.fullStreetAddress],
      CompanyInfoField.email => const [AutofillHints.email],
      CompanyInfoField.website => const [AutofillHints.url],
      _ => null,
    };
