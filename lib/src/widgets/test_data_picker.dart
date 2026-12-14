import 'package:flutter/material.dart';

import '../config/test_ids.dart' show TestIdTone;
import '../config/theme.dart';
import 'icons/icons.dart';
import 'sheet_bar.dart';
import 'sheet_parts.dart';
import 'test_result_sheet.dart' show testResultTint;
import 'themed_sheet.dart';

// ─── The tester's "Test data" control and its sheet, for any field ──────────
//
// At the end of a field's label row in Sandbox and Development: the ID number
// (widgets/test_ids_picker.dart), the phone number and the email address
// (widgets/test_contacts_picker.dart). It opens the house sheet: the flask in
// its rings, the title and its line, then one row per outcome with its tint,
// its label and the value. Picking a row closes the sheet and hands the row
// back; the caller fills its field and puts focus back in it. Nothing is
// submitted or sent. Mirrors the web and React Native SDKs' pickers.

/// One row of the sheet.
class TestDataRow {
  const TestDataRow({
    required this.id,
    required this.tone,
    required this.label,
    required this.value,
    this.valueAsCaption = false,
  });

  /// Tells the rows apart (the value the field takes).
  final String id;
  final TestIdTone tone;

  /// The outcome, already translated.
  final String label;

  /// The value as the row shows it.
  final String value;

  /// A long value (an email address) reads as a muted line under the label;
  /// a short one (a number) at the row's end in tabular monospace.
  final bool valueAsCaption;

  /// What a screen reader says for the row.
  String get spokenLabel => '$label, $value';
}

/// The "Test data" pill: the flask and the word, then, with a test value in
/// the field, the picked outcome's icon in its tint.
class TestDataControl extends StatelessWidget {
  const TestDataControl({
    super.key,
    required this.label,
    required this.title,
    required this.body,
    required this.rows,
    required this.onPick,
    this.selectedId,
    this.pillKey,
    this.markKey,
  });

  /// The control's word ("Test data").
  final String label;

  /// The sheet's title and its line.
  final String title;
  final String body;
  final List<TestDataRow> rows;

  /// The row whose value the field holds now, if any.
  final String? selectedId;

  /// The picked row, once the sheet has closed itself: the caller fills its
  /// field and gives it focus back.
  final ValueChanged<TestDataRow> onPick;

  /// Keys for the pill and the outcome's mark, so a test can find them.
  final Key? pillKey;
  final Key? markKey;

  Future<void> _open(BuildContext context) async {
    final row = await showTestDataSheet(context, title: title, body: body, rows: rows, selectedId: selectedId);
    if (row != null) onPick(row);
  }

