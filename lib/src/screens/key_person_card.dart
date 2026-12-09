import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../i18n/text_scope.dart';
import '../config/key_person_stake.dart';
import '../providers/verification_provider.dart';

import '../config/business.dart';
import '../config/business_application.dart';
import '../config/theme.dart';
import '../widgets/country_flag.dart';
import '../widgets/icons/icons.dart';

// ─── One saved key person, summarised ────────────────────────────────────────
//
// Monogram avatar with their ID-issuing country flag badged on its corner,
// name, role · ownership meta, and the country + email their invite will go
// to. The whole card opens the edit sheet (the pencil is the affordance);
// removal lives INSIDE that sheet, so a stray tap can never delete a person.
//
// Same visual language as the applicant step's "this is me" tiles, so the two
// screens read as one system. Mirrors the web/RN KeyPersonCard 1:1.

class KeyPersonCard extends ConsumerWidget {
  final KeyPersonEntry entry;
  final VoidCallback onTap;

  /// Roles whose email is mandatory (they are sent a verification link) —
  /// threaded from the step so the card and the Continue gate agree on what
  /// "complete" means.
  final Set<KeyPersonRole> emailRequiredFor;

  /// The hat THIS section is about. One person can hold several, so the same
  /// row reads "Beneficial owner" under owners and "Director" under
  /// representatives; the entry's own headline would name only the strongest
  /// and quietly contradict the heading above it.
  final String? roleLabel;

  /// Takes the person out of the section they are being shown in, which is not
  /// the same as deleting them: see [withoutSection]. Absent on a flat list.
  final VoidCallback? onRemove;

  const KeyPersonCard({
    super.key,
    required this.entry,
    required this.onTap,
    this.emailRequiredFor = const {},
    this.roleLabel,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Owners must give a stake unless the workflow turns that off.
    final stakeRequired = keyPeopleRequireOwnership(
        ref.watch(verificationConfigProvider).business);
    final colors = context.myazaColors;
    final text = context.myazaText;
    final radius = BorderRadius.circular(UiRadius.sm);

    final t = context.verificationText;
    final name = entry.name.trim().isEmpty
        ? t('keyPeople.card.unnamedPerson')
        : entry.name.trim();
    final country = entry.country.trim().isEmpty
        ? null
        : entry.country.trim().toUpperCase();
    final pct = entry.ownershipPct.trim();
    // A row persisted by the old inline UI (or interrupted mid-edit) may be
    // incomplete — the card says so instead of silently blocking Continue. A
    // missing REQUIRED email gets named specifically: "incomplete" on a row
    // whose name, role and country are all filled reads as a bug.
    final incomplete =
        !entry.isValidWith(emailRequiredFor, stakeRequired: stakeRequired);
    final named = entry.name.trim().length >= 2;
    final problem = named && rowMissingStake(entry, stakeRequired)
        ? t('keyPeople.card.ownershipRequired')
        : rowNeedsEmail(entry, emailRequiredFor) &&
                entry.email.trim().isEmpty &&
                named
            ? t('keyPeople.card.emailRequired')
            : t('keyPeople.card.incomplete');

    final meta = [
      roleLabel ?? entry.role.labelIn(t),
      if (pct.isNotEmpty) t('keyPeople.card.ownership', vars: {'pct': pct}),
    ].join(' · ');
    // The flag alone doesn't say WHICH country — spell it out, alongside the
    // email their invite goes to.
    final detail = [
      if (country != null) context.countryName(country),
      if (entry.email.trim().isNotEmpty) entry.email.trim(),
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: UiSpacing.sm),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: radius,
        border: Border.all(color: incomplete ? UiColors.error : colors.border),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.all(UiSpacing.md - 2),
            child: Row(
              children: [
                // Monogram avatar with the ID-issuing-country flag badge.
                SizedBox(
                  width: 40,
                  height: 40,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: colors.primary100,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          initialsOf(name),
                          style: text.bodySmall.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (country != null)
                        PositionedDirectional(
                          bottom: -2,
                          end: -4,
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color: colors.background, width: 2),
                            ),
                            child: ClipOval(
                              child: UiCountryFlag(country: country, size: 16),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: UiSpacing.sm + 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colors.textDark)),
                      const SizedBox(height: 2),
                      Text(meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall
                              .copyWith(color: colors.textSecondary)),
                      if (incomplete) ...[
                        const SizedBox(height: 2),
                        Text(problem,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                text.bodySmall.copyWith(color: UiColors.error)),
                      ] else if (detail.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(detail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodySmall
                                .copyWith(color: colors.textSecondary)),
                      ],
                      if (entry.documentRemoved) ...[
                        const SizedBox(height: 4),
                        Row(children: [
                          const UiIcon(UiIcons.fileText,
                              size: 14, color: UiColors.warning),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(t('keyPeople.card.documentRemoved'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.bodySmall.copyWith(
                                    color: colors.textDark,
                                    fontWeight: FontWeight.w500)),
                          ),
                        ]),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: UiSpacing.sm),
                UiIcon(UiIcons.pencil, size: 16, color: colors.textSecondary),
                if (onRemove != null)
                  Padding(
                    padding:
                        const EdgeInsetsDirectional.only(start: UiSpacing.xs),
                    child: IconButton(
                      onPressed: onRemove,
                      visualDensity: VisualDensity.compact,
                      tooltip: t('keyPeople.card.remove'),
                      constraints:
                          const BoxConstraints(minWidth: 36, minHeight: 36),
                      padding: EdgeInsets.zero,
                      icon:
                          UiIcon(UiIcons.x, size: 16, color: colors.textMuted),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
