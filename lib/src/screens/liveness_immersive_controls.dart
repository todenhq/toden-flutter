import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';

import '../config/immersive_layout.dart';
import '../config/theme.dart';
import '../widgets/icons/icons.dart';
import '../widgets/immersive_glass.dart';
import '../i18n/text_scope.dart';

/// Back and close for the full-screen camera, which has no header to hold
/// them. Drawn by the shell, which owns what each of them does.
///
/// The document camera's own buttons (immersive_controls.dart; user,
/// 2026-12-02): 44pt circles of its dark glass with white glyphs, the same
/// margin from the edges and the same height below the status bar, so the two
/// cameras have one set of controls. They were solid discs in the flow's
/// colours. Mirrors the React Native SDK's ImmersiveSheetControls.
class LivenessImmersiveControls extends StatelessWidget {
  const LivenessImmersiveControls({super.key, this.onBack, this.onClose});

  final VoidCallback? onBack;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    // The circle is 44 to look at; the tap takes 44 on iOS and 48 on Android,
    // each platform's own minimum, grown round the circle so it never moves.
    final target = defaultTargetPlatform == TargetPlatform.android
        ? 48.0
        : kImmersiveTopBarHeight;
    final grow = (target - kImmersiveTopBarHeight) / 2;
    final top = immersiveTopBarTop(
            MediaQueryData.fromView(View.of(context)).viewPadding.top) -
        grow;
    final side = kImmersiveSideMargin - grow;
    return Stack(
      children: [
        if (onBack != null)
          // At the start of the reading line: the left in English, the right
          // in a right-to-left flow, the arrow mirrored with it (UiIcon).
          PositionedDirectional(
            top: top,
            start: side,
            child: _GlassButton(
              // The document camera's back arrow.
              icon: UiIcons.moveLeft,
              label: context.verificationText('presence.camera.backLabel'),
              target: target,
              onTap: onBack!,
            ),
          ),
        if (onClose != null)
          PositionedDirectional(
            top: top,
            end: side,
            child: _GlassButton(
              icon: UiIcons.x,
              label: context.verificationText('common.close'),
              target: target,
              onTap: onClose!,
            ),
          ),
      ],
    );
  }
}

class _GlassButton extends StatefulWidget {
  const _GlassButton({
    required this.icon,
    required this.label,
    required this.target,
    required this.onTap,
  });

  final UiIconData icon;
  final String label;

  /// The side of the square that takes the tap.
  final double target;
  final VoidCallback onTap;

  @override
  State<_GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<_GlassButton> {
  bool _pressed = false;

  void _set(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      // The children are excluded so the button is read once, by its name.
      // That also drops the gesture's own tap, so it is given here: without
      // it a screen reader could find the button and not press it.
      onTap: widget.onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        child: SizedBox.square(
          dimension: widget.target,
          child: Center(
            // A background change while pressed, never a layout shift, as the
            // document camera's.
            child: Container(
              width: kImmersiveTopBarHeight,
              height: kImmersiveTopBarHeight,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _pressed ? ImmersiveGlass.pressed : ImmersiveGlass.fill,
                borderRadius: BorderRadius.circular(UiRadius.full),
                border: Border.all(color: ImmersiveGlass.border),
              ),
              child: UiIcon(widget.icon, size: 20, color: ImmersiveGlass.text),
            ),
          ),
        ),
      ),
    );
  }
}
