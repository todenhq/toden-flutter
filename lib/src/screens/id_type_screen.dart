import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import '../i18n/text_scope.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/country_id_types.dart';
import '../config/document_country_switch.dart' show idTypesOfferedIn;
import '../config/id_types.dart';
import '../config/nin_slip.dart';
import '../config/retired_id_types.dart';
import '../config/theme.dart';
import '../providers/verification_provider.dart';
import '../providers/verification_state.dart';
import '../providers/step_order.dart';
import '../widgets/ui_pulse_loader.dart';
import '../widgets/icons/icons.dart';
import 'id_country_field.dart';
import '../utils/click_log.dart';
import '../utils/journey_client.dart' show recordIdTypeChoice;

// ─── ID type selection screen ─────────────────────────────────────────────────

class IdTypeScreen extends ConsumerWidget {
  const IdTypeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(verificationConfigProvider);
    final state = ref.watch(kYCNotifierProvider);
    final notifier = ref.read(kYCNotifierProvider.notifier);
    final colors = context.myazaColors;
    final text = context.myazaText;

    // The server's granted list is authoritative — every offered ID is resolved
    // through [resolveIdTypeDefinition] so Global-Document IDs (no curated
    // entry) still render from the server row's metadata. The consumer's
    // `idTypes` prop, when set, narrows the offering by key. While config is
    // loading we render a placeholder; on error we fall back to the curated
    // list for the country (server still 403s anything actually disabled).
    final serverConfig = state.serverConfig;
    final country = effectiveCountry(config, state);
    // The picked country's own idTypes narrow the list; otherwise the
    // top-level `idTypes` prop applies. Null/empty = all granted. Shared with
    // the multi-ID plan so the picker and the slot options cannot disagree.
    // The ready list is shared with the "Switch to {country}" offer on a
    // document from another country (config/document_country_switch.dart),
    // so the two cannot disagree about what a country offers.
    final propKeys = pinnedIdTypesFor(config, country);
    bool allowed(String key) =>
        propKeys == null || propKeys.isEmpty || propKeys.contains(key);

    final base = switch (serverConfig.status) {
      ServerConfigStatus.ready => idTypesOfferedIn(config, state, country),
      // A retired type (BVN Premium, now BVN's premium option) is never
      // offered, even from the local list used when the server config fails.
      // Document Intelligence off drops document-scanned IDs here too: an ID
      // offered and then skipped produced a submission with no document.
      ServerConfigStatus.error =>
        withoutNinBesideSlip(
                country,
                curatedIdTypesForCountry(country)
                    .where((c) =>
                        allowed(c.key) && !isRetiredIdType(country, c.key))
                    .toList(),
                (t) => t.key)
            .where((t) =>
                config.enableDocumentCapture || !t.requiresDocumentCapture)
            .toList(),
      ServerConfigStatus.loading => const <IdTypeConfig>[],
    };

    // Multi-ID: this picker is for ONE check of several. It may only offer
    // picks that are still free AND leave every later check something to
    // offer — the server validates the same rule, so an unsafe pick would be a
    // submission it rejects.
    final plan = ref.read(kYCNotifierProvider.notifier).multiIdPlan();
    final visible = plan == null
        ? base
        : base.where((t) => plan.safeOptions.contains(t.key)).toList();

