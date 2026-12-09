import 'dart:convert';
import '../nfc/dg2_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Uint8List;

import '../config/theme.dart';
import '../nfc/emrtd_dg1.dart';
import '../services/mrz_parser.dart';
import '../widgets/nfc_scanned_summary.dart';
import '../i18n/text_scope.dart';
import '../widgets/icons/icons.dart';
import '../widgets/staggered_reveal.dart';
import '../widgets/ui_button.dart';

// ─── NFC step — presentational parts ──────────────────────────────────────────

/// "Chip read". The read is otherwise invisible (no shutter, no preview), so
/// without an explicit success state the step simply disappears and the user
/// can't tell it worked.
///
/// Redesigned 2026-12-02 with the read ring: the chip's own photo ringed in
/// the success colour with the tick riding on it, a plain title, the details
/// as the chip intro's grouped card, an incomplete read said as an alert, and
/// Continue below. Mirrors the React Native SDK's screens/nfc/NfcSuccessPanel.tsx.
/// The haptic that lands the read is felt with the ring's tick, before this.
class NfcSuccessPanel extends StatefulWidget {
  /// The CAMERA's read of the MRZ. A fallback for display only — see
  /// [dg1Base64], which supersedes it whenever the chip supplied one.
  final MrzScan? scan;

  /// Base64 DG1 — the chip's own MRZ, signed by the issuing state. Preferred
  /// over [scan] for everything shown on this screen.
  final String? dg1Base64;

  /// Base64 DG2 — the chip's own portrait. Shown when this platform can decode
  /// it: the read is otherwise invisible, and the government's photo of the
  /// holder appearing on screen is the plainest possible evidence it worked.
  final String? dg2Base64;

  /// True when the chip opened but its signed security object didn't come
  /// back — the read succeeded, but authenticity can't be established from it.
  final bool missingSod;

  final VoidCallback onContinue;

  /// Scan again: offered only on an incomplete read.
  final VoidCallback? onRetry;

  /// The chosen ID as it reads mid-sentence ("passport"): "These details come
  /// from your passport’s secure chip" (2026-12-08).
  final String documentWord;

  const NfcSuccessPanel({
    super.key,
    this.documentWord = 'document',
    this.scan,
    this.dg1Base64,
    this.dg2Base64,
    this.missingSod = false,
    required this.onContinue,
    this.onRetry,
  });

  @override
  State<NfcSuccessPanel> createState() => _NfcSuccessPanelState();
}

class _NfcSuccessPanelState extends State<NfcSuccessPanel> {
  Uint8List? _portrait;

  @override
  void initState() {
    super.initState();
    _loadPortrait();
  }

