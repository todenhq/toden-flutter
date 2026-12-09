import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../services/mrz_parser.dart';
import 'icons/icons.dart';
import 'sheet_parts.dart';

// ─── Scanned identity card ────────────────────────────────────────────────────
//
// The document's details, shown back for checking against the printed page:
// before the read what the camera read, after it what the chip holds.
//
// Name and document number only: they are what a person checks; the dates
// were noise on a screen whose job is "is this the right document, yes or no".
//
// Drawn as the chip intro's grouped card (background_ask_parts.dart; user,
// 2026-12-02): one soft card, a round tinted tile leading each row, a hairline
// between rows, so the step's screens read as one. Each row says its label
// above its value in sentence case, and is one item to a screen reader
// ("Name, ..."). Mirrors the React Native SDK's screens/nfc/NfcScannedSummary.tsx.

/// Where the details came from: the photo page before the read, the chip after.
enum NfcDetailsSource { camera, chip }

class NfcScannedSummary extends StatelessWidget {
  final MrzScan scan;
  final NfcDetailsSource source;

  const NfcScannedSummary({super.key, required this.scan, this.source = NfcDetailsSource.camera});

  @override
  Widget build(BuildContext context) {
    final name = scan.displayName;
    final t = context.verificationText;
    final rows = <_Detail>[
      if (name.isNotEmpty)
        _Detail(
          UiIcons.user,
          t(source == NfcDetailsSource.chip
              ? 'nfc.summary.nameOnChip'
              : 'nfc.summary.name'),
          name,
        ),
      _Detail(UiIcons.idCard, t('nfc.summary.documentNumber'),
          scan.documentNumber,
          figures: true),
    ];
    return SheetCard(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SheetHairline(),
          _DetailRow(detail: rows[i]),
        ],
      ],
    );
  }
}

class _Detail {
  const _Detail(this.icon, this.label, this.value, {this.figures = false});

  final UiIconData icon;
  final String label;
  final String value;

  /// Evenly spaced figures, to check a number digit by digit.
  final bool figures;
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.detail});

  final _Detail detail;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    return Semantics(
      label: '${detail.label}, ${detail.value}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(UiSpacing.md),
        child: Row(
          children: [
            SheetTile(icon: detail.icon),
            const SizedBox(width: UiSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(detail.label, style: text.bodySmall.copyWith(color: colors.textSecondary)),
                  const SizedBox(height: 2),
                  Text(
                    detail.value,
                    // WRAPS rather than truncates: an ellipsis on the one
                    // field a person is checking defeats the confirmation.
                    style: text.heading3.copyWith(
                      color: colors.textDark,
                      letterSpacing: detail.figures ? 1 : null,
                      fontFeatures: detail.figures ? const [FontFeature.tabularFigures()] : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
