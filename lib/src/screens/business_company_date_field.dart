import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../widgets/icons/icons.dart';
import '../widgets/themed_sheet.dart';
import '../widgets/ui_field.dart';

// ─── Date of incorporation field ─────────────────────────────────────────────
//
// A date gets the picker, not a text box — the same control the questionnaire
// uses; emits strict YYYY-MM-DD. Split from business_company_info_fields.dart
// (200-line rule). It sits bare in its field's box (widgets/ui_field.dart),
// whose edge shows a date after today in the error colour; a tap anywhere on
// the box opens it. Its own calendar glyph says what the control is (the box
// carries no icon of its own, user decision 2026-12-11).

class BusinessDateField extends StatelessWidget {
  final String? value;
  final String placeholder;

  /// The calendar's title: the field's label.
  final String? title;
  final void Function(String iso) onChanged;

  const BusinessDateField({
    super.key,
    required this.value,
    required this.placeholder,
    required this.onChanged,
    this.title,
  });

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(value ?? '') ?? now;
    final picked = await showUiDatePicker(
      context,
      // A held date after today (a resumed session) opens on today, the last
      // day that can be picked.
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(1800),
      lastDate: now,
      title: title ?? placeholder,
    );
    if (picked != null) {
      onChanged(picked.toIso8601String().split('T').first);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final field = UiFieldScope.maybeOf(context);
    field?.setActivate(() => _pick(context));
    final shown = value ?? placeholder;
    return Semantics(
      button: true,
      label: field == null ? shown : '${field.semanticLabel}, $shown',
      hint: field?.semanticHint,
      onTap: () => _pick(context),
      excludeSemantics: true,
      child: InkWell(
        onTap: () => _pick(context),
        child: SizedBox(
          // Fills the box's height (48 less its border).
          height: UiSizing.inputHeight - 2,
          child: Row(
            children: [
              UiIcon(UiIcons.calendar, size: 18, color: colors.textSecondary),
              const SizedBox(width: UiSpacing.sm),
              Expanded(
                child: Text(
                  shown,
                  style: text.input.copyWith(
                    color: value == null ? colors.textMuted : colors.textDark,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
