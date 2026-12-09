import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config/document_viewer_geometry.dart';

// ─── The document viewer's picture ────────────────────────────────────────────
//
// One page of the viewer (document_viewer.dart): the picture fitted to the
// stage, zoomed by pinch, double tap or the viewer's buttons, panned when
// zoomed, and turned a quarter at a time by Rotate. Turning is on screen only:
// the image given here is never changed. A swipe down at fit drags the picture
// and, far or fast enough, closes the viewer. Numbers:
// config/document_viewer_geometry.dart.

/// How long a quarter turn takes on screen: the crop screen's Rotate.
const Duration kViewerTurn = Duration(milliseconds: 280);

/// How long a button's or a double tap's zoom takes.
const Duration kViewerZoom = Duration(milliseconds: 220);

class DocumentViewerStage extends StatefulWidget {
  final ImageProvider image;

  /// The picture's shape until its real size is known (width over height).
  final double aspect;

  /// What a screen reader calls the picture.
  final String label;

  /// Quarter turns clockwise, as the viewer keeps them for this page. The
  /// viewer calls [DocumentViewerStageState.fit] as it turns, so a turned
  /// picture is seen whole.
  final int quarterTurns;

  /// The scale changed (the viewer greys Zoom in at the most, and so on).
  final ValueChanged<double>? onScale;

  /// The picture was dragged down [distance] at fit (0 when it lets go).
  final ValueChanged<double>? onDrag;

  /// A swipe down far or fast enough: close the viewer.
  final VoidCallback onDismiss;

  const DocumentViewerStage({
    super.key,
    required this.image,
    required this.aspect,
    required this.label,
    required this.quarterTurns,
    required this.onDismiss,
    this.onScale,
    this.onDrag,
  });

  @override
  State<DocumentViewerStage> createState() => DocumentViewerStageState();
}

class DocumentViewerStageState extends State<DocumentViewerStage>
    with TickerProviderStateMixin {
  final TransformationController _view = TransformationController();
  late final AnimationController _zoom =
      AnimationController(vsync: this, duration: kViewerZoom);
  late final AnimationController _back =
      AnimationController(vsync: this, duration: kViewerZoom);
  Matrix4Tween? _zoomTween;
  Size _stage = Size.zero;
  Size? _natural;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  Offset? _doubleTapAt;
  bool _dragging = false;
  double _drag = 0;
  double _dragFrom = 0;

  double get scale => _view.value.getMaxScaleOnAxis();
  bool get _atFit => scale <= kViewerMinScale + kViewerFitSnap;
  bool get _still => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    _zoom.addListener(() {
      final tween = _zoomTween;
      if (tween == null) return;
      _view.value = tween
          .evaluate(CurvedAnimation(parent: _zoom, curve: Curves.easeOutCubic));
    });
    _back.addListener(() => _setDrag(_dragFrom * (1 - _back.value)));
    _view.addListener(() => widget.onScale?.call(scale));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(DocumentViewerStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image) {
      _natural = null;
      _resolve();
    }
  }

  /// The picture's real size, for fitting it at any turn.
  void _resolve() {
    final stream = widget.image.resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _unlisten();
    _listener = ImageStreamListener((info, _) {
      if (!mounted) return;
      setState(() => _natural =
          Size(info.image.width.toDouble(), info.image.height.toDouble()));
    }, onError: (_, __) {});
    _stream = stream..addListener(_listener!);
  }

  void _unlisten() {
    final l = _listener;
    if (l != null) _stream?.removeListener(l);
    _listener = null;
  }

  @override
  void dispose() {
    _unlisten();
    _zoom.dispose();
    _back.dispose();
    _view.dispose();
    super.dispose();
  }

  // ── Zoom ────────────────────────────────────────────────────────────────

  void zoomIn() => _zoomTo(steppedScale(scale, zoomIn: true), _centre);
  void zoomOut() => _zoomTo(steppedScale(scale, zoomIn: false), _centre);
  void fit() => _animateTo(Matrix4.identity());

  /// Straight to fit, unanimated: another page is coming in.
  void reset() {
    _zoom.stop();
    _view.value = Matrix4.identity();
  }

  Offset get _centre => _stage.center(Offset.zero);

  void _zoomTo(double next, Offset focal) {
    if (_stage.isEmpty) return;
    _animateTo(next <= kViewerMinScale
        ? Matrix4.identity()
        : zoomedAbout(
            current: _view.value,
            scale: next,
            focal: focal,
            viewport: _stage,
          ));
  }

  void _animateTo(Matrix4 target) {
    _zoom.stop();
    if (_still || !mounted) {
      _view.value = target;
      return;
    }
    _zoomTween = Matrix4Tween(begin: _view.value.clone(), end: target);
    _zoom.forward(from: 0);
  }

  // ── Swipe down to close ─────────────────────────────────────────────────

  void _setDrag(double v) {
    if (v == _drag) return;
    setState(() => _drag = v);
    widget.onDrag?.call(v);
  }

  void _onStart(ScaleStartDetails d) {
    _zoom.stop();
    _back.stop();
    _dragging = d.pointerCount == 1 && _atFit;
  }

  void _onUpdate(ScaleUpdateDetails d) {
    if (!_dragging) return;
    if (d.pointerCount > 1 || !_atFit) {
      _dragging = false;
      _release();
      return;
    }
    _setDrag(math.max(0, _drag + d.focalPointDelta.dy));
  }

  void _onEnd(ScaleEndDetails d) {
    if (!_dragging) return;
    _dragging = false;
    if (closesViewer(_drag, d.velocity.pixelsPerSecond.dy)) {
      widget.onDismiss();
    } else {
      _release();
    }
  }

  void _release() {
    if (_drag == 0) return;
    if (_still) return _setDrag(0);
    _dragFrom = _drag;
    _back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      _stage = constraints.biggest;
      final natural = _natural ??
          Size(widget.aspect * 1000, 1000); // the shape, until it is known
      final picture = TweenAnimationBuilder<double>(
        // Another page starts as it was left, not turning from this one.
        key: ValueKey(widget.image),
        tween: Tween(end: widget.quarterTurns.toDouble()),
        duration: _still ? Duration.zero : kViewerTurn,
        curve: Curves.easeInOutCubic,
        builder: (context, turns, child) {
          final angle = quarterTurnAngle(turns);
          final k = fitScaleAt(natural, _stage, angle);
          return Center(
            child: Transform.rotate(
              angle: angle,
              child: SizedBox(
                width: natural.width * k,
                height: natural.height * k,
                child: child,
              ),
            ),
          );
        },
        child: Semantics(
          image: true,
          label: widget.label,
          child: Image(
            image: widget.image,
            fit: BoxFit.fill,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            excludeFromSemantics: true,
          ),
        ),
      );
      return Transform.translate(
        offset: Offset(0, _drag),
        child: GestureDetector(
          onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
          onDoubleTap: () =>
              _zoomTo(doubleTapScale(scale), _doubleTapAt ?? _centre),
          child: InteractiveViewer(
            transformationController: _view,
            minScale: kViewerMinScale,
            maxScale: kViewerMaxScale,
            clipBehavior: Clip.none,
            onInteractionStart: _onStart,
            onInteractionUpdate: _onUpdate,
            onInteractionEnd: _onEnd,
            child: SizedBox.fromSize(size: _stage, child: picture),
          ),
        ),
      );
    });
  }
}
