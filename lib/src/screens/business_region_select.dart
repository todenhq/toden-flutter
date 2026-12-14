import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../i18n/text_scope.dart';

import '../config/business_region.dart';
import '../config/theme.dart';
import '../providers/verification_provider.dart';
import '../services/api_service.dart';
import '../widgets/icons/icons.dart';
import '../widgets/ui_field.dart';
import '../widgets/ui_select.dart';

// ─── The registry region, for split registers ────────────────────────────────
//
// The US, India, Canada and the UAE file companies per state or emirate, and
// the register is asked ONE region at a time, so a number alone does not name
// a company there. Shared by the name search and by registration-number entry
// when the workflow offers no search. Its last option, "My state or region
// isn't listed", opens the typed-in form, and a federal register in the list
// is named under the select, as the field's hint (config/business_region.dart).
// Mirrors the web SDK's components/BusinessRegionField.tsx and the RN SDK's
// BusinessRegionField: the field's box with the pinned-map icon, the info
// button beside the label.

/// The country's registry regions; empty when it has a single register, and
/// also when the catalogue is unreachable ("do not ask" is the safe answer:
/// the register says so on its own).
Future<List<BusinessRegion>> loadBusinessRegions(
  WidgetRef ref,
  String country,
) async {
  if (country.isEmpty) return const [];
  try {
    final res = await ref
        .read(kYCNotifierProvider.notifier)
        .api
        .businessRegions(country);
    return res.regions;
  } catch (_) {
    return const [];
  }
}

class BusinessRegionSelect extends ConsumerStatefulWidget {
  final List<BusinessRegion> regions;

  const BusinessRegionSelect({super.key, required this.regions});

  @override
  ConsumerState<BusinessRegionSelect> createState() =>
      _BusinessRegionSelectState();
}

class _BusinessRegionSelectState extends ConsumerState<BusinessRegionSelect> {
  // Why a region at all: most registers are national. No hover on a phone,
  // so the info icon after the label shows the reason under it, and hides it.
  bool _hintShown = false;

  @override
  Widget build(BuildContext context) {
    final regions = widget.regions;
    if (regions.isEmpty) return const SizedBox.shrink();
    final region =
        ref.watch(kYCNotifierProvider.select((s) => s.businessSubdivisionCode));
    final notListed =
        ref.watch(kYCNotifierProvider.select((s) => s.businessRegionNotListed));
    final federal = federalRegion(regions);
    final colors = context.myazaColors;
    final label = context.verificationText('business.search.regionLabel');
    final hint = context.verificationText('business.search.regionHint');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: UiField(
        label: label,
        hint: federal == null
            ? null
            : context.verificationText('business.search.regionFederalHint',
                vars: {'name': federal.name}),
        // The label with its info button: the reason a region is asked.
        labelSlot: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Flexible(
                  child: ExcludeSemantics(
                      child: Text(label, style: context.myazaText.label)),
                ),
                const SizedBox(width: 6),
                Semantics(
                  button: true,
                  expanded: _hintShown,
                  label: label,
                  hint: hint,
                  excludeSemantics: true,
                  child: InkResponse(
                    onTap: () => setState(() => _hintShown = !_hintShown),
                    radius: 18,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: UiIcon(UiIcons.info,
                          size: 16, color: colors.textMuted),
                    ),
                  ),
                ),
              ],
            ),
            if (_hintShown)
              Text(hint,
                  style: context.myazaText.bodySmall
                      .copyWith(color: colors.textMuted)),
          ],
        ),
        child: UiSelect<String>(
          value: regionFieldValue(region, notListed),
          sheetTitle:
              context.verificationText('business.search.regionSheetTitle'),
          searchable: true,
          options: [
            for (final r in regions)
              UiSelectOption(value: r.code, label: r.name),
            UiSelectOption(
              value: kRegionNotListed,
              label:
                  context.verificationText('business.search.regionNotListed'),
              footer: true,
            ),
          ],
          onChanged: (value) =>
              ref.read(kYCNotifierProvider.notifier).setBusinessRegion(value),
        ),
      ),
    );
  }
}