  TestDataRow? get _current {
    final id = selectedId;
    if (id == null) return null;
    for (final row in rows) {
      if (row.id == id) return row;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final current = _current;
    final look = current == null ? null : testDataToneLook(current.tone);
    final ink = colors.primary;
    return Semantics(
      button: true,
      label: current == null ? label : '$label, ${current.label}',
      excludeSemantics: true,
      onTap: () => _open(context),
      // A 32 pill in a 44 touch target.
      child: InkResponse(
        onTap: () => _open(context),
        radius: 28,
        highlightShape: BoxShape.rectangle,
        borderRadius: BorderRadius.circular(UiRadius.full),
        child: SizedBox(
          height: 44,
          child: Center(
            child: Container(
              key: pillKey,
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: UiSpacing.sm + 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  UiIcon(UiIcons.flaskConical, size: 14, color: ink),
                  const SizedBox(width: UiSpacing.xs + 2),
                  Text(
                    label,
                    style: context.myazaText.bodySmall.copyWith(color: ink, fontWeight: FontWeight.w600),
                  ),
                  if (look != null) ...[
                    const SizedBox(width: UiSpacing.xs + 2),
                    UiIcon(look.icon, key: markKey, size: 14, color: testResultTint(context, look.outcome)),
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

/// Opens the sheet over [context]; the picked row, or null when it was closed.
Future<TestDataRow?> showTestDataSheet(
  BuildContext context, {
  required String title,
  required String body,
  required List<TestDataRow> rows,
  String? selectedId,
}) =>
    showUiSheet<TestDataRow>(
      context,
      title: title,
      description: body,
      heroIcon: UiIcons.flaskConical,
      isScrollControlled: true,
      builder: (sheet) => TestDataSheetBody(
        title: title,
        rows: rows,
        selectedId: selectedId,
        onPick: (row) => Navigator.of(sheet).pop<TestDataRow>(row),
      ),
    );

/// One row per outcome, under the house header.
class TestDataSheetBody extends StatelessWidget {
  const TestDataSheetBody({
    super.key,
    required this.title,
    required this.rows,
    required this.onPick,
    this.selectedId,
  });

  /// Names the radio group.
  final String title;
  final List<TestDataRow> rows;

  /// The row whose value the field holds now: it is the selected one
  /// (user, 2026-12-12), tinted, ticked and read as a chosen radio.
  final String? selectedId;
  final ValueChanged<TestDataRow> onPick;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: SheetBodyPadding(
          // The flask, the title and its line scroll with the list, under the
          // pinned bar (2026-12-12).
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const UiSheetLargeTitle(),
              SheetCard(
                semanticsLabel: title,
                children: [
                  for (var i = 0; i < rows.length; i++)
                    Builder(builder: (context) {
                      final row = rows[i];
                      final selected = selectedId != null && row.id == selectedId;
                      final tick = Opacity(
                        opacity: selected ? 1 : 0,
                        child: UiIcon(UiIcons.check, size: 16, color: colors.primary),
                      );
                      return SheetRow(
                        first: i == 0,
                        selected: selected,
                        radio: true,
                        leading: _ToneTile(tone: row.tone),
                        title: row.label,
                        caption: row.valueAsCaption ? row.value : null,
                        semanticsLabel: row.spokenLabel,
                        trailing: row.valueAsCaption
                            ? tick
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    row.value,
                                    style: context.myazaText.bodySmall.copyWith(
                                      color: selected ? colors.textDark : colors.textSecondary,
                                      fontFamily: 'monospace',
                                      fontFamilyFallback: const ['Menlo', 'Courier'],
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                  const SizedBox(width: UiSpacing.sm),
                                  tick,
                                ],
                              ),
                        onTap: () => onPick(row),
                      );
                    }),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row's round tile: its tone's icon in the house tint, never colour alone.
class _ToneTile extends StatelessWidget {
  const _ToneTile({required this.tone});

  final TestIdTone tone;

  @override
  Widget build(BuildContext context) {
    final (:icon, :outcome) = testDataToneLook(tone);
    final tint = testResultTint(context, outcome);
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: tint.withValues(alpha: SheetTint.tile), shape: BoxShape.circle),
      alignment: Alignment.center,
      child: UiIcon(icon, size: 20, color: tint),
    );
  }
}

/// A field label with a control at its end (the tester's Test data) that
/// takes no height: the control counts only one label line of its 44 touch
/// target, so the label row, and its gap to the field, stay as they were
/// without it (user, 2026-12-12). `Align`'s height factor keeps the
/// control's own width; an OverflowBox took the row's width and crushed the
/// label to one letter a line.
class LabelWithAccessory extends StatelessWidget {
  const LabelWithAccessory({super.key, required this.label, this.accessory});

  final Widget label;
  final Widget? accessory;

  /// The control's height (its touch target).
  static const double accessoryHeight = 44;

  @override
  Widget build(BuildContext context) {
    final accessory = this.accessory;
    if (accessory == null) return label;
    final style = context.myazaText.label;
    final line = (style.fontSize ?? 14) * (style.height ?? 1.2);
    return Row(
      children: [
        Expanded(child: label),
        Align(heightFactor: line / accessoryHeight, child: accessory),
      ],
    );
  }
}

/// Each tone's icon and the test result outcome whose tint it takes: an icon
/// and a word, never colour alone.
({UiIconData icon, String outcome}) testDataToneLook(TestIdTone tone) => switch (tone) {
      TestIdTone.success => (icon: UiIcons.circleCheck, outcome: 'approved'),
      TestIdTone.warning => (icon: UiIcons.circleAlert, outcome: 'review'),
      TestIdTone.danger => (icon: UiIcons.circleX, outcome: 'declined'),
    };
