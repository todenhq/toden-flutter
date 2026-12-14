import 'package:flutter/material.dart';

import '../config/theme.dart';

// ─── A picture that is on its way ────────────────────────────────────────────
//
// The box a restored upload's picture will fill, at the picture's own size so
// nothing moves when it lands. The SDK's one skeleton language
// (line_skeleton.dart): the soft brand tint, a gentle pulse, held still under
// the OS reduce-motion setting.

class MediaSkeleton extends StatefulWidget {
  const MediaSkeleton({
    super.key,
    this.width,
    this.height,
    this.radius,
    this.label,
  });

  /// Null: as wide or as tall as the parent lets it.
  final double? width;
  final double? height;

  /// Null: the uploaded page's corner ([UiRadius.xs], the workflow's scale).
  final double? radius;

  /// What a screen reader hears: the document's name. Null: silent.
  final String? label;

  @override
  State<MediaSkeleton> createState() => _MediaSkeletonState();
}

class _MediaSkeletonState extends State<MediaSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );

  late final Animation<double> _opacity = Tween<double>(begin: 1.0, end: 0.45)
      .animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _pulse.stop();
      _pulse.value = 0.5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final box = FadeTransition(
      key: const ValueKey('kyc.mediaSkeleton'),
      opacity: _opacity,
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: context.myazaColors.primary100,
          borderRadius: BorderRadius.circular(widget.radius ?? UiRadius.xs),
        ),
      ),
    );
    final label = widget.label;
    if (label == null) return ExcludeSemantics(child: box);
    return Semantics(
      image: true,
      label: label,
      child: ExcludeSemantics(child: box),
    );
  }
}
