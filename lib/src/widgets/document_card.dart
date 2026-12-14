import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../config/document_card_geometry.dart';
import '../config/theme.dart';
import 'card_turn.dart';

// ─── A captured document, shown as the card it is ────────────────────────────
//
// The picture IS the card (as the console's result page shows a document):
// the document's own shape, filled edge to edge, with a real ID card's corners
// for that shape (never rounder than the workflow's radius), a hairline edge
// and a faint laminate light from the top left. Round it, the selfie camera's
// ring: the same gap and four parts, a finer line, in no colour of its own.
// When it first appears one soft band of light passes across it, as light
// catches a laminated card; with reduced motion it does not.
//
// Tapping it opens the viewer (document_viewer.dart). It says so to a screen
// reader ([semanticLabel], "View the front larger"); nothing is drawn over the
// picture to say it, the press dims it.
//
// A card with two sides ([back], [turn]) turns over between them inside its
// ring, as the scan's sample card turns over (card_turn.dart): the ring stays
// where it is, the card turns in it.
//
// Numbers: config/document_card_geometry.dart. The web and React Native SDKs
// draw the same card.

/// The picture a card or the viewer shows: bytes in memory, else a file.
ImageProvider documentImage({Uint8List? bytes, String? path}) {
  if (bytes != null) return MemoryImage(bytes);
  return FileImage(File(path!));
}

/// The sweep: a short rest, then the light crossing once.
const Duration kCardSweepDelay = Duration(milliseconds: 250);
const Duration kCardSweep = Duration(milliseconds: 1100);

class DocumentCard extends StatefulWidget {
  final ImageProvider image;

  /// The document's shape, width over height.
  final double aspect;

  /// The selfie's ring round the card. Off for a small thumbnail in a row,
  /// which a soft shadow lifts off the page instead.
  final bool ring;

  /// A real card's corners for its shape; false gives the workflow's own
  /// radius (a photo of a page or a building has no card corners to keep).
  final bool cardCorners;

  /// What a screen reader says the card does ("View the front larger").
  final String semanticLabel;

  /// Opens the viewer. Null: a picture only.
  final VoidCallback? onOpen;

  /// Drawn over the picture, inside its corners (the upload's loader).
  final Widget? overlay;

  /// Shown when the picture cannot be drawn (a purged file, HEIC bytes).
  final Widget? fallback;

  /// A corner of its own for a small thumbnail, in place of the card's or
  /// the workflow's (never rounder than the workflow's).
  final double? radius;

  /// The other side of a two-sided card, shown as it turns over.
  final ImageProvider? back;

  /// What a screen reader says the card does on its back ("View the back
  /// larger").
  final String? backSemanticLabel;

  /// How far the card has turned over, in half turns (0 the front, 1 the
  /// back). Without it, or without [back], the card shows [image] only.
  final Animation<double>? turn;

  /// Turns the other way round (a flick going the other way).
  final bool turnMirrored;

  const DocumentCard({
    super.key,
    required this.image,
    required this.aspect,
    required this.semanticLabel,
    this.onOpen,
    this.ring = true,
    this.cardCorners = true,
    this.overlay,
    this.fallback,
    this.radius,
    this.back,
    this.backSemanticLabel,
    this.turn,
    this.turnMirrored = false,
  });

  @override
  State<DocumentCard> createState() => _DocumentCardState();
}

