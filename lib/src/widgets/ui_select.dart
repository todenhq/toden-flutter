import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config/theme.dart';
import 'themed_sheet.dart';
import 'icons/icons.dart';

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

  const UiSelectOption({
    required this.value,
    required this.label,
    this.leading,
    this.selectedLeading,
    this.description,
  });
}

class UiSelect<T> extends StatelessWidget {
  final T? value;
  final List<UiSelectOption<T>> options;
  final ValueChanged<T> onChanged;

  /// Shown when nothing is selected yet.
  final String hint;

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
    this.hint = 'Select an option',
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

  Future<void> _open(BuildContext context) async {
    if (!enabled || options.isEmpty) return;
    final picked = await showUiSheet<T>(
      context,
      isScrollControlled: true,
      // What is being picked, in the house sheet header.
      title: sheetTitle ?? hint,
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
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final selected = widget.selected;

    final normalized = _query.trim().toLowerCase();
    final visible = widget.searchable && normalized.isNotEmpty
        ? widget.options
            .where((o) => o.label.toLowerCase().contains(normalized))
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
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  UiSpacing.md,
                  0,
                  UiSpacing.md,
                  UiSpacing.sm,
                ),
                child: TextField(
                  autofocus: false,
                  autocorrect: false,
                  onChanged: (value) => setState(() => _query = value),
                  style: text.label,
                  decoration: InputDecoration(
                    hintText: 'Search',
                    hintStyle: text.label.copyWith(color: colors.textMuted),
                    prefixIcon: UiIcon(UiIcons.search,
                        size: 16, color: colors.textMuted),
                    isDense: true,
                    filled: true,
                    fillColor: colors.backgroundSecondary,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: UiSpacing.sm,
                      vertical: 10,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(UiRadius.sm),
                      borderSide: BorderSide(color: colors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(UiRadius.sm),
                      borderSide: BorderSide(color: colors.primary),
                    ),
                  ),
                ),
              ),
            if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.all(UiSpacing.md),
                child: Text(
                  'No matches',
                  textAlign: TextAlign.center,
                  style: text.bodySmall.copyWith(color: colors.textMuted),
                ),
              ),
            Flexible(
              fit: widget.searchable ? FlexFit.tight : FlexFit.loose,
              child: ListView.builder(
                shrinkWrap: !widget.searchable,
                padding: const EdgeInsets.only(bottom: UiSpacing.sm),
                itemCount: visible.length,
                itemBuilder: (context, i) {
                  final option = visible[i];
                  final isSelected = option.value == selected;
                  return InkWell(
                    onTap: () => Navigator.of(context).pop(option.value),
                    // The web SDK's option row (min-h-11 py-2 gap-2.5): a 44pt
                    // minimum, 8pt above and below, so a list of banks reads as
                    // a list rather than a column of cards.
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: UiSpacing.md,
                        vertical: UiSpacing.sm,
                      ),
                      child: Row(
                        children: [
                          if (option.leading != null) ...[
                            option.leading!,
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  option.label,
                                  style: text.label.copyWith(
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: isSelected ? colors.primary : null,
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
                          if (isSelected)
                            UiIcon(UiIcons.check,
                                size: 18, color: colors.primary),
                        ],
                      ),
                    ),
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
