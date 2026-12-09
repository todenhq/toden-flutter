import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../services/nfc_reader.dart';
import 'nfc_read_ring.dart';
import 'themed_sheet.dart';
import 'icons/icons.dart';

// ─── NFC read sheet (Android) ─────────────────────────────────────────────────
//
// iOS puts its own system sheet over the app for the whole chip read and
// narrates it. Android has no system NFC UI at all, so this is the equivalent:
// a modal sheet that owns the screen while the chip is being read, says what is
// happening at each step, and — most importantly — makes it obvious that
// something IS happening. A silent screen during a chip read is what makes
// people lift the document, which aborts it.
//
// Once the chip is found the sheet shows the same read ring as the page
// (nfc_read_ring.dart; redesign 2026-12-02): one ring that fills, the step in
// plain words, and the tick once read, in place of a bar over a checklist.
//
// Deliberately dismissible. The read keeps running if it is swiped away (the
// step list stays on the page behind it), because trapping someone behind a
// sheet they cannot close is worse than letting them look at the screen under
// it.

/// Shows the reading sheet and returns a handle for closing it. Android-only —
/// iOS already has the system sheet, and two would fight.
Future<void> showNfcReadSheet(
  BuildContext context, {
  required ValueListenable<NfcReadStage> stage,
}) {
  // The flow's scope rides along: the sheet is a sibling route, so without it
  // the texts would read English and the layout the app's direction.
  final scope = flowScopeOf(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      // The same floating-card geometry as every other SDK sheet
      // (themed_sheet.dart): detached from the edges, system-sheet radius.
      final safeBottom = MediaQuery.paddingOf(sheetContext).bottom;
      return Padding(
        padding: EdgeInsets.fromLTRB(
          kUiSheetInset,
          0,
          kUiSheetInset,
          safeBottom > kUiSheetInset ? safeBottom : kUiSheetInset,
        ),
        child: inFlowScope(scope, _NfcReadSheet(stage: stage)),
      );
    },
  );
}

class _NfcReadSheet extends StatelessWidget {
  final ValueListenable<NfcReadStage> stage;

  const _NfcReadSheet({required this.stage});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;

    return ValueListenableBuilder<NfcReadStage>(
      valueListenable: stage,
      builder: (context, current, _) {
        final waiting = !nfcRingShowing(current);
        return Container(
          decoration: BoxDecoration(
            color: colors.background,
            // A floating card: all four corners, concentric with the device's
            // display — never the brand-scaled tokens (themed_sheet.dart).
            borderRadius: BorderRadius.circular(myazaSheetRadius(context)),
          ),
          padding: const EdgeInsets.fromLTRB(UiSpacing.lg, UiSpacing.sm,
              UiSpacing.lg, UiSpacing.lg),
          // No SafeArea: the float itself already clears the home indicator
          // (the outer Padding takes max(safeBottom, inset)), so an inner
          // inset would pad for it a second time inside the card.
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: myazaHandleColor(colors, light: colors.gray300),
                    borderRadius: BorderRadius.circular(UiRadius.full),
                  ),
                ),
              ),
              const SizedBox(height: UiSpacing.lg),
              if (waiting) ...[
                const _PulsingChipIcon(waiting: true),
                const SizedBox(height: UiSpacing.md),
                // Waiting is an instruction; once found, the ring reports.
                Text(
                  context.verificationText('nfc.sheet.holdToPhone'),
                  style: text.heading3,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: UiSpacing.xs),
                Text(
                  current.detailIn(context.verificationText),
                  style: text.bodyMedium.copyWith(color: colors.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ] else
                NfcReadRing(stage: current),
            ],
          ),
        );
      },
    );
  }
}

/// The chip icon, pulsing while the phone is still hunting for the tag and
/// steady once it has one — the difference between "keep moving it" and "hold
/// exactly there", which is the only thing the user can act on.
class _PulsingChipIcon extends StatelessWidget {
  final bool waiting;

  const _PulsingChipIcon({required this.waiting});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final icon = Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colors.primary50,
      ),
      child: UiIcon(UiIcons.nfc, size: 30, color: colors.primary),
    );

    if (!waiting) return Center(child: icon);
    return Center(
      child: icon
          .animate(onPlay: (c) => c.repeat())
          .scale(
            begin: const Offset(0.94, 0.94),
            end: const Offset(1.06, 1.06),
            duration: 900.ms,
            curve: Curves.easeInOut,
          )
          .then()
          .scale(
            begin: const Offset(1.06, 1.06),
            end: const Offset(0.94, 0.94),
            duration: 900.ms,
            curve: Curves.easeInOut,
          ),
    );
  }
}
