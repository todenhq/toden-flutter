import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import '../liveness/selfie_review.dart';
import 'liveness_cutout.dart';

// ─── The selfie review's picture ──────────────────────────────────────────────
//
// ONE picture under LivenessImmersiveFrame's light blur; the window is a
// cutout onto it, never a second image.
//
// The camera frame the selfie was cut from, drawn as the camera drew it, moved
// so the face sits in the window and made smaller only if the face would spill
// over it (liveness/selfie_review.dart sceneOnReview). Without that frame, the
// selfie itself, cover-fit with its face on the window's centre
// (ReviewStill, stillOnReview); it used to be cover-fit to the screen's centre,
// so the face missed the window (user report 2026-12-12). An edge the picture
// no longer reaches fades out rather than ending in a hard line. A port of the
// web SDK's ReviewView `sceneStyle`.

/// Where the picture stops short of the screen, it fades out over this.
const double kReviewSceneFade = 56;

/// Where a picture goes in the camera area, given the window and its top.
typedef ReviewPlacement = Rect Function(Size frame, Size window, double windowTop);

class ReviewScene extends StatelessWidget {
  const ReviewScene({super.key, required this.scene});

  final SelfieScene scene;

  @override
  Widget build(BuildContext context) => ReviewPicture(
        jpeg: scene.jpeg,
        place: (frame, window, top) => sceneOnReview(
          Size(scene.width.toDouble(), scene.height.toDouble()),
          scene.face,
          frame,
          window,
          top,
          // As large as the live camera was drawn, so the face looks as it did.
          magnify: kLivenessPreviewMagnify,
        ),
      );
}

/// The selfie itself, when the frame it was cut from is not held: cover-fit,
/// its face on the window's centre. Its size is read from the JPEG's header
/// first; nothing is drawn until then (a moment, on the black floor).
class ReviewStill extends StatefulWidget {
  const ReviewStill({super.key, required this.jpeg});

  final Uint8List jpeg;

  @override
  State<ReviewStill> createState() => _ReviewStillState();
}

class _ReviewStillState extends State<ReviewStill> {
  Size? _size;
  int _reads = 0;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(ReviewStill old) {
    super.didUpdateWidget(old);
    // The review decodes its base64 on every build: the same photo arrives as
    // a new list, and is not read again.
    if (identical(old.jpeg, widget.jpeg) || listEquals(old.jpeg, widget.jpeg)) return;
    _size = null;
    _read();
  }

  Future<void> _read() async {
    final read = ++_reads;
    final size = await stillSizeOf(widget.jpeg);
    if (!mounted || read != _reads) return;
    setState(() => _size = size);
  }

  @override
  Widget build(BuildContext context) {
    final size = _size;
    if (size == null) return const SizedBox.expand();
    return ReviewPicture(
      jpeg: widget.jpeg,
      place: (frame, window, top) => stillOnReview(size, frame, window, top),
    );
  }
}

/// A still's size in pixels from its header, without decoding it; a standard
/// 3:4 selfie's shape if it cannot be read.
Future<Size> stillSizeOf(Uint8List jpeg) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(jpeg);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final size = Size(descriptor.width.toDouble(), descriptor.height.toDouble());
    descriptor.dispose();
    buffer.dispose();
    if (size.width > 0 && size.height > 0) return size;
  } catch (_) {
    // Unreadable: the standard frame's shape.
  }
  return const Size(3, 4);
}

/// [jpeg] drawn where [place] puts it, faded where it falls short.
class ReviewPicture extends StatelessWidget {
  const ReviewPicture({super.key, required this.jpeg, required this.place});

  final Uint8List jpeg;
  final ReviewPlacement place;

  @override
  Widget build(BuildContext context) {
    // Read from the VIEW, as LivenessImmersiveFrame does, so the window here is
    // the window it draws.
    final insets = MediaQueryData.fromView(View.of(context)).viewPadding;
    return LayoutBuilder(builder: (context, constraints) {
      final frame = constraints.biggest;
      if (frame.isEmpty) return const SizedBox.shrink();
      final window = livenessCutout(frame);
      final top = (frame.height - window.height) / 2 +
          livenessWindowDrop(frame, window, insets.top);
      final at = place(frame, window, top);
      final gaps = uncovered(at, frame);
      Widget picture = Image.memory(
        jpeg,
        fit: BoxFit.fill,
        gaplessPlayback: true,
        excludeFromSemantics: true,
      );
      if (gaps.left || gaps.right) {
        picture = _fade(picture, Axis.horizontal, gaps.left, gaps.right, at.width);
      }
      if (gaps.top || gaps.bottom) {
        picture = _fade(picture, Axis.vertical, gaps.top, gaps.bottom, at.height);
      }
      return Stack(
        clipBehavior: Clip.hardEdge,
        children: [Positioned.fromRect(rect: at, child: picture)],
      );
    });
  }

  Widget _fade(Widget child, Axis axis, bool start, bool end, double length) {
    final edge = length <= 0 ? 0.0 : (kReviewSceneFade / length).clamp(0.0, 0.5);
    const solid = Color(0xFF000000);
    const clear = Color(0x00000000);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: axis == Axis.horizontal ? Alignment.centerLeft : Alignment.topCenter,
        end: axis == Axis.horizontal ? Alignment.centerRight : Alignment.bottomCenter,
        colors: [start ? clear : solid, solid, solid, end ? clear : solid],
        stops: [0, edge, 1 - edge, 1],
      ).createShader(bounds),
      child: child,
    );
  }
}
