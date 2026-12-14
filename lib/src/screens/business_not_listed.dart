import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../widgets/icons/icons.dart';
import '../widgets/sheet_parts.dart';

// ─── The way to a company the search does not have, and the way back ─────────
//
// Under the search, a card in the chip intro's language (widgets/
// sheet_parts.dart): a round tinted tile, "Not in the registry?" and a softer
// "Enter the details yourself.", and a chevron. It used to be a faint text
// link people missed. It opens the full details form straight away; on that
// form a small link leads back to the search. Mirrors the RN SDK's
// screens/BusinessNotListed.tsx and the web SDK's components/BusinessNotListed.tsx.

/// The "Not in the registry?" card under the search: one button.
class BusinessNotListedCard extends StatelessWidget {
  const BusinessNotListedCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final title = context.verificationText('business.search.notListedTitle');
    final body = context.verificationText('business.search.notListedBody');
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SheetCard(
        children: [
          SheetRow(
            first: true,
            icon: UiIcons.penLine,
            title: title,
            caption: body,
            semanticsLabel: '$title $body',
            trailing: UiIcon(UiIcons.chevronRight, size: 18, color: colors.textMuted),
            onTap: onTap,
          ),
        ],
      ),
    );
  }
}

/// On the typed-in form: back to the search, in the search box's own words.
class BusinessSearchInsteadLink extends StatelessWidget {
  const BusinessSearchInsteadLink({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    return Padding(
      padding: const EdgeInsets.only(bottom: UiSpacing.md),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(UiRadius.xs),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: UiSpacing.xs),
            // The icon stays beside the first line when the label wraps.
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: UiIcon(UiIcons.search, size: 14, color: colors.textSecondary),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    context.verificationText('business.search.placeholder'),
                    style: text.bodyMedium.copyWith(
                      fontWeight: FontWeight.w500,
                      color: colors.textSecondary,
                    ),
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
