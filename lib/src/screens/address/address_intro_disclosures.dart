import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../widgets/icons/icons.dart';
import '../../i18n/text_scope.dart';
import '../../i18n/translate.dart' show TextFn;

// ─── The presence disclosures ────────────────────────────────────────────────
//
// The three plain-language statements a data protection review asks to see,
// as a SINGLE-OPEN accordion: one open at a time, all closed to start, each
// animating open rather than snapping. Split from the intro gate per the
// 200-line rule. Copy is a lockstep mirror of the web and RN SDKs.

class _Disclosure {
  final UiIconData icon;
  final String title;
  final String body;
  const _Disclosure(this.icon, this.title, this.body);
}

// Catalogue texts (a workflow may reword them); defaults in i18n/.
List<_Disclosure> _disclosuresFor(bool background, TextFn t) => [
      _Disclosure(
        UiIcons.circleHelp,
        t('address.intro.howItWorks.title'),
        t(background
            ? 'address.intro.howItWorks.body.background'
            : 'address.intro.howItWorks.body'),
      ),
      _Disclosure(UiIcons.slidersHorizontal, t('address.intro.control.title'),
          t('address.intro.control.body')),
      _Disclosure(UiIcons.shieldCheck, t('address.intro.privacy.title'),
          t('address.intro.privacy.body')),
    ];

class AddressIntroDisclosures extends StatefulWidget {
  /// The workflow opts into OS geofencing: the copy says the app can be closed.
  final bool background;

  const AddressIntroDisclosures({super.key, this.background = false});

  @override
  State<AddressIntroDisclosures> createState() =>
      _AddressIntroDisclosuresState();
}

class _AddressIntroDisclosuresState extends State<AddressIntroDisclosures> {
  int? _open;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final disclosures =
        _disclosuresFor(widget.background, context.verificationText);
    // The chip intro's soft grouped card (background_ask_parts.dart;
    // 2026-12-02): no border, a hairline between rows, a round tinted tile.
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surfaceSoft,
        borderRadius: BorderRadius.circular(UiRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < disclosures.length; i++)
            _DisclosureRow(
              disclosure: disclosures[i],
              open: _open == i,
              last: i == disclosures.length - 1,
              onTap: () => setState(() => _open = _open == i ? null : i),
            ),
        ],
      ),
    );
  }
}

class _DisclosureRow extends StatelessWidget {
  final _Disclosure disclosure;
  final bool open;
  final bool last;
  final VoidCallback onTap;

  const _DisclosureRow({
    required this.disclosure,
    required this.open,
    required this.last,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(bottom: BorderSide(color: colors.border, width: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            child: InkWell(
              onTap: onTap,
              highlightColor: colors.primary.withValues(alpha: 0x0F / 255),
              splashColor: Colors.transparent,
              child: Padding(
                padding: const EdgeInsets.all(UiSpacing.md),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0x24 / 255),
                        shape: BoxShape.circle,
                      ),
                      child: UiIcon(disclosure.icon,
                          size: 20, color: colors.primary),
                    ),
                    const SizedBox(width: UiSpacing.md),
                    Expanded(
                      child: Text(disclosure.title,
                          style:
                              text.heading3.copyWith(color: colors.textDark)),
                    ),
                    AnimatedRotation(
                      turns: open ? 0.5 : 0,
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOut,
                      child: UiIcon(UiIcons.chevronDown,
                          size: 16, color: colors.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // The body animates its height rather than snapping: the accordion
          // is the consent artefact, and a panel that jumps reads as a glitch
          // on the one screen that has to look considered.
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: open
                ? Padding(
                    // Under the title, past the 40pt tile and its gap.
                    padding: const EdgeInsetsDirectional.fromSTEB(
                        UiSpacing.md + 40 + UiSpacing.md,
                        0,
                        UiSpacing.md,
                        UiSpacing.md),
                    child: Text(
                      disclosure.body,
                      style: text.bodyMedium
                          .copyWith(color: colors.textSecondary, height: 1.5),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}
