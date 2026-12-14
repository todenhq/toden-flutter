import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'icons/icons.dart';
import 'ui_field.dart';

// ─── Input ────────────────────────────────────────────────────────────────────

class UiInput extends StatefulWidget {
  final String? label;

  /// A field the flow will not continue without. Its label stays plain (never
  /// an asterisk); a screen reader hears "Required" after it.
  final bool required;

  /// The pill beside an optional field's label ("Optional"); null otherwise.
  final String? optionalTag;
  final String? hint;
  final String? errorText;
  final String? helperText;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final TextInputType keyboardType;
  final TextCapitalization textCapitalization;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscureText;
  final bool readOnly;
  final bool autofocus;
  final int? maxLength;
  final int maxLines;
  final Widget? prefix;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;

  /// Compact overrides for inline fields (e.g. the 40px search-results filter,
  /// mirroring the RN UiInput's height/fontSize props). Null = the standard
  /// 48px field at body size.
  final double? height;
  final double? fontSize;

  /// Off for proper-noun fields (company names, registration numbers): iOS
  /// autocorrect rewrites them right before the person submits, so a search
  /// for the company they typed silently becomes a search for a word the
  /// keyboard preferred. Defaults on, like the platform.
  final bool autocorrect;

  const UiInput({
    super.key,
    this.label,
    this.required = false,
    this.optionalTag,
    this.hint,
    this.errorText,
    this.helperText,
    this.controller,
    this.focusNode,
    this.keyboardType = TextInputType.text,
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction,
    this.inputFormatters,
    this.obscureText = false,
    this.readOnly = false,
    this.autofocus = false,
    this.maxLength,
    this.maxLines = 1,
    this.prefix,
    this.suffix,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.height,
    this.fontSize,
    this.autocorrect = true,
  });

  @override
  State<UiInput> createState() => _UiInputState();
}

class _UiInputState extends State<UiInput> {
  late bool _obscured;

  @override
  void initState() {
    super.initState();
    _obscured = widget.obscureText;
  }

  // ── Border helpers ─────────────────────────────────────────────────────────

  static OutlineInputBorder _border(Color color, {double width = 1.0}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(UiRadius.sm),
        borderSide: BorderSide(color: color, width: width),
      );

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text   = context.myazaText;
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;
    final fieldStyle = widget.fontSize != null
        ? text.input.copyWith(fontSize: widget.fontSize)
        : text.input;
    // The standard field is 48px, the select's (ui_select.dart): the
    // decorator lays the text out in a 24px line, so 12px either side. A
    // height override keeps the text centred by taking the difference off the
    // vertical padding.
    final verticalPad = widget.height != null
        ? ((widget.height! - (widget.fontSize ?? 16) * 1.375) / 2)
            .clamp(4.0, 12.0)
        : 12.0;

    Widget? suffixIcon;
    if (widget.obscureText) {
      suffixIcon = GestureDetector(
        onTap: () => setState(() => _obscured = !_obscured),
        child: UiIcon(
          _obscured ? UiIcons.eyeOff : UiIcons.eye,
          size: 20,
          color: colors.textMuted,
        ),
      );
    } else if (widget.suffix != null) {
      suffixIcon = widget.suffix;
    }

