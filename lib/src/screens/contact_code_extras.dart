import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../widgets/icons/icons.dart';
import '../widgets/whatsapp_icon.dart';

// ─── Contact verification: the code screen's small parts ────────────────────
//
// Ported from React Native (screens/ContactCodeStep.tsx, ResendPill.tsx; user,
// 2026-12-13): the channel's glyph for the hero and the card, the Sandbox and
// Development test-mode pill, and the small bordered pill that Resend and the
// other channel use right under the code cells, away from Verify code.

/// The channel's glyph in [color]: the WhatsApp mark, the message bubble, the
/// envelope.
Widget contactChannelGlyph(
    {required bool isPhone,
    required String shown,
    required Color color,
    double size = 20}) {
  if (!isPhone) return UiIcon(UiIcons.mail, size: size, color: color);
  return shown == 'whatsapp'
      ? WhatsAppIcon(color: color, size: size)
      : UiIcon(UiIcons.messageSquare, size: size, color: color);
}

/// Sandbox and Development: Core's test code as one slim pill in the brand
/// colour (user, 2026-12-13): the flask, "Test mode" in bold and the line, on
/// a faint primary tint with a 1px edge, fully rounded, at the start edge.
class ContactTestModePill extends StatelessWidget {
  final String code;
  const ContactTestModePill({super.key, required this.code});

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    final colors = context.myazaColors;
    final small = context.myazaText.bodySmall.copyWith(color: colors.primary);
    final title = t('contact.codeScreen.testModeTitle');
    final body =
        t('contact.codeScreen.testModeBody', vars: {'code': code});
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        key: const Key('contact-code-test-mode'),
        label: '$title. $body',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(
              vertical: UiSpacing.xs, horizontal: UiSpacing.sm),
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0x14 / 255),
            border: Border.all(color: colors.primary.withValues(alpha: 0x66 / 255)),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              UiIcon(UiIcons.flaskConical, size: 14, color: colors.primary),
              const SizedBox(width: UiSpacing.xs),
              Flexible(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: title,
                        style: small.copyWith(fontWeight: FontWeight.w700)),
                    const TextSpan(text: '  '),
                    TextSpan(text: body),
                  ]),
                  style: small,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The glyph leading a [ContactCodePill].
enum ContactPillGlyph { refresh, sms, whatsapp }

/// The small bordered pill under the code cells: the glyph and the words in
/// the primary colour, or muted while it cannot be pressed. 32 tall to the
/// eye, 44 by hit area.
class ContactCodePill extends StatelessWidget {
  final String label;
  final ContactPillGlyph glyph;

  /// Null: muted, not pressable.
  final VoidCallback? onTap;

  /// Tabular figures, so a ticking countdown holds its width.
  final bool tabular;

  /// A part of the label drawn in bold (the countdown's time; user, 2026-12-13).
  final String? bold;

  /// Names itself as a button. False where the caller draws the node (the
  /// engine's resend control keeps one node through every state).
  final bool semantics;

  const ContactCodePill({
    super.key,
    required this.label,
    required this.onTap,
    this.glyph = ContactPillGlyph.refresh,
    this.tabular = false,
    this.semantics = true,
    this.bold,
  });

  /// The label, with [bold] (when it is in it) drawn bold.
  Widget _labelText(TextStyle style) {
    final part = bold;
    final at = part == null ? -1 : label.lastIndexOf(part);
    if (part == null || at < 0) return Text(label, style: style);
    return Text.rich(
      TextSpan(style: style, children: [
        TextSpan(text: label.substring(0, at)),
        TextSpan(text: part, style: const TextStyle(fontWeight: FontWeight.w700)),
        TextSpan(text: label.substring(at + part.length)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final ready = onTap != null;
    final tint = ready ? colors.primary : colors.textSecondary;
    final style = context.myazaText.bodySmall.copyWith(
      color: tint,
      fontWeight: ready ? FontWeight.w600 : FontWeight.w400,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );
    final pill = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Container(
          constraints: const BoxConstraints(minHeight: 32),
          padding: const EdgeInsets.symmetric(horizontal: UiSpacing.sm + 2),
          decoration: BoxDecoration(
            border: Border.all(
                color: ready
                    ? colors.primary.withValues(alpha: 0x66 / 255)
                    : colors.border),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _glyph(tint),
              const SizedBox(width: UiSpacing.xs + 2),
              Flexible(child: _labelText(style)),
            ],
          ),
        ),
      ),
    );
    if (!semantics) return pill;
    return Semantics(
      button: true,
      enabled: ready,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: pill,
    );
  }

  Widget _glyph(Color color) => switch (glyph) {
        ContactPillGlyph.whatsapp => WhatsAppIcon(color: color, size: 14),
        ContactPillGlyph.sms =>
          UiIcon(UiIcons.messageSquare, size: 14, color: color),
        ContactPillGlyph.refresh =>
          UiIcon(UiIcons.refreshCcw, size: 14, color: color),
      };
}
