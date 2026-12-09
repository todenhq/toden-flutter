import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../widgets/icons/icons.dart';
import '../widgets/immersive_glass.dart';
import 'liveness_frosted.dart';
import '../i18n/text_scope.dart';

/// What the line over the camera is saying, which decides its mark.
enum LivenessInstructionTone {
  /// What to do next.
  prompt,

  /// Something is in the way: no face, too close, the wrong gesture.
  warning,

  /// A step has landed, or the photo is taken.
  done,
}

/// The instruction over the full-screen camera.
///
/// Three things the plain line in the sheet did not need:
///
///  - It is read out. The person is looking at their own face, and somebody
///    using a screen reader cannot see the words at all, so every change is
///    announced (a live region).
///  - The words are white on the document camera's dark glass (2026-12-02),
///    and the mark carries the tone: amber for a warning, green for a
///    finished step, as the document camera's instruction does. The colour
///    is never the only signal.
///  - The words change in place. The pill keeps its position and eases to its
///    new width while one line fades into the next, where it used to jump.
class LivenessInstructionPill extends StatelessWidget {
  const LivenessInstructionPill({
    super.key,
    required this.text,
    this.tone = LivenessInstructionTone.prompt,
    this.leading,
  });

  final String text;
  final LivenessInstructionTone tone;

  /// The gesture's picture, on a phone too short to show it above the pill.
  /// Shown for a prompt only: a warning's mark takes its place.
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final duration = still ? Duration.zero : const Duration(milliseconds: 220);

    final Widget? mark = switch (tone) {
      LivenessInstructionTone.warning => const UiIcon(
          UiIcons.triangleAlert,
          size: 20,
          color: UiColors.warning,
        ),
      LivenessInstructionTone.done => const UiIcon(
          UiIcons.circleCheck,
          size: 20,
          color: UiColors.success,
        ),
      LivenessInstructionTone.prompt => leading,
    };

    return Center(
      child: Semantics(
        container: true,
        liveRegion: true,
        label: text,
        child: ExcludeSemantics(
          child: LivenessFrostedPill(
            child: AnimatedSize(
              duration: duration,
              curve: Curves.easeOutCubic,
              child: AnimatedSwitcher(
                duration: duration,
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                child: Row(
                  key: ValueKey('${tone.name}:${leading != null}:$text'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (mark != null) ...[
                      mark,
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        text,
                        style: context.myazaText.heading3
                            .copyWith(color: ImmersiveGlass.text),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How far through the gestures the person is, under the window: what the row
/// of dots says in the sheet, in words.
class LivenessStepCount extends StatelessWidget {
  const LivenessStepCount({
    super.key,
    required this.step,
    required this.total,
    this.screenReaderOnly = false,
  });

  final int step;
  final int total;

  /// With head directions the line round the window already shows how far
  /// along the check is, so the count is for screen readers only (the line is
  /// a picture to them) (user, 2026-11-18). The web SDK's sr-only StepCount.
  final bool screenReaderOnly;

  @override
  Widget build(BuildContext context) {
    final count = context.verificationText('presence.camera.stepCount',
        vars: {'step': step, 'total': total});
    if (screenReaderOnly) {
      return Semantics(
        container: true,
        label: count,
        // A point, not nothing: a node with an empty rect is dropped from the
        // platform's accessibility tree as invisible.
        child: const SizedBox(width: 1, height: 1),
      );
    }
    return Center(
      child: LivenessFrostedPill(
        child: Text(
          count,
          // White on the document camera's dark glass (2026-12-02).
          style: context.myazaText.bodySmall.copyWith(
            color: ImmersiveGlass.text,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}
