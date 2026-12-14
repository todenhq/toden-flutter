import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/theme.dart';
import 'ui_field.dart';

// ─── The bare text box inside a field's box ───────────────────────────────────
//
// No border and no padding of its own (the box draws both), named by the
// field's label, and focusing inside the field's Focus so the box shows the
// ring and the error waits for the person to leave. The web SDK's Input
// inside its Field; the RN SDK's FieldTextInput.

class UiFieldInput extends StatefulWidget {
  final TextEditingController controller;
  final String? hint;
  final TextInputType keyboardType;
  final TextCapitalization textCapitalization;

  /// Off for proper nouns and identifiers: autocorrect rewrites them.
  final bool autocorrect;

  /// The platform's autofill hints (web autocomplete).
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final bool autofocus;
  final ValueChanged<String>? onChanged;

  /// Overrides the field's name: a second box in one field ("Other").
  final String? semanticLabel;

  /// Whether a tap on the field's box focuses this box (the field's main
  /// control).
  final bool activatedByBox;

  const UiFieldInput({
    super.key,
    required this.controller,
    this.hint,
    this.keyboardType = TextInputType.text,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = true,
    this.autofillHints,
    this.inputFormatters,
    this.autofocus = false,
    this.onChanged,
    this.semanticLabel,
    this.activatedByBox = true,
  });

  @override
  State<UiFieldInput> createState() => _UiFieldInputState();
}

class _UiFieldInputState extends State<UiFieldInput> {
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final style = context.myazaText.input;
    final field = UiFieldScope.maybeOf(context);
    if (widget.activatedByBox) field?.setActivate(_focus.requestFocus);
    return Semantics(
      label: widget.semanticLabel ?? field?.semanticLabel,
      hint: field?.semanticHint,
      child: TextField(
        controller: widget.controller,
        focusNode: _focus,
        // Room below the caret for the step's Continue button when the field
        // scrolls into view (as UiInput).
        scrollPadding: const EdgeInsets.only(bottom: 140),
        keyboardType: widget.keyboardType,
        textCapitalization: widget.textCapitalization,
        autocorrect: widget.autocorrect,
        enableSuggestions: widget.autocorrect,
        autofillHints: widget.autofillHints,
        inputFormatters: widget.inputFormatters,
        autofocus: widget.autofocus,
        onChanged: widget.onChanged,
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        style: style,
        cursorColor: colors.primary,
        decoration: InputDecoration(
          hintText: widget.hint,
          hintStyle: style.copyWith(color: colors.textMuted),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          filled: false,
          isDense: true,
          // 46 tall with the 22px line: the box's 48 less its border, so the
          // whole row is the text's target.
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          counterText: '',
        ),
      ),
    );
  }
}