    // ONE ID to offer (a single-ID flow, or a multi-ID check narrowed to one)
    // is no choice: it is picked and the flow goes straight to its number or
    // capture, so the list is never shown, as the web SDK does (user,
    // 2026-12-02). Arrived at by Back from that screen, it steps on back past
    // itself instead, so it never bounces forward; a later multi-ID check's
    // Back skips it outright (KYCNotifier.previousStep). Not when the country
    // is picked on this screen: that is still a choice. Not recorded on the
    // journey, as it is no choice.
    if (serverConfig.status == ServerConfigStatus.ready &&
        visible.length == 1 &&
        !countryOnIdTypeStep(config, state)) {
      final sole = visible.first;
      final back = notifier.arrivedBackOnIdList;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Re-read: a rebuild before this frame may already have moved on.
        if (ref.read(kYCNotifierProvider).currentStep !=
            VerificationStep.idType) {
          return;
        }
        if (back) {
          notifier.previousStep();
          return;
        }
        notifier.setIdType(sole);
        notifier.nextStep();
      });
      // Nothing is drawn meanwhile, so the list never flashes. The usual ways
      // here (Continue, Back, the next multi-ID check) never land on a list
      // of one at all (KYCNotifier._passSoleIdList); this covers the rest.
      return const SizedBox.shrink();
    }

    // The combined layout picks the country here, above the IDs, rather than
    // on a step of its own (config/id_selection_layout.dart).
    final countryHere = countryOnIdTypeStep(config, state);
    final countryOptions = [
      for (final c in countrySelectOptions(config, state)) c.toUpperCase(),
    ];
    final suggestions = countryHere
        ? idCountrySuggestionsFor(config, state, countryOptions)
        : const <String>[];
    final countryField = countryHere
        ? Padding(
            padding: const EdgeInsets.only(bottom: UiSpacing.md),
            child: IdCountryField(
              options: countryOptions,
              suggestions: suggestions,
            ),
          )
        : null;

    if (serverConfig.status == ServerConfigStatus.loading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (countryField != null) countryField,
          const Padding(
            padding: EdgeInsets.symmetric(vertical: UiSpacing.xl),
            child: Center(child: UiPulseLoader()),
          ),
        ],
      );
    }

    // Nothing is picked for the person (id_country_field.dart): until they
    // choose, a line says to go by the ID, not where they live, where the IDs
    // will be.
    if (countryHere && state.selectedCountry == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          countryField!,
          Text(
            context.verificationText('selectDocument.country.suggestedHint'),
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
        ],
      );
    }

    if (serverConfig.status == ServerConfigStatus.ready && visible.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (countryField != null) countryField,
          Padding(
            padding: const EdgeInsets.all(UiSpacing.md),
            child: Container(
              padding: const EdgeInsets.all(UiSpacing.md),
              decoration: BoxDecoration(
                color: colors.errorBg,
                borderRadius: BorderRadius.circular(UiRadius.md),
                border:
                    Border.all(color: UiColors.error.withValues(alpha: 0.3)),
              ),
              child: Text(
                context.verificationText('selectDocument.idType.empty'),
                style: text.bodyMedium.copyWith(color: UiColors.error),
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (countryField != null) countryField,
        // ── ID type cards ────────────────────────────────────────────────────
        ...visible.map((idTypeConfig) {
          final isSelected = state.selectedIdType?.key == idTypeConfig.key;
          return Padding(
            // The web list's gap-3.
            padding: const EdgeInsets.only(bottom: 12),
            child: _IdTypeCard(
              config: idTypeConfig,
              isSelected: isSelected,
              // Picking an ID type ADVANCES — there is no Continue button. It's
              // a single-select list with nothing else on the step to confirm,
              // so a second tap only restates a decision already made. It also
              // matches country-select, which advances on tap: one list
              // advancing and the next not was the inconsistency worth
              // removing. A mis-tap costs one Back.
              onTap: () {
                // A light tap as the ID is chosen (user, 2026-12-02): the
                // screen changes at once, so the hand feels the choice land.
                HapticFeedback.lightImpact();
                logChoice('idType');
                recordIdTypeChoice(plan?.index ?? 0, country, idTypeConfig.key,
                    currentIdType:
                        ref.read(kYCNotifierProvider).selectedIdType?.key);
                notifier.setIdType(idTypeConfig);
                notifier.nextStep();
              },
            ),
          );
        }),
      ],
    );
  }
}

// ─── Individual ID type card ──────────────────────────────────────────────────

/// The ID glyph's size: drawn bare on the card, so larger than a tiled icon.
const double kIdTypeIconSize = 40;

class _IdTypeCard extends StatelessWidget {
  final IdTypeConfig config;
  final bool isSelected;
  final VoidCallback onTap;

  const _IdTypeCard({
    required this.config,
    required this.isSelected,
    required this.onTap,
  });

  // Same lucide icons as the web SDK's IdTypeStep (ID_TYPE_ICONS). Keyed by the
  // server ID key so Global-Document IDs get a sensible default icon.
  static UiIconData _iconFor(String key) => switch (key) {
        'bvn' || 'bvn-premium' => UiIcons.landmark, // Bank Verification
        'tax-id' => UiIcons.receiptText, // Tax ID (NIN-keyed)
        'nin' || 'vnin' || 'nin-phone' => UiIcons.fingerprint,
        'phone-number' => UiIcons.smartphone,
        'passport' => UiIcons.bookUser,
        'drivers-license' => UiIcons.idCard,
        'pvc' || 'voters' => UiIcons.contact, // Voter's Card
        _ => UiIcons.fileText, // the web's FileText: the NIN slip and the rest
      };

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;

    // The chip intro's soft surface (background_ask_parts.dart; user,
    // 2026-12-02): no border or shadow, the cards apart. The one picked
    // before (arrived at by Back) is tinted and ringed in the brand's colour.
    // Kept as separate cards with big glyphs, after one card of rows with
    // chevrons was tried and turned down.
    final tint = colors.primary.withValues(alpha: 0x14 / 255);
    final corner = BorderRadius.circular(UiRadius.lg);

    return Semantics(
      selected: isSelected,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: isSelected ? tint : colors.surfaceSoft,
          borderRadius: corner,
          border: Border.all(
            color: isSelected ? colors.primary : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: corner,
            splashColor: Colors.transparent,
            highlightColor: tint,
            child: Padding(
              padding: const EdgeInsets.all(UiSpacing.md),
              child: Row(
                children: [
                  // The glyph alone at its size, in the brand's colour: the
                  // card is the frame.
                  UiIcon(_iconFor(config.key),
                      size: kIdTypeIconSize, color: colors.primary),
                  const SizedBox(width: UiSpacing.md),
                  // Tapping a row ADVANCES immediately (no Continue button),
                  // and like the web card it carries no chevron or radio.
                  Expanded(
                    child: Text(config.labelIn(context.verificationText),
                        style: text.heading3.copyWith(color: colors.textDark)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
