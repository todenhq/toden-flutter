import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../services/api_service.dart';
import '../widgets/country_flag.dart';
import '../widgets/ui_input.dart';
import '../widgets/icons/icons.dart';

// ─── The search result list ───────────────────────────────────────────────────
//
// Count first ("40 results" says whether to narrow before you start reading),
// a filter that narrows without re-searching, and one row per candidate. Split
// from business_search.dart (200-line rule). Every dimension here — 40px
// filter, 12px row padding, 6px row gaps, 256px list — is the web and RN
// SDKs', so the three render the same screen.

class BusinessSearchResults extends StatelessWidget {
  final String country;
  final List<BusinessSearchHit> hits;
  final List<BusinessSearchHit> shown;
  final bool truncated;
  final String filter;
  final ValueChanged<String> onFilter;
  final ValueChanged<BusinessSearchHit> onPicked;

  const BusinessSearchResults({
    super.key,
    required this.country,
    required this.hits,
    required this.shown,
    required this.truncated,
    required this.filter,
    required this.onFilter,
    required this.onPicked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final t = context.verificationText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              shown.length == hits.length
                  ? t('business.search.resultCount',
                      vars: {'count': hits.length})
                  : t('business.search.resultCountFiltered',
                      vars: {'shown': shown.length, 'count': hits.length}),
              style: text.bodyMedium.copyWith(color: colors.textSecondary),
            ),
            Row(
              children: [
                Text(t('business.search.filterLabel'),
                    style:
                        text.bodyMedium.copyWith(color: colors.textSecondary)),
                const SizedBox(width: UiSpacing.sm),
                SizedBox(
                  width: 176,
                  child: UiInput(
                    hint: t('business.search.filterPlaceholder'),
                    height: 40,
                    fontSize: 14,
                    prefix: UiIcon(UiIcons.filter,
                        size: 14, color: colors.textMuted),
                    onChanged: onFilter,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 256),
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: shown.length,
            itemBuilder: (context, i) {
              final hit = shown[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: InkWell(
                  onTap: () => onPicked(hit),
                  borderRadius: BorderRadius.circular(UiRadius.sm),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.border),
                      borderRadius: BorderRadius.circular(UiRadius.sm),
                    ),
                    child: Row(
                      children: [
                        UiIcon(UiIcons.building2,
                            size: 16, color: colors.textSecondary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                hit.name,
                                style: text.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  UiCountryFlag(country: country, size: 14),
                                  const SizedBox(width: 6),
                                  Text(
                                    hit.registrationNumber,
                                    style: text.bodySmall
                                        .copyWith(color: colors.textSecondary),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              t('business.search.noFilterMatch',
                  vars: {'filter': filter.trim(), 'count': hits.length}),
              style: text.bodyMedium.copyWith(color: colors.textSecondary),
            ),
          ),
        if (truncated)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              t('business.search.truncated', vars: {'count': hits.length}),
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
          ),
      ],
    );
  }
}
