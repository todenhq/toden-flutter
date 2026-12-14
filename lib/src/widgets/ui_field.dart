import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'icons/icons.dart';

// ─── One form field ───────────────────────────────────────────────────────────
//
// Its label, the bordered box with the control inside, and one line under it
// (the error, or else the hint). The Flutter port of the web SDK's
// components/ui/field.tsx (user decision 2026-12-10); the RN SDK's is
// components/UiField.tsx.
//
// The box is the original field look (the input border, the page colour, the
// 12px corner, 48 tall). No decorative icon at its start: it only repeated the
// label (user decision 2026-12-11). Glyphs that show what a control does stay
// (the date's calendar, a picker's chevron, the phone's flag). It carries the
// states: the focus ring around it, the error colour on its edge.
// The control inside goes bare: UiFieldInput, UiSelect, BusinessDateField and
// PhoneNumberInput read [UiFieldScope] and drop their own box.
//
// The label convention: a required field has a plain label, an optional one
// the "Optional" pill. Never an asterisk.

/// Label to box, and the box's inner padding (web: space-y-2.5, px-3).
const double kFieldLabelGap = 10;
const double kFieldBoxPadding = 12;

/// The control's spoken name: the label, then "Optional" or "Required". The
/// visible label has no marker on a required field, so a screen reader hears
/// the word in its place; Flutter's own required flag is newer than the
/// lowest Flutter this SDK supports, so the word is in the label.
String fieldSemanticLabel(String label, String? optional, String requiredWord) =>
    '$label, ${optional ?? requiredWord}';

/// The spoken name of a control whose label stands outside a [UiField]: the
/// label, then "Optional" for an optional field or "Required" for a required
/// one. A label that is neither (a choice made by tapping a card, a search
/// box) is read as it is.
String fieldSpokenName(
  String label, {
  String? optionalTag,
  bool required = false,
  required String requiredWord,
}) {
  if (optionalTag != null) return '$label, $optionalTag';
  return required ? '$label, $requiredWord' : label;
}

/// The label row of a field that keeps its own box (UiInput, a UiSelect, the
/// questionnaire's pickers): the label, and on an optional field the
/// "Optional" pill beside it. A required field's label is plain; "Required" is
/// only spoken. The same row [UiField] draws.
class UiFieldLabel extends StatelessWidget {
  final String label;

  /// The pill's text for an optional field ("Optional"); null otherwise.
  final String? optionalTag;

  /// Speaks "Required" after the label.
  final bool required;

  /// The control under the label carries the spoken name itself (UiInput), so
  /// the row is not read a second time.
  final bool controlNamed;

  /// Overrides the label's style (a card's heading-sized title).
  final TextStyle? style;

  /// A quieter aside after the label ("(where their ID was issued)").
  final String? note;

  const UiFieldLabel(
    this.label, {
    super.key,
    this.optionalTag,
    this.required = false,
    this.controlNamed = false,
    this.style,
    this.note,
  });

  /// The space from the label row to the field: the pill's 10 under an
  /// optional label, else the [plain] gap the screen already used.
  static double gapUnder({required bool optional, required double plain}) =>
      optional ? kFieldLabelGap : plain;

  @override
  Widget build(BuildContext context) {
    final text = context.myazaText;
    final labelStyle = style ?? text.label;
    final row = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        note == null
            ? Text(label, style: labelStyle)
            : Text.rich(TextSpan(children: [
                TextSpan(text: label, style: labelStyle),
                TextSpan(
                  text: ' $note',
                  style: text.bodySmall
                      .copyWith(color: context.myazaColors.textSecondary),
                ),
              ])),
        if (optionalTag != null) UiOptionalTag(optionalTag!),
      ],
    );
    if (controlNamed) return ExcludeSemantics(child: row);
    return Semantics(
      label: fieldSpokenName(note == null ? label : '$label $note',
          optionalTag: optionalTag,
          required: required,
          requiredWord: context.verificationText('general.field.required')),
      excludeSemantics: true,
      child: row,
    );
  }
}

/// What a field hands the bare control inside its box.
class UiFieldScope extends InheritedWidget {
  /// The control's spoken name ([fieldSemanticLabel]).
  final String semanticLabel;

  /// The line under the box (the error, else the hint), read after the name.
  final String? semanticHint;

  /// What a tap on the box's padding does: focus the text, open the picker.
  /// A control sets it as it builds.
  final void Function(VoidCallback? activate) setActivate;

  const UiFieldScope({
    super.key,
    required this.semanticLabel,
    required this.semanticHint,
    required this.setActivate,
    required super.child,
  });

  /// The field around a control, or null when it stands alone (and keeps its
  /// own box).
  static UiFieldScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UiFieldScope>();

