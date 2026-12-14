import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/theme.dart';
import '../config/verification_config.dart';
import '../i18n/language.dart' show kFallbackLanguage;
import '../i18n/language_pack.dart';
import '../i18n/languages.g.dart';
import '../i18n/text_scope.dart';
import '../providers/verification_provider.dart';
import '../utils/step_log.dart';
import 'icons/icons.dart';
import 'language_filter.dart';
import 'sheet_bar.dart' show UiSheetLargeTitle;
import 'themed_sheet.dart';
import 'ui_spinner.dart';

// ─── The language picker in the flow's header ────────────────────────────────
//
// On every screen but the full-screen cameras, shown when the workflow (or the
// app) sets `languageSelector`: a globe and the current language's code
// ("EN"), opening a searchable sheet of every language. A pick downloads its
// pack first (i18n/language_pack.dart), then becomes the flow's `language`
// (pickedFlowLanguageProvider), so every screen, the notifier's own messages
// and the layout direction follow it at once. Mirrors the React Native SDK's
// components/LanguagePicker.tsx.

/// The header's language button, so a test can find it.
const Key kLanguageButtonKey = Key('flow-language');

const SupportedLanguage _english = SupportedLanguage(
    code: 'en', english: 'English', native: 'English', rtl: false);

/// The language control in the flow's header: the current language's code
/// beside a globe, opening the sheet of every language.
class LanguageHeaderButton extends ConsumerStatefulWidget {
  const LanguageHeaderButton({super.key});

  @override
  ConsumerState<LanguageHeaderButton> createState() =>
      _LanguageHeaderButtonState();
}

class _LanguageHeaderButtonState extends ConsumerState<LanguageHeaderButton> {
  bool _pressed = false;

