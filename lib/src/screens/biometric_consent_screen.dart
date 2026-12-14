import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/biometric_consent.dart';
import '../config/theme.dart';
import '../widgets/background_ask_parts.dart' show AskHero;
import '../widgets/icons/icons.dart';
import '../widgets/sheet_parts.dart';
import '../widgets/ui_alert.dart';
import '../widgets/ui_button.dart';

/// One glyph per paragraph: what is collected, why, who sees it, how long it is kept.
const List<UiIconData> _paragraphIcons = [
  UiIcons.scanFace,
  UiIcons.shieldCheck,
  UiIcons.building2,
  UiIcons.timer,
];

/// The biometric consent screen, before the flow's first face capture when
/// the server says this session must ask (biometric_consent_gate.dart). Laid
/// out as the chip intro is (nfc_intro_view.dart): the face in two soft rings,
/// the title, the text as one soft grouped card, then the policy link and ONE
/// button. No checkbox and no decline: agreeing is the only action, and the
/// flow's own close is the way out.
class BiometricConsentScreen extends StatelessWidget {
  const BiometricConsentScreen({
    super.key,
    required this.copy,
    required this.policyUrl,
    required this.sending,
    required this.errorMessage,
    required this.onAgree,
  });

  final BiometricConsentCopy copy;
  final String? policyUrl;
  final bool sending;

  /// A failed agreement, retryable with the same button.
  final String? errorMessage;
  final VoidCallback onAgree;

  /// A failure is swallowed: the policy not opening must never block the flow.
  Future<void> _openPolicy(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      // no-op
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final url = policyUrl;
    final error = errorMessage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: UiSpacing.md),
            const AskHero(icon: UiIcons.scanFace).animate().fadeIn(duration: 300.ms),
            const SizedBox(height: UiSpacing.md),
            Semantics(header: true, child: Text(copy.title, style: text.heading2)),
            const SizedBox(height: UiSpacing.lg),
            SheetCard(
              children: [
                for (var i = 0; i < copy.paragraphs.length; i++) ...[
                  if (i > 0) const SheetHairline(),
                  Padding(
                    padding: const EdgeInsets.all(UiSpacing.md),
                    child: Row(
                      children: [
                        ExcludeSemantics(
                          child: SheetTile(icon: _paragraphIcons[i % _paragraphIcons.length]),
                        ),
                        const SizedBox(width: UiSpacing.md),
                        Expanded(
                          child: Text(
                            copy.paragraphs[i],
                            style: text.bodyMedium.copyWith(color: colors.textDark),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ],
        ).animate(delay: 120.ms).fadeIn(duration: 350.ms),
        const SizedBox(height: UiSpacing.lg),
        if (url != null) ...[
          Semantics(
            link: true,
            child: InkWell(
              onTap: () => _openPolicy(url),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: UiSpacing.sm),
                child: Text(
                  copy.policyLink,
                  style: text.bodyMedium.copyWith(color: colors.primary, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
          const SizedBox(height: UiSpacing.sm),
        ],
        if (error != null) ...[
          Semantics(liveRegion: true, child: UiAlert.error(title: error)),
          const SizedBox(height: UiSpacing.md),
        ],
        UiButton(label: copy.agree, onPressed: onAgree, isLoading: sending),
      ],
    );
  }
}
