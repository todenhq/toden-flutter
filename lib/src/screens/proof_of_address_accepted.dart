import 'package:flutter/material.dart';

import '../config/poa_subtypes.dart';
import '../config/proof_of_address.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../widgets/icons/icons.dart';
import '../widgets/sheet_parts.dart';
import '../widgets/themed_sheet.dart';
import 'proof_of_address_kinds.dart';
import '../widgets/sheet_bar.dart';

// ─── Proof of Address — "See accepted documents" ─────────────────────────────
//
// A link that opens every document the workflow accepts, kind by kind, with
// how recent each kind must be; the kind picked on the step is marked. What
// the document must show (name, address, how recent) is the step's own
// description, so it is not repeated. The house sheet (showUiSheet): from the
// bottom, dragged down or closed to dismiss, its body scrolling under the
// handle. Mirrors the web SDK's steps/PoaRequirements and PoaAcceptedSheet.

class PoaAcceptedLink extends StatelessWidget {
  final List<PoaDocumentType> kinds;
  final PoaDocumentType selected;
  final ProofOfAddressConfig poa;
  final String Function(PoaDocumentType) labelFor;

  const PoaAcceptedLink({
    super.key,
    required this.kinds,
    required this.selected,
    required this.poa,
    required this.labelFor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(UiRadius.xs),
          onTap: () => showPoaAcceptedSheet(
            context,
            kinds: kinds,
            selected: selected,
            poa: poa,
            labelFor: labelFor,
          ),
          child: Padding(
            // A 44pt-tall target around a 12px line.
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                UiIcon(UiIcons.info, size: 14, color: colors.primary),
                const SizedBox(width: 6),
                Text(
                  context.verificationText('proofOfAddress.accepted.open'),
                  style: text.bodySmall.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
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

/// Opens the accepted documents sheet.
Future<void> showPoaAcceptedSheet(
  BuildContext context, {
  required List<PoaDocumentType> kinds,
  required PoaDocumentType selected,
  required ProofOfAddressConfig poa,
  required String Function(PoaDocumentType) labelFor,
}) =>
    showUiSheet<void>(
      context,
      isScrollControlled: true,
      title: context.verificationText('proofOfAddress.accepted.title'),
      description:
          context.verificationText('proofOfAddress.accepted.description'),
      builder: (_) => PoaAcceptedSheet(
        kinds: kinds,
        selected: selected,
        poa: poa,
        labelFor: labelFor,
      ),
    );

/// The sheet's body: one soft grouped card (the chip intro's language,
/// 2026-12-02): each kind's glyph in a round tinted tile, its period as a
/// chip and its documents ticked below; the kind picked on the step tinted.
class PoaAcceptedSheet extends StatelessWidget {
  final List<PoaDocumentType> kinds;
  final PoaDocumentType selected;
  final ProofOfAddressConfig poa;
  final String Function(PoaDocumentType) labelFor;

  const PoaAcceptedSheet({
    super.key,
    required this.kinds,
    required this.selected,
    required this.poa,
    required this.labelFor,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    final otherLabel = poa.otherLabel?.trim();
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        // The title and its line scroll first in the body, under the pinned
        // bar (2026-12-12). The card runs to the sheet's edges over the
        // body's sides (2026-12-11).
        child: SheetBodyPadding(
          padding: const EdgeInsets.fromLTRB(
              kSheetBodyInset, 0, kSheetBodyInset, UiSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const UiSheetLargeTitle(),
              SheetCard(
                children: [
                  for (var i = 0; i < kinds.length; i++)
                    Builder(builder: (context) {
                      final kind = kinds[i];
                      // The org's own name for 'other' stands alone.
                      final documents = kind == PoaDocumentType.other &&
                              (otherLabel?.isNotEmpty ?? false)
                          ? [otherLabel!]
                          : [
                              for (final s in acceptedPoaSubtypes(
                                  kind, poa.documentSubtypes))
                                t(poaSubtypeKey(s))
                            ];
                      final period = poaPeriodLabel(poaKindDays(poa, kind), t);
                      return SheetRow(
                        key: ValueKey(kind),
                        first: i == 0,
                        icon: poaTypeIcon(kind),
                        title: labelFor(kind),
                        selected: kind == selected,
                        semanticsLabel:
                            '${labelFor(kind)}, $period: ${documents.join(', ')}',
                        child:
                            _KindDetails(period: period, documents: documents),
                      );
                    }),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Under a kind's name in the sheet: its period as a tinted chip, then its
/// documents, ticked.
class _KindDetails extends StatelessWidget {
  final String period;
  final List<String> documents;

  const _KindDetails({required this.period, required this.documents});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        PoaValidityChip(label: period),
        const SizedBox(height: 4),
        for (final document in documents)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: UiIcon(UiIcons.check, size: 14, color: colors.primary),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(document,
                      style: text.bodySmall.copyWith(color: colors.textDark)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