  Future<void> _open(SupportedLanguage current) async {
    final config = ref.read(verificationConfigProvider);
    final picked = await showUiSheet<String>(
      context,
      isScrollControlled: true,
      title: context.verificationText('welcome.language.title'),
      closeLabel: context.verificationText('welcome.language.close'),
      // The house hero header (user, 2026-12-12), as the Test IDs and camera
      // sheets: the globe in its rings and the large title scroll away under
      // the pinned bar, the search pins under it.
      heroIcon: UiIcons.globe,
      builder: (_) => _LanguageSheet(
        selected: current.code,
        load: (code) => _loadPack(config, code),
      ),
    );
    if (!mounted || picked == null || picked == current.code) return;
    // On the journey: "Changed the language from English to French".
    StepLog.recordLanguageChange(current.code, picked);
    ref.read(pickedFlowLanguageProvider.notifier).state = picked;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final code = flowLanguageOf(ref.watch(verificationConfigProvider));
    final current = kSupportedLanguages.firstWhere((l) => l.code == code,
        orElse: () => _english);
    final colour = colors.textDark.withValues(alpha: 0.8);
    return Semantics(
      key: kLanguageButtonKey,
      button: true,
      label: context.verificationText('welcome.language.change',
          vars: {'language': current.native}),
      excludeSemantics: true,
      onTap: () => _open(current),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () => _open(current),
        child: AnimatedScale(
          scale: _pressed ? 0.92 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          // The theme toggle's 40pt ghost button, widened to a pill for the
          // globe and the code.
          child: Container(
            height: 32,
            constraints: const BoxConstraints(minWidth: 40),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                UiIcon(UiIcons.globe, size: 16, color: colour),
                const SizedBox(width: 5),
                Text(
                  languageBadge(current.code),
                  maxLines: 1,
                  // The code reads left to right in a right-to-left flow too.
                  textDirection: TextDirection.ltr,
                  style: context.myazaText.label.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                    color: colour,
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

/// Puts [code]'s pack on the device before the flow switches to it, for at
/// most [kLanguagePackWait]: widgets read their words when they build, so the
/// words must be there first. English, or a pack already held, needs nothing.
Future<void> _loadPack(VerificationConfig config, String code) {
  if (code == kFallbackLanguage) return Future.value();
  final next = config.copyWith(language: code);
  return needsLanguagePack(next) ? preloadFlowLanguage(next) : Future.value();
}

class _LanguageSheet extends StatefulWidget {
  const _LanguageSheet({required this.selected, required this.load});

  final String selected;
  final Future<void> Function(String code) load;

  @override
  State<_LanguageSheet> createState() => _LanguageSheetState();
}

class _LanguageSheetState extends State<_LanguageSheet> {
  final _search = TextEditingController();
  String _query = '';

  /// The language whose pack is downloading, or null.
  String? _loading;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pick(String code) async {
    if (_loading != null) return;
    if (code == widget.selected) {
      Navigator.of(context).pop(code);
      return;
    }
    setState(() => _loading = code);
    await widget.load(code);
    if (mounted) Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    final media = MediaQuery.of(context);
    final rows = filterLanguages(kSupportedLanguages, _query);
    // The space above the keyboard, capped so the sheet stays a sheet (as the
    // country picker's).
    final available = media.size.height - media.viewInsets.bottom;
    final maxHeight = (available * 0.85).clamp(240.0, media.size.height * 0.6);

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          // One scrolling list: the hero and the title scroll away, the
          // search pins under the bar once it reaches the top so it is always
          // in reach, and the languages scroll under it.
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              const SliverToBoxAdapter(
                child: UiSheetLargeTitle(
                  padding: EdgeInsetsDirectional.fromSTEB(UiSpacing.lg, UiSpacing.xs, UiSpacing.lg, UiSpacing.md),
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _PinnedSearch(child: _searchRow(t('welcome.language.search'))),
              ),
              if (rows.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(UiSpacing.lg),
                    child: Text(
                      t('welcome.language.noMatch'),
                      textAlign: TextAlign.center,
                      style: context.myazaText.bodyMedium,
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, UiSpacing.lg),
                  sliver: SliverList.builder(
                    itemCount: rows.length,
                    itemBuilder: (_, i) {
                      final language = rows[i];
                      return _LanguageRow(
                        language: language,
                        isSelected: language.code == widget.selected,
                        loading: language.code == _loading,
                        onTap: _loading == null ? () => _pick(language.code) : null,
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The country picker's search: no box, a 44px row ruled off underneath.
  Widget _searchRow(String hint) {
    final colors = context.myazaColors;
    final style = context.myazaText.input;
    return Container(
      key: kLanguageSearchKey,
      height: 44,
      // 24 in, as the title above it.
      padding: const EdgeInsets.symmetric(horizontal: UiSpacing.lg),
      decoration: BoxDecoration(
        // Opaque: the languages scroll under it once it is pinned.
        color: colors.background,
        border: Border(bottom: BorderSide(color: colors.border, width: 0.5)),
      ),
      child: Row(
        children: [
          UiIcon(UiIcons.search, size: 16, color: colors.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              label: hint,
              child: TextField(
                controller: _search,
                autocorrect: false,
                style: style,
                cursorColor: colors.primary,
                decoration: InputDecoration.collapsed(
                  hintText: hint,
                  hintStyle: style.copyWith(color: colors.textMuted),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The search row, so a test can find it pinned.
const Key kLanguageSearchKey = Key('myaza-language-search');

/// The search, pinned under the sheet's bar once it reaches the top.
class _PinnedSearch extends SliverPersistentHeaderDelegate {
  const _PinnedSearch({required this.child});

  final Widget child;

  @override
  double get minExtent => 44;

  @override
  double get maxExtent => 44;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => child;

  @override
  bool shouldRebuild(_PinnedSearch oldDelegate) => oldDelegate.child != child;
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({
    required this.language,
    required this.isSelected,
    required this.loading,
    required this.onTap,
  });

  final SupportedLanguage language;
  final bool isSelected;

  /// This language's pack is downloading.
  final bool loading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final radius = BorderRadius.circular(UiRadius.xs);
    // The English name is a second line only where it says something new.
    final secondary =
        language.english != language.native ? language.english : null;
    // Each name is set in its own direction, so Arabic reads right to left in
    // an English list and Latin names left to right in an Arabic one, while
    // the column keeps to the flow's side.
    final ownDirection = language.rtl ? TextDirection.rtl : TextDirection.ltr;
    final align = Directionality.of(context) == TextDirection.rtl
        ? TextAlign.right
        : TextAlign.left;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: isSelected,
      button: true,
      label: secondary == null
          ? language.native
          : '${language.native}, $secondary',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: isSelected ? colors.backgroundSecondary : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          highlightColor: colors.backgroundSecondary,
          splashColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          language.native,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: ownDirection,
                          textAlign: align,
                          style: text.body.copyWith(
                            color: colors.textDark,
                            fontWeight:
                                isSelected ? FontWeight.w500 : FontWeight.w400,
                          ),
                        ),
                        if (secondary != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            secondary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodySmall
                                .copyWith(color: colors.textSecondary),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (loading) ...[
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: UiSpinner(color: colors.primary),
                    ),
                  ] else if (isSelected) ...[
                    const SizedBox(width: 12),
                    UiIcon(UiIcons.check, size: 18, color: colors.primary),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
