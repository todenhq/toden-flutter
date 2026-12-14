import 'dart:async';

import 'package:flutter/material.dart';

import '../config/contact_code_screen.dart' show OtpMotion;
import '../config/contact_verification.dart';
import '../config/otp_code.dart';
import '../config/otp_keyboard.dart';
import '../config/theme.dart';
import 'otp_shake.dart';
import 'ui_input.dart';

// ─── OTP input ────────────────────────────────────────────────────────────────
//
// Enters an N-digit OTP. Two styles (org-config-driven, matching the web SDK):
// `segmented` (N boxes, default) or `text` (a single spaced numeric field).
// Fires `onCompleted` when the last digit lands (auto-submit).
//
// Neither field limits its length or filters its input: both cut a paste before
// anybody reads it. The length is applied to the digits (config/otp_code.dart).
// There is no Paste code button (user, 2026-12-13, as React Native): one-time
// code autofill and pasting into the field remain. `alphanumeric` takes
// letters too, upper-cased (config/otp_keyboard.dart).
//
// `enabled: false` makes the field read-only: no typing, no paste, no
// autofill, and nothing auto-submits (a used-up code, or a request in flight).

/// A code cell's height: the text inputs' height plus a step, so a digit
/// has room (React Native's OTP_BOX_HEIGHT).
const double kOtpCellHeight = UiSizing.inputHeight + UiSpacing.md;

/// A code cell's width: the text inputs' height, so a cell is never
/// stretched; narrower only when the row cannot hold them all.
const double kOtpCellWidth = UiSizing.inputHeight;

/// The gap between two cells.
const double kOtpCellGap = UiSpacing.sm;

/// The cells' colour after a check: as typed, a wrong code, the right one.
enum OtpTone { normal, error, success }

class OtpInput extends StatefulWidget {
  final int length;
  final OtpInputStyle style;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String> onCompleted;
  final bool enabled;

  /// Letters as well as digits (config `alphanumericCode`); off by default.
  final bool alphanumeric;

  /// The cells' tint: error after a wrong code, success once it checked.
  final OtpTone tone;

  /// The line under the cells, start-aligned (the delivery status, or the
  /// expiry).
  final Widget? status;

  /// Wrong codes so far: each one empties the field (the typed characters
  /// fade out) and shakes the cells, with the field and its focus kept.
  final int wrongCount;

  /// What a screen reader calls the field (the visible label's words).
  final String? semanticsLabel;

  /// Which code the field is for (the challenge and the send): a new one
  /// empties the field in place, as a fresh field would be, so the status
  /// row's live region under the cells keeps its state.
  final Object? resetToken;

  const OtpInput({
    super.key,
    required this.length,
    required this.style,
    required this.onCompleted,
    this.onChanged,
    this.enabled = true,
    this.alphanumeric = false,
    this.tone = OtpTone.normal,
    this.status,
    this.wrongCount = 0,
    this.semanticsLabel,
    this.resetToken,
  });

  @override
  State<OtpInput> createState() => _OtpInputState();
}

