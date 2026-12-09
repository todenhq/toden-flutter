import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../i18n/text_scope.dart';
import '../config/key_person_stake.dart';
import '../providers/verification_provider.dart';
import 'package:flutter/services.dart';

import '../config/business.dart';
import '../config/business_application.dart';
import '../config/key_people_sections.dart';
import '../config/theme.dart';
import '../widgets/country_field.dart';
import '../widgets/ui_input.dart';
import 'key_person_kind_toggle.dart';
import 'key_person_role_chips.dart';
import 'ownership_slider.dart';
import 'key_person_owners.dart';

// ─── Key-person form fields ──────────────────────────────────────────────────
//
// Full name → role → ownership % → country → email, with the same live
// per-field validation the old inline row had. No card chrome, no header:
// this is the body of the add/edit sheet (key_person_sheet.dart), which owns
// the draft state, the controllers, and the save/remove actions.
//
// Mirrors the web SDK's KeyPersonForm and the RN SDK's KeyPersonForm 1:1.

/// "25" not "25.0" — the threshold is a whole number in practice.
String _fmtPct(double v) =>
    v == v.roundToDouble() ? v.round().toString() : v.toString();

class KeyPersonForm extends ConsumerWidget {
  final KeyPersonEntry entry;
  final TextEditingController nameCtrl;
  final TextEditingController titleCtrl;
  final TextEditingController emailCtrl;
  final TextEditingController pctCtrl;
  final TextEditingController registrationCtrl;
  final ValueChanged<KeyPersonEntry> onChange;

  /// Ownership % at/above which the server treats a person as a beneficial
  /// owner (the workflow's `keyPeople.ownershipThreshold`, default 25).
  final double uboThreshold;

  /// Nested KYB is on: a company listed here receives its own business
  /// application rather than only being screened. It changes what we tell the
  /// applicant, which is the whole reason the flag reaches this form.
  final bool corporateKyb;

  /// Set when this draft's % would push the COMBINED ownership across all
  /// people past 100% — shown on the % field as a warning. It never blocks
  /// saving (the fix may live on a different person); the list's summary and
  /// the disabled Continue enforce the total.
  final String? combinedPctError;

  /// Roles whose email is mandatory (they are sent a verification link).
  final Set<KeyPersonRole> emailRequiredFor;

  /// The section whose add tile or card opened the sheet. It already said what
  /// this person IS, which is why there is no coarse role dropdown: the UBO
  /// form asks name/stake/country/email, the shareholder form adds the
  /// person-or-company toggle, and the representative form picks between the
  /// real classifications as chips.
  final KeyPeopleSection section;

