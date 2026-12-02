import 'package:flutter/material.dart';

import '../config/poa_subtypes.dart';
import '../config/proof_of_address.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../widgets/icons/icons.dart';
import '../widgets/sheet_parts.dart';

// ─── Proof of Address — the document kind ─────────────────────────────────────
//
// One row per kind with its documents in a short phrase and how recent it
// must be. The applicant picks the KIND; which document within it they
// uploaded (a water bill, a lease) the server's reader recognises (user
// decision 2026-11-07). One kind is picked because one document is uploaded:
// a radio group, with no heading (the kinds' names say what the choice is).
// Locked once a file is attached, so the kind cannot drift from the document
// already uploaded.
//
// Drawn as the chip intro's grouped card (background_ask_parts.dart; user,
// 2026-12-02): one soft card, a round tinted tile leading each row with the
// kind's glyph, a hairline between rows; the radio at the row's end, the
// chosen row lightly tinted, and how recent the kind must be riding on its
// name's own line (a small calendar and the period in the brand's colour, no
// fill), wrapping under a long name rather than squeezing it.
//
// The org's own name for the 'other' kind stands alone, without the generic
// documents under it: "Council tax letter" is not an insurance policy.
// Mirrors the web SDK's steps/PoaAcceptedDocuments and the RN twin.

/// One glyph per kind, the SAME names the web and RN maps carry.
UiIconData poaTypeIcon(PoaDocumentType type) => switch (type) {
      PoaDocumentType.utilityBill => UiIcons.zap,
      PoaDocumentType.bankStatement => UiIcons.landmark,
      PoaDocumentType.tenancyAgreement => UiIcons.house,
      PoaDocumentType.governmentDocument => UiIcons.stamp,
      PoaDocumentType.other => UiIcons.fileText,
    };

/// A kind's validity, as a tinted chip: a calendar and "3 months" in the
/// brand's colour (the accepted documents sheet; 2026-12-02).
class PoaValidityChip extends StatelessWidget {
  final String label;

  const PoaValidityChip({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: SheetTint.note),
        borderRadius: BorderRadius.circular(UiRadius.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          UiIcon(UiIcons.calendar, size: 12, color: colors.primary),
          const SizedBox(width: 5),
          Text(
            label,
            style: context.myazaText.bodySmall.copyWith(
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w600,
              color: colors.primary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class PoaKindList extends StatelessWidget {
  final List<PoaDocumentType> kinds;
  final PoaDocumentType value;
  final ValueChanged<PoaDocumentType> onChanged;
  final bool enabled;
  final ProofOfAddressConfig poa;
  final String Function(PoaDocumentType) labelFor;

  /// The flow's text language, which joins each kind's documents with its
  /// own "or".
  final String? language;

  const PoaKindList({
    super.key,
    required this.kinds,
    required this.value,
    required this.onChanged,
    required this.poa,
    required this.labelFor,
    this.enabled = true,
    this.language,
  });

  @override
  Widget build(BuildContext context) {
    return SheetCard(
      children: [
        for (var i = 0; i < kinds.length; i++) ...[
          if (i > 0) const SheetHairline(),
          _KindRow(
            key: ValueKey(kinds[i]),
            kind: kinds[i],
            checked: kinds[i] == value,
            enabled: enabled,
            poa: poa,
            label: labelFor(kinds[i]),
            language: language,
            onTap: () => onChanged(kinds[i]),
          ),
        ],
      ],
    );
  }
}

/// How recent a kind must be, on its name's line: a small calendar and the
/// period in the brand's colour, no fill (2026-12-02).
class PoaPeriodMark extends StatelessWidget {
  const PoaPeriodMark({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        UiIcon(UiIcons.calendar, size: 12, color: colors.primary),
        const SizedBox(width: 4),
        Text(
          label,
          style: context.myazaText.bodySmall.copyWith(
            fontSize: 12,
            height: 16 / 12,
            fontWeight: FontWeight.w600,
            color: colors.primary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _KindRow extends StatelessWidget {
  final PoaDocumentType kind;
  final bool checked;
  final bool enabled;
  final ProofOfAddressConfig poa;
  final String label;
  final String? language;
  final VoidCallback onTap;

  const _KindRow({
    super.key,
    required this.kind,
    required this.checked,
    required this.enabled,
    required this.poa,
    required this.label,
    required this.onTap,
    this.language,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final t = context.verificationText;
    final renamedOther = kind == PoaDocumentType.other &&
        (poa.otherLabel?.trim().isNotEmpty ?? false);
    final summary = renamedOther
        ? null
        : poaKindSummary(kind, poa.documentSubtypes, t, language: language);
    final period = poaPeriodLabel(poaKindDays(poa, kind), t);
    final tint = colors.primary.withValues(alpha: SheetTint.outerRing);

    final row = Padding(
      padding: const EdgeInsets.all(UiSpacing.md),
      child: Row(
        children: [
          SheetTile(icon: poaTypeIcon(kind)),
          const SizedBox(width: UiSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // The period rides on the name's own line (user, 2026-12-02):
                // a chip under the examples made every row taller.
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 2,
                  children: [
                    Text(label, style: text.heading3.copyWith(color: colors.textDark)),
                    PoaPeriodMark(label: period),
                  ],
                ),
                if (summary != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall.copyWith(color: colors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: UiSpacing.md),
          SheetRadio(on: checked),
        ],
      ),
    );

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: checked,
      enabled: enabled,
      button: true,
      label: [label, summary, period].whereType<String>().join(', '),
      excludeSemantics: true,
      child: Opacity(
        opacity: !enabled && !checked ? 0.5 : 1,
        child: Material(
          color: checked ? tint : Colors.transparent,
          child: InkWell(
            onTap: enabled ? onTap : null,
            highlightColor: tint,
            splashColor: Colors.transparent,
            child: row,
          ),
        ),
      ),
    );
  }
}