    final field = TextField(
      // Space kept BELOW the caret when the field is auto-scrolled into view on
      // focus. Flutter's 20px default only guarantees the caret itself clears
      // the keyboard, which leaves the step's action button hidden right under
      // it — so reserve roughly a button's height and the gap above it, and the
      // Continue action scrolls into view along with the field.
      scrollPadding: const EdgeInsets.only(bottom: 140),
      controller: widget.controller,
      focusNode: widget.focusNode,
      keyboardType: widget.keyboardType,
      textCapitalization: widget.textCapitalization,
      textInputAction: widget.textInputAction,
      inputFormatters: widget.inputFormatters,
      obscureText: _obscured,
      autocorrect: widget.autocorrect,
      enableSuggestions: widget.autocorrect,
      readOnly: widget.readOnly,
      autofocus: widget.autofocus,
      maxLength: widget.maxLength,
      maxLines: widget.maxLines,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      onTap: widget.onTap,
      // A tap anywhere off the field puts the keyboard away, as RN's inputs
      // do. Without it a sheet's keyboard only left on a scroll drag.
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      style: fieldStyle,
      cursorColor: colors.primary,
      decoration: InputDecoration(
        hintText: widget.hint,
        hintStyle: fieldStyle.copyWith(color: colors.textMuted),
        prefixIcon: widget.prefix != null
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: widget.prefix,
              )
            : null,
        prefixIconConstraints:
            const BoxConstraints(minWidth: 40, minHeight: 0),
        // Aligned to the field's right edge, and through an Align so the
        // slot's minimum width reaches the child as LOOSE constraints: fed
        // the 28px directly, a 16px spinner became a 28x16 oval, and centred
        // it floated off the edge (user reports 2026-09-08).
        suffixIcon: suffixIcon != null
            ? Padding(
                // RN's input holds its suffix `md` in from the edge.
                padding: const EdgeInsetsDirectional.only(end: UiSpacing.md),
                // widthFactor/heightFactor 1: without them the Align grew to
                // the whole slot it was offered, a text suffix ("%") took the
                // field's full width and what was typed drew in no space.
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  widthFactor: 1,
                  heightFactor: 1,
                  child: suffixIcon,
                ),
              )
            : null,
        suffixIconConstraints:
            const BoxConstraints(minWidth: 40, minHeight: 0),
        // Borders
        enabledBorder: _border(
          hasError ? UiColors.error : colors.border,
          width: hasError ? 1.5 : 1.0,
        ),
        focusedBorder: _border(
          hasError ? UiColors.error : colors.primary,
          width: 2.0,
        ),
        errorBorder: _border(UiColors.error, width: 1.5),
        focusedErrorBorder: _border(UiColors.error, width: 2.0),
        disabledBorder: _border(colors.gray300),
        // Sizing — use contentPadding to achieve 48px height for single-line
        // (or the caller's height override, e.g. the 40px results filter)
        // 3px short of the select's 16: an outlined decorator insets its text
        // a further 4px, and the select's own 1px border puts its text at 17.
        // Measured, so the input's text starts where the select's does
        // beside it (user report 2026-11-28: the bank step's two fields
        // started their text at different places).
        contentPadding: EdgeInsets.symmetric(
          horizontal: UiSpacing.md - 3,
          vertical: verticalPad,
        ),
        filled: true,
        // The page's own colour, as the select beside it and the web and RN
        // inputs are; the grey fill made a field look disabled next to them.
        fillColor: colors.background,
        // Counter hidden — maxLength enforced silently
        counterText: '',
        // Dense only under a height override, so the tighter padding is
        // honoured; the standard field keeps Material's roomier metrics.
        isDense: widget.height != null,
      ),
    );

    // Always return the same tree shape (a Column wrapping the field) regardless
    // of label/error/helper state. Returning a bare `field` in some states and a
    // `Column`-wrapped one in others reparents the TextField when the error row
    // appears/disappears, destroying its element and dropping the keyboard — most
    // visibly on the first invalid character and the last character that makes the
    // value valid. `stretch` keeps the field full-width as it was when bare.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label != null) ...[
          // The label row as UiField draws it: plain when required, the pill
          // when optional. The field below carries the spoken name.
          UiFieldLabel(widget.label!,
              optionalTag: widget.optionalTag, controlNamed: true),
          SizedBox(
              height: UiFieldLabel.gapUnder(
                  optional: widget.optionalTag != null, plain: UiSpacing.xs)),
        ],
        // Always wrapped, so a label arriving later never reparents the field.
        Semantics(
          label: widget.label == null
              ? null
              : fieldSpokenName(widget.label!,
                  optionalTag: widget.optionalTag,
                  required: widget.required,
                  requiredWord:
                      context.verificationText('general.field.required')),
          child: field,
        ),
        if (hasError) ...[
          const SizedBox(height: UiSpacing.xs),
          Row(
            children: [
              const UiIcon(UiIcons.circleAlert,
                  size: 14, color: UiColors.error),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  widget.errorText!,
                  style: text.bodySmall.copyWith(color: UiColors.error),
                ),
              ),
            ],
          ),
        ] else if (widget.helperText != null) ...[
          const SizedBox(height: UiSpacing.xs),
          Text(widget.helperText!, style: text.bodySmall),
        ],
      ],
    );
  }
}
