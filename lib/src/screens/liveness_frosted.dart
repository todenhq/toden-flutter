import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../widgets/immersive_glass.dart';
import '../widgets/icons/icons.dart';
import 'liveness_blur_scope.dart';
import '../i18n/text_scope.dart';

// ─── Surfaces for content over the camera ────────────────────────────────────
//
// The room behind the camera can be any colour, so words never sit on it
// directly: each carries its own surface. A pill is the document camera's
// dark glass (immersive_glass.dart; user, 2026-12-02), flat, with white words,
// so the two cameras have one set of controls. A panel (the failed check's
// reason and Try Again) keeps the flow's own surface: it holds a button and
// error text drawn for it. Where the phone can afford it the panel is frosted;
// where it cannot (liveness_blur_scope.dart) it is opaque.

/// One line fills the ends fully round; a wrapped second line keeps soft
/// corners instead of being squeezed into a capsule.
const double _kPillRadius = 24;

Widget _surface(
  BuildContext context, {
  required BorderRadius radius,
  required EdgeInsets padding,
  required double opacity,
  required Widget child,
}) {
  final colors = context.myazaColors;
  final blurs = LivenessBlurScope.of(context);
  final box = Container(
    padding: padding,
    decoration: BoxDecoration(
      color: colors.background.withValues(alpha: blurs ? opacity : 1),
      borderRadius: radius,
      border: Border.all(
        color: colors.border.withValues(alpha: blurs ? 0.7 : 1),
      ),
    ),
    child: child,
  );
  return ClipRRect(
    borderRadius: radius,
    child: blurs
        ? BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: box,
          )
        : box,
  );
}

/// A pill for text over the camera, on the document camera's dark glass.
/// Words inside it are white ([ImmersiveGlass.text]) or the softer caption
/// white; a mark carries any tone.
class LivenessFrostedPill extends StatelessWidget {
  const LivenessFrostedPill({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: ImmersiveGlass.fill,
          borderRadius: BorderRadius.circular(_kPillRadius),
          border: Border.all(color: ImmersiveGlass.border),
        ),
        child: child,
      );
}

/// A rounded frosted surface for a block of content over the camera.
class LivenessFrostedPanel extends StatelessWidget {
  const LivenessFrostedPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => _surface(
        context,
        radius: BorderRadius.circular(UiRadius.md),
        padding: const EdgeInsets.all(UiSpacing.md),
        opacity: 0.88,
        child: child,
      );
}

/// The line on the bottom edge: what happens to the picture being taken.
///
/// Shown from the moment the camera opens until the photo is taken, then it
/// fades out ([visible] false). One quiet line in the glass's caption white,
/// so it does not compete with the instruction above the window.
class LivenessReassurance extends StatelessWidget {
  const LivenessReassurance({super.key, this.visible = true});

  final bool visible;

  @override
  Widget build(BuildContext context) {
    final text = context.myazaText;
    return ExcludeSemantics(
      excluding: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        child: LivenessFrostedPill(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const UiIcon(UiIcons.lock,
                  size: 13, color: ImmersiveGlass.caption),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  context.verificationText('presence.camera.secure'),
                  style: text.bodySmall.copyWith(color: ImmersiveGlass.caption),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
