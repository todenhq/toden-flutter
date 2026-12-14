import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'themed_sheet.dart';
import 'icons/icons.dart';
import 'ui_field.dart';

// ─── Select ───────────────────────────────────────────────────────────────────
//
// A themed select field that opens its options as a BOTTOM SHEET instead of
// Material's floating menu. Two reasons: the popup menu is a separate route so
// it never inherits the SDK palette (it renders light over a dark flow), and a
// sheet with full-width rows is the right target size on a phone.
//
// Use this for every option list in the flow — questionnaire selects, currency
// pickers, document types.

class UiSelectOption<T> {
  final T value;
  final String label;

  /// Optional icon/flag shown before the label (field and sheet row alike).
  final Widget? leading;

  /// What the closed field shows before the label instead of [leading], when
  /// the sheet's is too big for the field (a bank's logo). Mirrors the RN
  /// SDK's `selectedLeading`.
  final Widget? selectedLeading;

  /// Secondary line under the label, shown in the SHEET only — the collapsed
  /// field stays as short as its label. Currency codes need it: "GHS" and
  /// "GMD" are one letter apart and mean different money.
  final String? description;

  /// A last choice set apart after a hairline, offered whatever the search
  /// ("My state or region isn't listed"). Mirrors the RN SDK's `footer`.
  final bool footer;

  const UiSelectOption({
    required this.value,
    required this.label,
    this.leading,
    this.selectedLeading,
    this.description,
    this.footer = false,
  });
}

class UiSelect<T> extends StatelessWidget {
  final T? value;
  final List<UiSelectOption<T>> options;
  final ValueChanged<T> onChanged;

  /// Shown when nothing is selected yet.
  /// The placeholder; null reads "Select an option" in the flow's language.
  final String? hint;

  /// Sheet header; falls back to [hint].
  final String? sheetTitle;

  final bool enabled;

  /// Narrow variant used for inline pickers (e.g. a currency beside an amount)
  /// — shrinks to its content instead of filling the row.
  final bool compact;

  /// Pin a search field to the top of the sheet, filtering options by label —
  /// for lists too long to scroll (the every-ISO-country selects). Mirrors the
  /// RN SDK's `searchable`.
  final bool searchable;

