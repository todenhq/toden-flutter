import 'package:flutter/material.dart';

import '../config/immersive_layout.dart';
import '../config/theme.dart';
import 'icons/icons.dart';
import 'immersive_glass.dart';

// ─── The round glass controls of the full-screen editors ─────────────────────
//
// The crop screen after a document upload (document_cropper.dart) and the
// document viewer (document_viewer.dart) are one family: the same black
// stage, the same round dark-glass buttons with a caption hanging under them,
// the same 8pt rhythm (config/immersive_layout.dart). They share these.

/// A button that redraws while held: a background change only, never a
/// layout shift. Announced as a button with [label] (and [hint]).
class GlassPressable extends StatefulWidget {
  final String label;
  final String? hint;
  final VoidCallback? onTap;
  final Widget Function(bool pressed) builder;

  const GlassPressable({
    super.key,
    required this.label,
    this.hint,
    required this.onTap,
    required this.builder,
  });

  @override
  State<GlassPressable> createState() => _GlassPressableState();
}

class _GlassPressableState extends State<GlassPressable> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: widget.label,
      hint: widget.hint,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: enabled ? (_) => _set(true) : null,
        onTapUp: enabled ? (_) => _set(false) : null,
        onTapCancel: enabled ? () => _set(false) : null,
        child: widget.builder(enabled && _pressed),
      ),
    );
  }
}

/// A round control on the editors' dark glass.
class GlassRound extends StatelessWidget {
  final double size;
  final bool pressed;
  final Widget child;

  const GlassRound({
    super.key,
    required this.size,
    required this.pressed,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: pressed ? ImmersiveGlass.pressed : ImmersiveGlass.fill,
        border: Border.all(color: ImmersiveGlass.border),
      ),
      child: child,
    );
  }
}

/// A round glass button with its caption hanging below it, as the bottom
/// row's side buttons are drawn. The caption sits outside the button's box:
/// the row reserves its space ([kImmersiveCaptionGap] +
/// [kImmersiveCaptionLineHeight]). Half opacity while disabled.
class GlassCaptionedButton extends StatelessWidget {
  final UiIconData icon;
  final String label;
  final String? hint;
  final VoidCallback? onTap;

  /// The words under the button, when shorter than its name ("Fit" for
  /// "Fit to screen"). Null shows [label].
  final String? caption;

  /// Disabled but not dimmed: the control is mid-action (a turn under way),
  /// and the picture moving is the feedback.
  final bool busy;

  /// How far the caption may run past each side of the button.
  final double captionOverhang;

  const GlassCaptionedButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.hint,
    this.caption,
    this.busy = false,
    this.captionOverhang = kImmersiveSideButtonSize,
  });

  @override
  Widget build(BuildContext context) {
    const size = kImmersiveSideButtonSize;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: GlassPressable(
              label: label,
              hint: hint,
              onTap: onTap,
              builder: (pressed) => Opacity(
                opacity: onTap == null && !busy ? 0.5 : 1,
                child: GlassRound(
                  size: size,
                  pressed: pressed,
                  child: UiIcon(icon, size: 22, color: ImmersiveGlass.text),
                ),
              ),
            ),
          ),
          Positioned(
            top: size + kImmersiveCaptionGap,
            left: -captionOverhang,
            right: -captionOverhang,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: GlassCaption(caption ?? label),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The caption under a round glass button: 12 on a 16 line, white at 85%.
class GlassCaption extends StatelessWidget {
  final String text;
  const GlassCaption(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: context.myazaText.bodySmall.copyWith(
          fontSize: 12,
          height: kImmersiveCaptionLineHeight / 12,
          fontWeight: FontWeight.w500,
          color: ImmersiveGlass.caption,
        ),
      );
}
