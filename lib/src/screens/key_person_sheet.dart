import 'package:flutter/material.dart';

import '../config/business.dart' show KeyPersonRole;
import '../i18n/text_scope.dart';
import '../config/business_application.dart';
import '../config/key_people_sections.dart';
import '../config/theme.dart';
import '../widgets/ui_button.dart';
import '../widgets/themed_sheet.dart';
import 'key_person_form.dart';
import '../widgets/sheet_bar.dart';

// ─── Add/edit key-person sheet ───────────────────────────────────────────────
//
// The list step stays a clean stack of summary cards; the FORM lives here —
// slide-up sheet, grab handle, the five fields, and a pinned primary action.
// Editing adds a visually separated destructive "Remove this person" beneath
// the save (never beside it — HIG destructive separation).
//
// Save is enabled once the draft is valid. A combined-ownership overshoot
// WARNS here but never blocks saving — the fix may live on a different
// person's %, and trapping the user inside this sheet would force them to
// discard their work to go adjust it.
//
// Mirrors the web SDK's KeyPersonSheet and the RN SDK's KeyPersonSheet 1:1.

sealed class KeyPersonSheetResult {
  const KeyPersonSheetResult();
}

class KeyPersonSaved extends KeyPersonSheetResult {
  final KeyPersonEntry entry;
  const KeyPersonSaved(this.entry);
}

class KeyPersonRemoved extends KeyPersonSheetResult {
  const KeyPersonRemoved();
}

/// Opens the sheet; resolves with the outcome (null = dismissed unchanged).
Future<KeyPersonSheetResult?> showKeyPersonSheet(
  BuildContext context, {
  required bool editing,
  required KeyPeopleSection section,
  required KeyPersonEntry initial,
  double uboThreshold = 25,
  bool corporateKyb = false,
  required double otherPctTotal,
  Set<KeyPersonRole> emailRequiredFor = const {},
}) {
  return showUiSheet<KeyPersonSheetResult>(
    context,
    isScrollControlled: true,
    // The heading rides the house sheet header, beside its close.
    title: editing
        ? context.verificationText('keyPeople.sheet.editPerson')
        : context.verificationText('keyPeople.sheet.addAPerson'),
    builder: (_) => _KeyPersonSheetBody(
      editing: editing,
      section: section,
      initial: initial,
      uboThreshold: uboThreshold,
      corporateKyb: corporateKyb,
      otherPctTotal: otherPctTotal,
      emailRequiredFor: emailRequiredFor,
    ),
  );
}

class _KeyPersonSheetBody extends StatefulWidget {
  final bool editing;
  final KeyPeopleSection section;
  final KeyPersonEntry initial;
  final double uboThreshold;

  /// Nested KYB — changes what a listed company is told to expect.
  final bool corporateKyb;

  /// Sum of every OTHER person's ownership % — for the combined warning.
  final double otherPctTotal;

  /// Roles whose email is mandatory — save is gated on the same rule the
  /// list's Continue uses, so the sheet can never hand back a row the step
  /// immediately flags.
  final Set<KeyPersonRole> emailRequiredFor;

  const _KeyPersonSheetBody({
    required this.editing,
    required this.section,
    required this.initial,
    required this.uboThreshold,
    this.corporateKyb = false,
    required this.otherPctTotal,
    required this.emailRequiredFor,
  });

  @override
  State<_KeyPersonSheetBody> createState() => _KeyPersonSheetBodyState();
}

class _KeyPersonSheetBodyState extends State<_KeyPersonSheetBody> {
  late KeyPersonEntry _draft;
  late final TextEditingController _name;
  late final TextEditingController _title;
  late final TextEditingController _email;
  late final TextEditingController _pct;
  late final TextEditingController _registration;

  @override
  void initState() {
    super.initState();
    _draft = widget.initial;
    _name = TextEditingController(text: _draft.name);
    _title = TextEditingController(text: _draft.title);
    _email = TextEditingController(text: _draft.email);
    _pct = TextEditingController(text: _draft.ownershipPct);
    _registration = TextEditingController(text: _draft.registrationNumber);
  }

  @override
  void dispose() {
    _name.dispose();
    _title.dispose();
    _email.dispose();
    _pct.dispose();
    _registration.dispose();
    super.dispose();
  }

  String _fmtPct(double n) =>
      n == n.roundToDouble() ? n.round().toString() : n.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final text = context.myazaText;

    final draftPct = _draft.ownershipValue;
    final combinedTotal = widget.otherPctTotal + (draftPct ?? 0);
    final combinedPctError = combinedTotal > 100
        ? context
            .verificationText('keyPeople.form.ownership.combinedError', vars: {
            'total': _fmtPct(combinedTotal),
            'over': _fmtPct(combinedTotal - 100),
          })
        : null;
    final canSave = _draft.isValidWith(widget.emailRequiredFor);

    // The sheet is lifted above the keyboard and sized against the space that
    // remains, so the focused field is never underneath the keys.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                // The sheets' own side padding (sheet_parts.dart;
                // 2026-12-02).
                padding: const EdgeInsets.symmetric(horizontal: UiSpacing.lg),
                // The title scrolls with the form, under the pinned bar
                // (2026-12-12).
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const UiSheetLargeTitle(),
                    KeyPersonForm(
                  entry: _draft,
                  section: widget.section,
                  nameCtrl: _name,
                  titleCtrl: _title,
                  emailCtrl: _email,
                  pctCtrl: _pct,
                  registrationCtrl: _registration,
                  uboThreshold: widget.uboThreshold,
                  corporateKyb: widget.corporateKyb,
                  combinedPctError: combinedPctError,
                  emailRequiredFor: widget.emailRequiredFor,
                  onChange: (entry) => setState(() => _draft = entry),
                ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                UiSpacing.lg,
                UiSpacing.sm,
                UiSpacing.lg,
                UiSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  UiButton(
                    label: widget.editing
                        ? context.verificationText('keyPeople.sheet.save')
                        : context.verificationText('keyPeople.sheet.addPerson'),
                    onPressed: canSave
                        ? () =>
                            Navigator.of(context).pop(KeyPersonSaved(_draft))
                        : null,
                  ),
                  if (widget.editing) ...[
                    const SizedBox(height: UiSpacing.xs),
                    SizedBox(
                      height: 44,
                      child: TextButton(
                        onPressed: () =>
                            Navigator.of(context).pop(const KeyPersonRemoved()),
                        child: Text(
                          context
                              .verificationText('keyPeople.sheet.removePerson'),
                          style: text.bodySmall.copyWith(
                            color: UiColors.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