  const UiSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hint,
    this.sheetTitle,
    this.enabled = true,
    this.compact = false,
    this.searchable = false,
  });

  UiSelectOption<T>? get _selected {
    for (final o in options) {
      if (o.value == value) return o;
    }
    return null;
  }

  String _hint(BuildContext context) =>
      hint ?? context.verificationText('general.select.placeholder');

  Future<void> _open(BuildContext context) async {
    if (!enabled || options.isEmpty) return;
    final hint = _hint(context);
    final picked = await showUiSheet<T>(
      context,
      isScrollControlled: true,
      // What is being picked, in the house sheet header.
      title: sheetTitle ?? hint,
      // The select keeps its own style, sheet header included (user,
      // 2026-12-02).
      classicHeader: true,
      builder: (sheetContext) => _OptionsSheet<T>(
        options: options,
        selected: value,
        searchable: searchable,
      ),
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final selected = _selected;
    final label = selected?.label;
    final hint = _hint(context);
    // Inside a UiField the field's box draws the edge and the states, and a
    // tap anywhere on it opens the sheet (the web SDK's select in its Field).
    final inField = UiFieldScope.maybeOf(context);
    if (inField != null) {
      inField.setActivate(enabled ? () => _open(context) : null);
      return Semantics(
        button: true,
        enabled: enabled,
        label: '${inField.semanticLabel}, ${label ?? hint}',
        hint: inField.semanticHint,
        onTap: enabled ? () => _open(context) : null,
        excludeSemantics: true,
        child: InkWell(
          onTap: enabled ? () => _open(context) : null,
          child: SizedBox(
            // Fills the box's height (48 less its border): the whole row is
            // the touch target.
            height: UiSizing.inputHeight - 2,
            child: Opacity(
              opacity: enabled ? 1 : 0.6,
              child: Row(
                children: [
                  if ((selected?.selectedLeading ?? selected?.leading)
                      case final Widget lead) ...[
                    lead,
                    const SizedBox(width: UiSpacing.sm),
                  ],
                  Expanded(
                    child: Text(
                      label ?? hint,
                      overflow: TextOverflow.ellipsis,
                      style: label == null
                          ? text.input.copyWith(color: colors.textMuted)
                          : text.input,
                    ),
                  ),
                  const SizedBox(width: UiSpacing.sm),
                  UiIcon(UiIcons.chevronsUpDown,
                      size: 16,
                      color: colors.textDark.withValues(alpha: 0.5)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final field = Container(
      // One fixed height, the inputs' (the web select is h-12 too), so the
      // field never grows when a value with a logo is picked (a bank).
      height: compact ? null : UiSizing.inputHeight,
      padding: EdgeInsets.symmetric(
        horizontal: UiSpacing.md,
        vertical: compact ? 12 : 0,
      ),
      decoration: BoxDecoration(
        color: enabled ? colors.background : colors.backgroundSecondary,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(UiRadius.sm),
      ),
      child: Row(
        mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
        children: [
          if ((selected?.selectedLeading ?? selected?.leading) case final Widget lead) ...[
            lead,
            const SizedBox(width: UiSpacing.sm),
          ],
          compact
              ? Text(label ?? hint, style: text.label)
              : Expanded(
                  child: Text(
                    label ?? hint,
                    overflow: TextOverflow.ellipsis,
                    style: label == null
                        ? text.label.copyWith(color: colors.textMuted)
                        : text.label,
                  ),
                ),
          const SizedBox(width: UiSpacing.sm),
          // The web SDK's up-and-down arrows at half strength, not a caret.
          UiIcon(UiIcons.chevronsUpDown, size: 16, color: colors.textDark.withValues(alpha: 0.5)),
        ],
      ),
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? () => _open(context) : null,
        borderRadius: BorderRadius.circular(UiRadius.sm),
        child: field,
      ),
    );
  }
}

class _OptionsSheet<T> extends StatefulWidget {
  final List<UiSelectOption<T>> options;
  final T? selected;
  final bool searchable;

  const _OptionsSheet({
    required this.options,
    required this.selected,
    this.searchable = false,
  });

  @override
  State<_OptionsSheet<T>> createState() => _OptionsSheetState<T>();
}

class _OptionsSheetState<T> extends State<_OptionsSheet<T>> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final selected = widget.selected;

    final normalized = _query.trim().toLowerCase();
    final visible = widget.searchable && normalized.isNotEmpty
        ? widget.options
            .where((o) => o.footer || o.label.toLowerCase().contains(normalized))
            .toList(growable: false)
        : widget.options;

    // A searchable sheet holds its height as the results narrow and keeps its
    // list above the keyboard, so the results stay in sight while typing
    // (user report 2026-11-28: one bank left sank the RN sheet behind the
    // keys). The body grows by the keyboard's height and pads it out, which
    // lifts the card's visible part clear of the keys. A plain sheet still
    // shrinks to its options.
    final media = MediaQuery.of(context);
    final keyboard = widget.searchable ? media.viewInsets.bottom : 0.0;
    final statusBar = MediaQueryData.fromView(View.of(context)).padding.top;
    const headerAllowance = 96.0;
    final listRoom = math.max(
      160.0,
      math.min(
        media.size.height * 0.6,
        media.size.height - statusBar - kUiSheetTopGap - headerAllowance - keyboard,
      ),
    );
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        // Long option lists stay inside the sheet and scroll.
        constraints: widget.searchable
            ? BoxConstraints.tightFor(height: listRoom + keyboard)
            : BoxConstraints(maxHeight: media.size.height * 0.6),
        child: Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: Column(
          mainAxisSize: widget.searchable ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.searchable)
              // Pinned above the list, so it stays put while results scroll.
              // The country picker's search row (dial_code_picker.dart; user,
              // 2026-12-02): a plain 44pt row with a hairline under it.
              Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: colors.border, width: 0.5)),
                ),
                child: Row(
                  children: [
                    UiIcon(UiIcons.search, size: 16, color: colors.textSecondary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _search,
                        autofocus: false,
                        autocorrect: false,
                        style: text.input,
                        cursorColor: colors.primary,
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration.collapsed(
                          hintText: context.verificationText('general.select.search'),
                          hintStyle: text.input.copyWith(color: colors.textMuted),
                        ),
                      ),
                    ),
                    if (_query.isNotEmpty)
                      Semantics(
                        button: true,
                        label: context.verificationText('general.select.clearSearch'),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() {
                            _search.clear();
                            _query = '';
                          }),
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: Center(
                              child: UiIcon(UiIcons.x, size: 14, color: colors.textSecondary),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (visible.every((o) => o.footer))
              Padding(
                padding: const EdgeInsets.all(UiSpacing.md),
                child: Text(
                  context.verificationText('general.select.noMatches'),
                  textAlign: TextAlign.center,
                  style: text.bodySmall.copyWith(color: colors.textMuted),
                ),
              ),
            Flexible(
              fit: widget.searchable ? FlexFit.tight : FlexFit.loose,
              child: ListView.builder(
                shrinkWrap: !widget.searchable,
                // The country picker's list padding (the web's p-1.5, pb-6).
                padding: const EdgeInsets.fromLTRB(6, 6, 6, UiSpacing.lg),
                itemCount: visible.length,
                itemBuilder: (context, i) {
                  final option = visible[i];
                  final isSelected = option.value == selected;
                  final corner = BorderRadius.circular(UiRadius.xs);
                  // The country picker's row (DialCodeRow; user, 2026-12-02):
                  // 56pt, rounded, the current answer filled rather than
                  // ticked, a fill under the finger too.
                  final row = Semantics(
                    inMutuallyExclusiveGroup: true,
                    checked: isSelected,
                    child: Material(
                      color: isSelected ? colors.backgroundSecondary : Colors.transparent,
                      borderRadius: corner,
                      child: InkWell(
                        onTap: () => Navigator.of(context).pop(option.value),
                        borderRadius: corner,
                        highlightColor: colors.backgroundSecondary,
                        splashColor: Colors.transparent,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 56),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          child: Row(
                            children: [
                              if (option.leading != null) ...[
                                option.leading!,
                                const SizedBox(width: 12),
                              ],
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      option.label,
                                      style: text.body.copyWith(
                                        color: colors.textDark,
                                        fontWeight: isSelected ? FontWeight.w500 : FontWeight.w400,
                                      ),
                                    ),
                                    if (option.description != null)
                                      Text(
                                        option.description!,
                                        style: text.bodySmall.copyWith(
                                          color: colors.textSecondary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                  if (!option.footer || i == 0) return row;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        height: 0.5,
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        color: colors.border,
                      ),
                      row,
                    ],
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
}