class _OtpInputState extends State<OtpInput> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    // The active cell's ring follows focus.
    _focus.addListener(_focusChanged);
  }

  void _focusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(OtpInput old) {
    super.didUpdateWidget(old);
    final wrong = widget.wrongCount > old.wrongCount;
    final fresh = widget.resetToken != old.resetToken;
    if (!wrong && !fresh) return;
    // A wrong code or a new code: empty, as a fresh field would be.
    _previous = '';
    _cascadeFrom = null;
    _controller.value = TextEditingValue.empty;
    // The check had the field disabled, which drops its focus: give it back
    // as a fresh field's autofocus would (only when nothing else holds it).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.enabled) FocusScope.of(context).autofocus(_focus);
    });
  }


  @override
  void dispose() {
    _focus.removeListener(_focusChanged);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  String _previous = '';

  /// Where the last change started filling when it added more than one
  /// character at once (a paste or an autofill): those cells cascade.
  int? _cascadeFrom;

  void _onChanged(String raw) {
    // Anything that slips past a read-only field, changes nothing and submits nothing.
    if (!widget.enabled) {
      if (_controller.text != _previous) {
        _controller.value = TextEditingValue(
          text: _previous,
          selection: TextSelection.collapsed(offset: _previous.length),
        );
      }
      return;
    }
    final clipped = otpCodeFrom(raw, _previous, widget.length,
        alphanumeric: widget.alphanumeric);
    _cascadeFrom =
        clipped.length - _previous.length > 1 ? _previous.length : null;
    _previous = clipped;
    if (clipped != _controller.text) {
      _controller.value = TextEditingValue(
        text: clipped,
        selection: TextSelection.collapsed(offset: clipped.length),
      );
    }
    setState(() {});
    widget.onChanged?.call(clipped);
    if (clipped.length == widget.length) widget.onCompleted(clipped);
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = OtpKeyboard.of(
        alphanumeric: widget.alphanumeric, length: widget.length);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OtpShake(
          signal: widget.wrongCount,
          child: Semantics(
            label: widget.semanticsLabel,
            child: widget.style == OtpInputStyle.text
                ? UiInput(
                    controller: _controller,
                    hint: '•' * widget.length,
                    keyboardType: keyboard.type,
                    textCapitalization: keyboard.capitalization,
                    autocorrect: keyboard.autocorrect,
                    inputFormatters: keyboard.formatters,
                    autofocus: true,
                    readOnly: !widget.enabled,
                    onChanged: _onChanged,
                  )
                : _segmented(context, keyboard),
          ),
        ),
        const SizedBox(height: UiSpacing.sm),
        _statusRow(context),
      ],
    );
  }

  /// Under the cells: the status, start-aligned.
  Widget _statusRow(BuildContext context) => Align(
        key: const Key('otp-status-row'),
        alignment: AlignmentDirectional.centerStart,
        child: widget.status ?? const SizedBox.shrink(),
      );

  Widget _segmented(BuildContext context, OtpKeyboard keyboard) {
    final motion =
        OtpMotion(still: MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    final n = widget.length;
    // A code is typed left to right in every language: the cells keep that
    // order in a right-to-left flow. Every cell is the same fixed box from the
    // start edge (user, 2026-12-13, as React Native): [kOtpCellWidth] wide,
    // narrower only when the width cannot hold them all, and [kOtpCellHeight]
    // tall.
    final start = Directionality.of(context) == TextDirection.rtl
        ? Alignment.centerRight
        : Alignment.centerLeft;
    return LayoutBuilder(builder: (context, constraints) {
      final room = constraints.maxWidth.isFinite
          ? (constraints.maxWidth - kOtpCellGap * (n - 1)) / n
          : kOtpCellWidth;
      final width = room < kOtpCellWidth ? room : kOtpCellWidth;
      return Align(
        alignment: start,
        child: _cellRow(context, keyboard, motion, n, width),
      );
    });
  }

  Widget _cellRow(BuildContext context, OtpKeyboard keyboard, OtpMotion motion,
      int n, double width) {
    final typed = _controller.text;
    // The focus ring glides to the cell the next character goes in, as React
    // Native's does (useRingPosition): the last cell once the code is full.
    final active = typed.length < n ? typed.length : n - 1;
    final showRing = _focus.hasFocus &&
        widget.enabled &&
        widget.tone != OtpTone.success &&
        typed.length < n;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        height: kOtpCellHeight,
        width: width * n + kOtpCellGap * (n - 1),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Row(
              children: [
                for (var i = 0; i < n; i++) ...[
                  if (i > 0) const SizedBox(width: kOtpCellGap),
                  SizedBox(
                    width: width,
                    height: kOtpCellHeight,
                    child: _cell(context, i, motion),
                  ),
                ],
              ],
            ),
            // The field's focus ring, outside the active cell and over the
            // row: it takes no room and slides to the next cell as the code
            // fills (instant under reduced motion).
            AnimatedPositioned(
              key: const Key('otp-focus-ring'),
              duration: motion.pop,
              curve: Curves.easeOutQuad,
              left: active * (width + kOtpCellGap) - _kRingReach,
              top: -_kRingReach,
              width: width + _kRingReach * 2,
              height: kOtpCellHeight + _kRingReach * 2,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  duration: motion.fade,
                  opacity: showRing ? 1 : 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(
                          color: context.myazaColors.primary,
                          width: _kRingWidth),
                      borderRadius: BorderRadius.circular(
                          UiRadius.sm + _kRingReach - _kRingWidth),
                    ),
                  ),
                ),
              ),
            ),
            // Transparent field over the cells captures taps and input.
            Positioned.fill(
              child: Opacity(
                opacity: 0,
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  enabled: widget.enabled,
                  autofocus: true,
                  keyboardType: keyboard.type,
                  textCapitalization: keyboard.capitalization,
                  autocorrect: keyboard.autocorrect,
                  inputFormatters: keyboard.formatters,
                  showCursor: false,
                  onChanged: _onChanged,
                  decoration: const InputDecoration(
                    counterText: '',
                    border: InputBorder.none,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// One cell, the form field's look and React Native's: a 1px input border
  /// on the page colour, every cell the same (focus is the ring above, so no
  /// state changes the box); a wrong or right code tints the border and the
  /// fill. A typed character pops in, a cleared one fades out, in the large
  /// heading size.
  Widget _cell(BuildContext context, int i, OtpMotion motion) {
    final colors = context.myazaColors;
    final typed = _controller.text;
    final filled = i < typed.length;
    final tone = switch (widget.tone) {
      OtpTone.error => UiColors.error,
      OtpTone.success => UiColors.success,
      OtpTone.normal => null,
    };
    final from = _cascadeFrom;
    return AnimatedContainer(
      key: ValueKey('otp-cell-$i'),
      duration: motion.pop,
      curve: Curves.easeOut,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tone == null
            ? colors.background
            : tone.withValues(alpha: 0x14 / 255),
        border: Border.all(color: tone ?? colors.border, width: 1),
        borderRadius: BorderRadius.circular(UiRadius.sm),
      ),
      child: OtpCellGlyph(
        char: filled ? typed[i] : '',
        motion: motion,
        delay: from == null ? Duration.zero : motion.cascadeDelay(i, from),
        style: context.myazaText.heading1.copyWith(color: tone ?? colors.textDark),
      ),
    );
  }
}

/// How far the focus ring reaches outside a cell: the border, a 2px gap and
/// the 2px ring (React Native's FIELD_BOX).
const double _kRingReach = 5;
const double _kRingWidth = 2;

/// A cell's character: a new one pops in (scale 0.85 to 1, easing out,
/// opacity 0 to 1, after [delay] when a paste cascades), a cleared
/// one fades out. Transform
/// and opacity only, so nothing moves the layout and typing never waits.
class OtpCellGlyph extends StatefulWidget {
  final String char;
  final OtpMotion motion;
  final Duration delay;
  final TextStyle style;

  const OtpCellGlyph({
    super.key,
    required this.char,
    required this.motion,
    required this.style,
    this.delay = Duration.zero,
  });

  @override
  State<OtpCellGlyph> createState() => _OtpCellGlyphState();
}

class _OtpCellGlyphState extends State<OtpCellGlyph>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shown =
      AnimationController(vsync: this, value: widget.char.isEmpty ? 0 : 1);

  /// The character drawn: the old one stays while it fades out.
  late String _drawn = widget.char;
  Timer? _wait;

  @override
  void didUpdateWidget(OtpCellGlyph old) {
    super.didUpdateWidget(old);
    if (widget.char == old.char) return;
    _wait?.cancel();
    if (widget.char.isEmpty) {
      if (widget.motion.still) {
        _shown.value = 0;
        return;
      }
      _shown.duration = widget.motion.fade;
      _shown.reverse();
      return;
    }
    _drawn = widget.char;
    if (widget.motion.still) {
      _shown.value = 1;
      return;
    }
    _shown.duration = widget.motion.pop;
    _shown.value = 0;
    if (widget.delay == Duration.zero) {
      _shown.forward();
    } else {
      _wait = Timer(widget.delay, () {
        if (mounted) _shown.forward();
      });
    }
  }

  @override
  void dispose() {
    _wait?.cancel();
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final from = widget.motion.popFrom;
    return AnimatedBuilder(
      animation: _shown,
      builder: (context, child) {
        final v = _shown.value;
        // As React Native: popping in eases out (cubic), a delete fades
        // out (quad).
        final eased = _shown.status == AnimationStatus.reverse
            ? Curves.easeOutQuad.transform(v)
            : Curves.easeOutCubic.transform(v);
        final grow = eased;
        return Opacity(
          opacity: eased.clamp(0.0, 1.0),
          child: Transform.scale(scale: from + (1 - from) * grow, child: child),
        );
      },
      child: Text(_drawn, style: widget.style),
    );
  }
}