class _DocumentCardState extends State<DocumentCard>
    with SingleTickerProviderStateMixin {
  // One controller for the rest and the crossing, so no timer is left behind
  // when the card leaves before the light has.
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: kCardSweepDelay + kCardSweep,
  );
  bool _pressed = false;

  /// The back's picture, decoded ahead so it is ready when the card turns.
  ImageProvider? _warmed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_sweep.status == AnimationStatus.dismissed &&
        _sweep.value == 0 &&
        !MediaQuery.disableAnimationsOf(context)) {
      _sweep.forward();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  /// [image] decoded at the [width] it is drawn.
  ImageProvider _decoded(
      BuildContext context, ImageProvider image, double width) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2;
    final decodeWidth = (width * dpr).round();
    return decodeWidth > 0
        ? ResizeImage(image, width: decodeWidth, allowUpscaling: false)
        : image;
  }

  void _warm(ImageProvider picture) {
    if (_warmed == picture) return;
    _warmed = picture;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) precacheImage(picture, context, onError: (_, __) {});
    });
  }

  void _setPressed(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final ring = widget.ring;
    return LayoutBuilder(builder: (context, constraints) {
      final outer = constraints.maxWidth.isFinite
          ? constraints.maxWidth
          : constraints.maxHeight * widget.aspect;
      // The ring for this width, as React Native's ringFor (2026-12-12): the
      // full ring on a large card, a finer one on a small page or thumbnail.
      final spec = cardRingFor(outer);
      final reach = ring ? spec.reach : 0.0;
      final inner = math.max(0.0, outer - reach * 2);
      final own = widget.radius;
      final radius = own != null
          ? math.min(own, UiRadius.sm)
          : widget.cardCorners
              ? documentCardRadius(inner, cap: UiRadius.sm)
              : UiRadius.sm;
      final back = widget.back;
      final turn = widget.turn;
      Widget face(int side) => side >= 1 && back != null
          ? _card(context, inner, radius, ring,
              image: back,
              label: widget.backSemanticLabel ?? widget.semanticLabel)
          : _card(context, inner, radius, ring,
              image: widget.image, label: widget.semanticLabel);
      if (back != null && turn != null) _warm(_decoded(context, back, inner));
      final card = back == null || turn == null
          ? face(0)
          : CardTurn(
              turn: turn,
              still: MediaQuery.disableAnimationsOf(context),
              mirrored: widget.turnMirrored,
              face: (_, side) => face(side),
            );
      if (!ring) return card;
      return CustomPaint(
        painter: DocumentCardRingPainter(
          color: colors.textDark.withValues(alpha: 0.25),
          radius: radius,
          ring: spec,
        ),
        child: Padding(padding: EdgeInsets.all(reach), child: card),
      );
    });
  }

  Widget _card(
    BuildContext context,
    double width,
    double radius,
    bool ring, {
    required ImageProvider image,
    required String label,
  }) {
    final corner = BorderRadius.circular(radius);
    final picture = _decoded(context, image, width);
    final open = widget.onOpen;

    Widget card = ClipRRect(
      borderRadius: corner,
      child: AspectRatio(
        aspectRatio: widget.aspect,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: context.myazaColors.backgroundSecondary),
            Image(
              image: picture,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
              errorBuilder: (_, __, ___) =>
                  widget.fallback ?? const SizedBox.shrink(),
            ),
            // The laminate: a faint light from the top left, always there.
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.topLeft,
                    radius: 1.2,
                    colors: [Color(0x1AFFFFFF), Color(0x00FFFFFF)],
                    stops: [0, 0.55],
                  ),
                ),
              ),
            ),
            IgnorePointer(
              child: CustomPaint(painter: _SweepPainter(_sweep)),
            ),
            // The hairline edge, and the light along the top.
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: corner,
                  border: Border.all(color: const Color(0x14FFFFFF)),
                ),
              ),
            ),
            if (_pressed)
              const IgnorePointer(child: ColoredBox(color: Color(0x1F000000))),
            // The tap, under anything drawn over the picture, so a control
            // drawn there keeps its own tap and its own name.
            if (open != null)
              Semantics(
                button: true,
                label: label,
                onTap: open,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: open,
                  onTapDown: (_) => _setPressed(true),
                  onTapUp: (_) => _setPressed(false),
                  onTapCancel: () => _setPressed(false),
                ),
              ),
            if (widget.overlay != null) widget.overlay!,
          ],
        ),
      ),
    );
    if (!ring) {
      card = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: corner,
          boxShadow: const [
            BoxShadow(
                color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 3)),
          ],
        ),
        child: card,
      );
    }
    return card;
  }
}

/// The selfie camera's ring round a card: [kCardRingStroke] wide,
/// [kCardRingGap] clear of it, in [kCardRingParts] parts. Paints across its
/// whole box; the card sits [kCardRingReach] inside it.
class DocumentCardRingPainter extends CustomPainter {
  final Color color;

  /// The card's own corner; the ring's follows it, grown by the gap.
  final double radius;

  /// The ring's line, gap and parts gap for the card's size (cardRingFor).
  final CardRingSpec ring;

  const DocumentCardRingPainter(
      {required this.color, required this.radius, this.ring = kTileRing});

  @override
  void paint(Canvas canvas, Size size) {
    final half = ring.line / 2;
    final rect = (Offset.zero & size).deflate(half);
    if (rect.isEmpty) return;
    final outline = cardOutline(rect, radius + ring.gap + half);
    final metric = outline.computeMetrics().first;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = ring.line
      ..strokeCap = StrokeCap.round;
    for (final part in ringParts(metric.length, gap: ring.partGap)) {
      canvas.drawPath(metric.extractPath(part.from, part.to), paint);
    }
  }

  @override
  bool shouldRepaint(DocumentCardRingPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.radius != radius ||
      oldDelegate.ring != ring;
}

/// The band of light crossing the card once.
class _SweepPainter extends CustomPainter {
  final Animation<double> progress;

  _SweepPainter(this.progress) : super(repaint: progress);

  static final double _rest = kCardSweepDelay.inMilliseconds /
      (kCardSweepDelay + kCardSweep).inMilliseconds;

  @override
  void paint(Canvas canvas, Size size) {
    final v = progress.value;
    if (v <= _rest || v >= 1) return;
    final at = sweepAt((v - _rest) / (1 - _rest));
    if (at.opacity <= 0) return;
    final band = Rect.fromLTWH(
      at.position * size.width - size.width * 0.25,
      0,
      size.width * 1.5,
      size.height,
    );
    final shader = LinearGradient(
      begin: const Alignment(-1, -0.27),
      end: const Alignment(1, 0.27),
      colors: [
        const Color(0x00FFFFFF),
        Color.fromRGBO(255, 255, 255, 0.16 * at.opacity),
        const Color(0x00FFFFFF),
      ],
      stops: const [0.38, 0.5, 0.62],
    ).createShader(band);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_SweepPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