  @override
  bool updateShouldNotify(UiFieldScope old) =>
      old.semanticLabel != semanticLabel || old.semanticHint != semanticHint;
}

/// The pill beside an optional field's label: small, in the text colour on
/// the soft surface with a hairline edge.
class UiOptionalTag extends StatelessWidget {
  final String text;

  const UiOptionalTag(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: colors.backgroundSecondary,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(UiRadius.full),
      ),
      child: Text(
        text,
        style: context.myazaText.label.copyWith(
            fontSize: 11, height: 16 / 11, fontWeight: FontWeight.w500),
      ),
    );
  }
}

class UiField extends StatefulWidget {
  final String label;

  /// The pill's text for an optional field ("Optional"); null when required.
  final String? optionalTag;

  /// Shown under the box while there is no error.
  final String? hint;

  /// The field's error; shown under the box once the person has left it.
  final String? error;

  /// Draws the box's edge in the error colour without a message (a date after
  /// today).
  final bool invalid;

  /// The value was there when the field appeared (the register's, a resumed
  /// session's): its error shows at once.
  final bool prefilled;

  /// Replaces the plain label (a label with an info button beside it).
  final Widget? labelSlot;

  final Widget child;

  const UiField({
    super.key,
    required this.label,
    required this.child,
    this.optionalTag,
    this.hint,
    this.error,
    this.invalid = false,
    this.prefilled = false,
    this.labelSlot,
  });

  @override
  State<UiField> createState() => _UiFieldState();
}

class _UiFieldState extends State<UiField> {
  bool _focused = false;

  /// The web SDK's useErrorAfterBlur: an error waits until the person leaves
  /// the field ("RC2" is not wrong, it is unfinished), unless the value was
  /// already there. From then on it follows every edit.
  late bool _errorShown = widget.prefilled;
  VoidCallback? _activate;
  String? _announced;

  String? get _shownError =>
      _errorShown && (widget.error ?? '').isNotEmpty ? widget.error : null;

  void _onFocusChange(bool focused) => setState(() {
        _focused = focused;
        if (!focused) _errorShown = true;
      });

  /// A new error is announced without moving focus: Android reads the line's
  /// live region; iOS has none, so it is spoken once here.
  void _announce(String? error) {
    if (error == null || error == _announced) {
      _announced = error;
      return;
    }
    _announced = error;
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SemanticsService.sendAnnouncement(
          View.of(context), error, Directionality.of(context));
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final error = _shownError;
    _announce(error);
    final line = error ?? widget.hint;
    final semanticLabel = fieldSemanticLabel(widget.label, widget.optionalTag,
        context.verificationText('general.field.required'));

    final box = Container(
      constraints: const BoxConstraints(minHeight: UiSizing.inputHeight),
      padding: const EdgeInsets.symmetric(horizontal: kFieldBoxPadding),
      decoration: BoxDecoration(
        color: colors.background,
        border: Border.all(
          color: error != null || widget.invalid ? UiColors.error : colors.border,
        ),
        borderRadius: BorderRadius.circular(UiRadius.sm),
        // The focus ring: 2 wide, 2 off the box (web ring-2 ring-offset-2).
        // Shadows paint outside the box, so focus never moves anything.
        boxShadow: _focused
            ? [
                BoxShadow(color: colors.primary, spreadRadius: 4),
                BoxShadow(color: colors.background, spreadRadius: 2),
              ]
            : null,
      ),
      // A row, so the control is centred in the box's height and fills its
      // width.
      child: Row(
        children: [
          Expanded(
            child: UiFieldScope(
              semanticLabel: semanticLabel,
              semanticHint: line,
              setActivate: (activate) => _activate = activate,
              child: widget.child,
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // The control carries the name (and the pill's word), so the label
        // row is not read a second time on its own.
        widget.labelSlot ??
            UiFieldLabel(widget.label,
                optionalTag: widget.optionalTag, controlNamed: true),
        const SizedBox(height: kFieldLabelGap),
        // The whole box is the target: a tap on the padding reaches the
        // field (focuses the text, opens the picker).
        Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: _onFocusChange,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _activate?.call(),
            child: box,
          ),
        ),
        Semantics(
          liveRegion: true,
          child: error != null
              ? Padding(
                  padding: const EdgeInsets.only(top: kFieldLabelGap),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: UiIcon(UiIcons.circleAlert,
                            size: 16, color: UiColors.error),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(error,
                            style: text.bodyMedium
                                .copyWith(color: UiColors.error)),
                      ),
                    ],
                  ),
                )
              : widget.hint != null
                  // The control reads it as its hint, so it is not read twice.
                  ? ExcludeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.only(top: kFieldLabelGap),
                        child: Text(widget.hint!, style: text.bodySmall),
                      ),
                    )
                  : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