  /// Best-effort: most chips store the portrait as JPEG 2000, which iOS decodes
  /// and Android does not. No preview is never an error — the read stands on
  /// its own, and the panel simply shows the chip's mark instead.
  Future<void> _loadPortrait() async {
    final encoded = widget.dg2Base64;
    if (encoded == null) return;
    try {
      final bytes = await decodeDg2Portrait(base64.decode(encoded));
      if (mounted && bytes != null) setState(() => _portrait = bytes);
    } catch (_) {
      // Malformed DG2 — the chip data is still submitted and checked server-side.
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    // Once the chip has been read, IT is the source — see nfc/emrtd_dg1.dart.
    // The camera scan stays as the fallback for a chip whose DG1 we could not
    // parse, so a read that otherwise worked still shows something.
    final chip = parseDg1(widget.dg1Base64);
    final holder = chip ?? widget.scan;

    return Padding(
      padding: const EdgeInsets.only(top: UiSpacing.lg),
      child: StaggeredReveal(
        children: [
          Center(child: _ChipPortrait(bytes: _portrait)),
          const SizedBox(height: UiSpacing.lg),
          Semantics(
            header: true,
            child: Text(context.verificationText('nfc.screen.read.title'),
                style: text.heading1, textAlign: TextAlign.center),
          ),
          const SizedBox(height: UiSpacing.sm),
          // The name is not repeated here: the card below shows it.
          Text(
            holder != null
                ? context.verificationText('nfc.screen.read.detailsFromChip',
                    vars: {'document': widget.documentWord})
                : context.verificationText('nfc.screen.read.chipRead',
                    vars: {'document': widget.documentWord}),
            style: text.bodyMedium.copyWith(color: colors.textSecondary),
            textAlign: TextAlign.center,
          ),
          // Said plainly rather than hidden: without the signed security
          // object the server cannot verify the chip data against the issuer,
          // so the read is worth materially less, and only the person can
          // retry it.
          if (widget.missingSod) ...[
            const SizedBox(height: UiSpacing.md),
            const _MissingSodNotice(),
          ],
          // What was read, shown back: the same card the screen before the
          // read shows, now with the chip's own values, a stronger check.
          if (holder != null) ...[
            const SizedBox(height: UiSpacing.xl),
            NfcScannedSummary(
              scan: holder,
              source: chip != null
                  ? NfcDetailsSource.chip
                  : NfcDetailsSource.camera,
            ),
          ],
          const SizedBox(height: UiSpacing.xl),
          UiButton(
            label: context.verificationText('common.continue'),
            onPressed: widget.onContinue,
          ),
          if (widget.missingSod && widget.onRetry != null) ...[
            const SizedBox(height: UiSpacing.sm),
            UiButton.ghost(
                label: context.verificationText('nfc.screen.read.scanAgain'),
                onPressed: widget.onRetry),
          ],
        ],
      ),
    );
  }
}

/// Portrait ring's diameter. Large enough to read a face at arm's length.
const double _portraitSize = 140;

/// The space between the ring and the photo.
const double _ringGap = 4;

/// The success mark overlapping its lower-right corner.
const double _badgeSize = 36;

/// The chip's own portrait: the issuing government's photo of the holder, a
/// far stronger confirmation than a tick. Ringed, with the tick riding on it,
/// so the screen says "read" and "this is who it says" at once. Without a
/// renderable portrait (most chips store JPEG 2000) the chip's mark at the
/// same size, so the layout does not jump.
class _ChipPortrait extends StatelessWidget {
  final Uint8List? bytes;

  const _ChipPortrait({required this.bytes});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    const outer = _portraitSize + 2 * _ringGap;
    const inner = _portraitSize - 2 * _ringGap;
    final photo = bytes;
    return SizedBox(
      key: const Key('nfc-chip-portrait'),
      width: outer,
      height: outer,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Container(
            width: outer,
            height: outer,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                  color: UiColors.success.withValues(alpha: 0x66 / 255),
                  width: 2),
            ),
          ),
          if (photo != null)
            Semantics(
              image: true,
              label: context.verificationText('nfc.screen.read.photoLabel'),
              child: ClipOval(
                child: Image.memory(photo,
                    fit: BoxFit.cover, width: inner, height: inner),
              ),
            )
          else
            Container(
              width: inner,
              height: inner,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0x14 / 255),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: UiIcon(UiIcons.nfc, size: 48, color: colors.primary),
            ),
          // Punched out of the portrait rather than floating over it.
          PositionedDirectional(
            end: 2,
            bottom: 2,
            child: Container(
              width: _badgeSize,
              height: _badgeSize,
              decoration: BoxDecoration(
                color: UiColors.success,
                shape: BoxShape.circle,
                border: Border.all(color: colors.background, width: 3),
              ),
              alignment: Alignment.center,
              child: const UiIcon(UiIcons.check, size: 18, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown when the chip opened but its security file didn't arrive: the read
/// is real, the authenticity claim isn't. An alert, with an icon and words.
class _MissingSodNotice extends StatelessWidget {
  const _MissingSodNotice();

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(UiSpacing.md),
        decoration: BoxDecoration(
          color: colors.warningBg,
          borderRadius: BorderRadius.circular(UiRadius.md),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const UiIcon(UiIcons.triangleAlert,
                size: 18, color: UiColors.warning),
            const SizedBox(width: UiSpacing.sm),
            Expanded(
              child: Text(
                context.verificationText('nfc.screen.read.missingSecurity'),
                style: text.bodySmall.copyWith(color: colors.textDark),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
