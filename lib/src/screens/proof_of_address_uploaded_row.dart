import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../widgets/country_flag.dart';
import '../config/document_card_geometry.dart' show kCardRingReach;
import '../widgets/document_card.dart';
import '../widgets/document_viewer.dart';
import '../widgets/icons/icons.dart';

// ─── Proof of Address — the uploaded card ─────────────────────────────────────
//
// After the upload: the person's own document, ticked, with what it is, where
// it is from, and Replace / Remove. A photo is shown as the card every
// captured document is (document_card.dart) and opens in the viewer (zoom,
// rotate, Replace to hand). The preview renders the in-memory bytes from the
// picker; a PDF (the SDK ships no PDF renderer) and a restored upload show a
// tilted document page instead.
// Drawn as the chip intro's cards are (background_ask_parts.dart; user,
// 2026-12-02): one soft card, the document and what it is above a hairline,
// and its two actions as the card's foot, Remove in the error colour.
// Mirrors the web SDK's steps/PoaUploadedCard and the RN twin.

class PoaUploadedCard extends StatelessWidget {
  final String? fileName;
  final String typeLabel;
  final Uint8List? previewBytes;
  final bool isPdf;

  /// The country the document is from, its flag before the kind.
  final String? country;

  final VoidCallback onReplace;
  final VoidCallback onRemove;

  const PoaUploadedCard({
    super.key,
    required this.fileName,
    required this.typeLabel,
    required this.previewBytes,
    required this.isPdf,
    required this.onReplace,
    required this.onRemove,
    this.country,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final t = context.verificationText;
    final name = (fileName?.trim().isNotEmpty ?? false) ? fileName! : typeLabel;

    return ClipRRect(
      borderRadius: BorderRadius.circular(UiRadius.lg),
      child: ColoredBox(
        color: colors.surfaceSoft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: UiSpacing.md, vertical: 20),
              child: Row(
                children: [
                  PoaPage(
                    bytes: isPdf ? null : previewBytes,
                    isPdf: isPdf,
                    label: typeLabel,
                    onReplace: onReplace,
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            const UiIcon(UiIcons.badgeCheck,
                                size: 16, color: UiColors.success),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                t('proofOfAddress.uploaded'),
                                style: text.bodySmall.copyWith(
                                  color: UiColors.success,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.heading3.copyWith(color: colors.textDark),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (country != null) ...[
                              UiCountryFlag(country: country, size: 16),
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              child: Text(
                                typeLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.bodySmall
                                    .copyWith(color: colors.textSecondary),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 0.5, thickness: 0.5, color: colors.border),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _Action(
                      icon: UiIcons.rotateCcw,
                      label: t('proofOfAddress.replace'),
                      onTap: onReplace,
                    ),
                  ),
                  VerticalDivider(
                      width: 0.5, thickness: 0.5, color: colors.border),
                  Expanded(
                    child: _Action(
                      icon: UiIcons.x,
                      label: t('proofOfAddress.remove'),
                      danger: true,
                      onTap: onRemove,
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

/// One half of the card's foot: Replace in the brand's colour, Remove in the
/// error colour, each 52pt tall.
class _Action extends StatelessWidget {
  final UiIconData icon;
  final String label;
  final bool danger;
  final VoidCallback onTap;

  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final tint = danger ? UiColors.error : colors.primary;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          highlightColor: danger
              ? colors.errorBg
              : colors.primary.withValues(alpha: 0x14 / 255),
          splashColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                UiIcon(icon, size: 16, color: tint),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: text.bodyMedium
                        .copyWith(color: tint, fontWeight: FontWeight.w600),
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

/// The uploaded document: a photo as the document card, tappable to see it in
/// the viewer; a PDF or a restored upload as a tilted page. Ticked either way.
class PoaPage extends StatelessWidget {
  final Uint8List? bytes;
  final bool isPdf;
  final String label;
  final VoidCallback? onReplace;

  const PoaPage({
    super.key,
    required this.bytes,
    required this.isPdf,
    required this.label,
    this.onReplace,
  });

  static const double width = 116;
  static const double height = 150;

  @override
  Widget build(BuildContext context) {
    final data = bytes;
    if (data == null) {
      return _ticked(
          context, Transform.rotate(angle: -0.035, child: _placeholderPage()));
    }
    final image = MemoryImage(data);
    final t = context.verificationText;
    return _ticked(
      context,
      SizedBox(
        width: width + kCardRingReach * 2,
        child: DocumentCard(
          image: image,
          aspect: width / height,
          semanticLabel:
              t('proofOfAddress.previewLabel', vars: {'document': label}),
          fallback: _placeholder(),
          onOpen: () => openDocumentViewer(context, pages: [
            DocumentViewerPage(
              label: label,
              image: image,
              aspect: width / height,
              actionLabel: t('proofOfAddress.replace'),
              onAction: onReplace,
            ),
          ]),
        ),
      ),
      // The tick sits on the card's corner, inside the ring.
      inset: kCardRingReach,
    );
  }

  Widget _ticked(BuildContext context, Widget child, {double inset = 0}) {
    final colors = context.myazaColors;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        PositionedDirectional(
          end: inset - 8,
          bottom: inset - 8,
          child: IgnorePointer(
            child: Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: UiColors.success,
                shape: BoxShape.circle,
                border: Border.all(color: colors.surfaceSoft, width: 4),
              ),
              child: const UiIcon(UiIcons.check, size: 14, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }

  /// A PDF, or a restored upload with no picture: a blank page.
  Widget _placeholderPage() => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.10),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: _placeholder(),
        ),
      );

  Widget _placeholder() => Container(
        color: const Color(0xFFF9FAFB),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const UiIcon(UiIcons.fileText, size: 32, color: Color(0xFF6B7280)),
            if (isPdf) ...[
              const SizedBox(height: 6),
              const Text(
                'PDF',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                  color: Color(0xFF6B7280),
                ),
              ),
            ],
          ],
        ),
      );
}