  const KeyPersonForm({
    super.key,
    required this.entry,
    required this.nameCtrl,
    required this.titleCtrl,
    required this.section,
    required this.emailCtrl,
    required this.pctCtrl,
    required this.registrationCtrl,
    required this.onChange,
    this.uboThreshold = 25,
    this.corporateKyb = false,
    this.combinedPctError,
    this.emailRequiredFor = const {},
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stakeRequired = keyPeopleRequireOwnership(
            ref.watch(verificationConfigProvider).business) &&
        rowNeedsStake(entry);
    final colors = context.myazaColors;
    final text = context.myazaText;

    final name = entry.name.trim();
    final nameInvalid = entry.name.isNotEmpty && name.length < 2;
    final email = entry.email.trim();
    final emailInvalid = email.isNotEmpty && !isValidContactEmail(email);
    final needsEmail = rowNeedsEmail(entry, emailRequiredFor);
    final pct = entry.ownershipPct.trim();
    final pctValue = double.tryParse(pct);
    final pctInvalid =
        pct.isNotEmpty && (pctValue == null || pctValue < 0 || pctValue > 100);
    // Surface the regulatory consequence as feedback: at/above the threshold
    // the server escalates this person to a beneficial owner regardless of the
    // role picked. Quiet when they already chose UBO — nothing new to say.
    final t = context.verificationText;
    final corp = entry.isCorporate;
    final uboHint = !corp &&
        !pctInvalid &&
        pctValue != null &&
        pctValue >= uboThreshold &&
        entry.role != KeyPersonRole.beneficialOwner;

    final roleSet = rolesOf(entry);
    void setRoles(List<KeyPersonRole> next) =>
        onChange(entry.copyWith(roles: next, role: primaryRole(next)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A beneficial owner is a natural person in every regime that defines
        // one, and a representative form is about the people who act, so only
        // the shareholder form offers the company option.
        if (section == KeyPeopleSection.shareholders)
          KeyPersonKindToggle(
            isCorporate: corp,
            // Beneficial ownership is a claim about a person, so switching to a
            // company reads the role down rather than leaving an impossible one.
            onChanged: (v) => onChange(entry.copyWith(
              isCorporate: v,
              role: v && entry.role == KeyPersonRole.beneficialOwner
                  ? KeyPersonRole.shareholder
                  : entry.role,
              registrationNumber: v ? entry.registrationNumber : '',
              owners: v ? entry.owners : const [],
            )),
          ),
        if (section == KeyPeopleSection.shareholders)
          const SizedBox(height: UiSpacing.md),

        Text(
            corp
                ? t('keyPeople.form.name.labelCompany')
                : t('keyPeople.form.name.labelPerson'),
            style: text.label),
        const SizedBox(height: UiSpacing.xs),
        UiInput(
          controller: nameCtrl,
          hint: corp
              ? t('keyPeople.form.name.placeholderCompany')
              : t('keyPeople.form.name.placeholderPerson'),
          // It's a name — start every word capitalized.
          textCapitalization: TextCapitalization.words,
          errorText: nameInvalid
              ? corp
                  ? t('keyPeople.form.name.errorCompany')
                  : t('keyPeople.form.name.errorPerson')
              : null,
          onChanged: (v) => onChange(entry.copyWith(name: v)),
        ),
        const SizedBox(height: UiSpacing.md),

        if (section == KeyPeopleSection.representatives) ...[
          KeyPersonRoleChips(roles: roleSet, onRoles: setRoles),
          const SizedBox(height: UiSpacing.md),
        ],

        // The human nuance the closed role vocabulary cannot carry. A company
        // has no job title.
        if (!corp) ...[
          Text.rich(TextSpan(children: [
            TextSpan(text: t('keyPeople.form.title.label'), style: text.label),
            TextSpan(
              text: ' ${t('keyPeople.form.optional')}',
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
          ])),
          const SizedBox(height: UiSpacing.xs),
          UiInput(
            controller: titleCtrl,
            hint: t('keyPeople.form.title.placeholder'),
            textCapitalization: TextCapitalization.words,
            onChanged: (v) => onChange(entry.copyWith(title: v)),
          ),
          const SizedBox(height: UiSpacing.md),
        ],

        Text.rich(TextSpan(children: [
          TextSpan(
              text: t('keyPeople.form.ownership.label'), style: text.label),
          stakeRequired
              ? TextSpan(
                  text: ' *', style: text.label.copyWith(color: UiColors.error))
              : TextSpan(
                  text: ' ${t('keyPeople.form.optional')}',
                  style: text.bodySmall.copyWith(color: colors.textSecondary),
                ),
        ])),
        const SizedBox(height: UiSpacing.xs),
        UiInput(
          controller: pctCtrl,
          hint: entry.role.isOwnerRole
              ? t('keyPeople.form.ownership.placeholder')
              : '—',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
          ],
          suffix: Text(
            '%',
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
          errorText: pctInvalid
              ? t('keyPeople.form.ownership.errorRange')
              : combinedPctError,
          helperText: uboHint
              ? t('keyPeople.form.ownership.uboHint',
                  vars: {'threshold': _fmtPct(uboThreshold)})
              : corp && !pctInvalid && pct.isNotEmpty
                  ? (corporateKyb
                      ? t('keyPeople.form.corporate.kyb')
                      : t('keyPeople.form.corporate.screening'))
                  : stakeRequired && pct.isEmpty
                      ? t('keyPeople.form.ownership.required')
                      : null,
          onChanged: (v) => onChange(entry.copyWith(ownershipPct: v)),
        ),
        // The fast coarse gesture beside the exact box. It rests at 0 for an
        // undeclared stake, so an untouched slider still submits "not
        // declared" rather than a confident zero. RN's xs gap above it.
        const SizedBox(height: UiSpacing.xs),
        OwnershipSlider(
          value: pctValue ?? 0,
          onChanged: (next) {
            final text = next.round().toString();
            pctCtrl.value = TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
            );
            onChange(entry.copyWith(ownershipPct: text));
          },
        ),
        const SizedBox(height: UiSpacing.md),

        if (corp) ...[
          Text.rich(TextSpan(children: [
            TextSpan(
                text: t('keyPeople.form.registrationNumber.label'),
                style: text.label),
            TextSpan(
              text: ' ${t('keyPeople.form.optional')}',
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
          ])),
          const SizedBox(height: UiSpacing.xs),
          UiInput(
            controller: registrationCtrl,
            hint: t('keyPeople.form.registrationNumber.placeholder'),
            textCapitalization: TextCapitalization.characters,
            onChanged: (v) => onChange(entry.copyWith(registrationNumber: v)),
          ),
          const SizedBox(height: UiSpacing.md),
        ],

        Text.rich(TextSpan(children: [
          TextSpan(text: t('keyPeople.form.country.label'), style: text.label),
          TextSpan(
            text:
                ' ${corp ? t('keyPeople.form.country.hintCompany') : t('keyPeople.form.country.hintPerson')}',
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
        ])),
        const SizedBox(height: UiSpacing.xs),
        // The SAME sheet as the phone field's dial-code picker
        // (keyboard-aware, autofocused search, results pinned above the
        // keys) — minus the dial codes. Two country pickers that feel
        // different would read as a bug.
        CountryField(
          country: entry.country,
          onChanged: (v) => onChange(entry.copyWith(country: v)),
        ),
        const SizedBox(height: UiSpacing.md),

        if (corp) ...[
          KeyPersonOwners(
            owners: entry.owners,
            companyName: entry.name,
            onChanged: (owners) => onChange(entry.copyWith(owners: owners)),
          ),
          const SizedBox(height: UiSpacing.md),
        ],

        Text.rich(TextSpan(children: [
          TextSpan(text: t('keyPeople.form.email.label'), style: text.label),
          if (needsEmail)
            TextSpan(
              text: ' *',
              style: text.label.copyWith(color: UiColors.error),
            )
          else
            TextSpan(
              text:
                  ' ${corp ? t('keyPeople.form.optional') : t('keyPeople.form.email.optionalPerson')}',
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
        ])),
        const SizedBox(height: UiSpacing.xs),
        UiInput(
          controller: emailCtrl,
          hint: t('keyPeople.form.email.placeholder'),
          keyboardType: TextInputType.emailAddress,
          errorText: emailInvalid ? t('keyPeople.form.email.invalid') : null,
          helperText: needsEmail && email.isEmpty
              ? t('keyPeople.form.email.requiredHint')
              : null,
          onChanged: (v) => onChange(entry.copyWith(email: v)),
        ),
      ],
    );
  }
}
