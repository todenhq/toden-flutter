import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import '../config/document_guide.dart';
import '../config/guide_outline.dart';
import '../services/document_framing_gate.dart';
import 'captured_tick.dart';
import 'document_scan_painter.dart';

// ─── Document scan overlay ────────────────────────────────────────────────────
//
// The full-screen document guide, redesigned 2026-12-02 ("mature, simpler,
// accessible"; the old one swept a glowing line and turned the frame green or
// amber).
//
// One calm frame: the surround is dimmed so the document is the lit subject,
// and four white corners mark the window. Its states are told by shape and
// motion, never by colour alone:
//
//   searching          the corners breathe, so a still, dark preview still
//                      reads as a camera that is looking (still when the
//                      person has asked for reduced motion)
//   wrongShape/adjust  the corners stop; the instruction above says what to do
//   holding            a white line runs round the frame as the person holds
//                      still: the dwell, drawn where they are already looking
//   ready              the line closes, and the phone taps
//
// The window is exactly documentGuideRect's: the corner gate judges and the
// crop cuts that same rectangle, so the drawing may change but never the
// geometry. Mirrors the React Native SDK's components/viewfinder/ImmersiveGuide.tsx.

class DocumentScanOverlay extends StatefulWidget {
  final DocumentFraming framing;

  /// 0..1 through the stability dwell: drawn as the line round the frame.
  final double progress;

  /// Guide rect aspect (width / height) the document should fill.
  final double aspect;

  /// The free band an upright guide fills (config/document_guide.dart). Null
  /// for a landscape guide, which ignores it.
  final DocumentGuideBand? band;

  /// The side was just taken: the tick shows in the frame (CapturedTick).
  final bool captured;

  /// Read out with the tick ("Front captured").
  final String? capturedAnnouncement;

  const DocumentScanOverlay({
    super.key,
    required this.framing,
    required this.progress,
    required this.aspect,
    this.band,
    this.captured = false,
    this.capturedAnnouncement,
  });

  @override
  State<DocumentScanOverlay> createState() => _DocumentScanOverlayState();
}

class _DocumentScanOverlayState extends State<DocumentScanOverlay>
    with TickerProviderStateMixin {
  // The dwell's line, gliding between the gate's reports (dwellAnimation).
  late final AnimationController _drawn = AnimationController(vsync: this);
  DwellReport? _lastReport;

  // The corners' breath while searching.
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    value: 1,
  );

  bool get _locked =>
      widget.framing == DocumentFraming.holding ||
      widget.framing == DocumentFraming.ready;

  double get _dwell => widget.framing == DocumentFraming.ready
      ? 1
      : _locked
          ? widget.progress.clamp(0.0, 1.0)
          : 0;

  bool _still = false;

  @override
  void initState() {
    super.initState();
    _report();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _syncBreath();
  }

  @override
  void didUpdateWidget(covariant DocumentScanOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.framing;
    // A light tap as the document is held, a firmer one as the side is taken
    // (with its tick, so a shutter pressed by hand is felt too): the moment
    // does not depend on seeing the frame.
    if (widget.framing == DocumentFraming.holding &&
        before != DocumentFraming.holding &&
        before != DocumentFraming.ready) {
      HapticFeedback.lightImpact();
    }
    if (widget.captured && !oldWidget.captured) HapticFeedback.mediumImpact();
    if (widget.framing != before || widget.progress != oldWidget.progress) _report();
    if (widget.framing != before) _syncBreath();
  }

  void _report() {
    final report = DwellReport(_dwell, DateTime.now().millisecondsSinceEpoch);
    final step = dwellAnimation(_lastReport, report);
    _lastReport = report;
    if (_drawn.value == step.toValue && !_drawn.isAnimating) return;
    _drawn.animateTo(
      step.toValue,
      duration: step.duration,
      curve: step.toValue == 0 ? Curves.easeInQuad : Curves.linear,
    );
  }

  /// The corners breathe only while searching, and not at all with reduced
  /// motion.
  void _syncBreath() {
    final searching = widget.framing == DocumentFraming.none;
    if (!searching || _still) {
      _breath.stop();
      _breath.value = 1;
    } else if (!_breath.isAnimating) {
      _breath.value = 1;
      _breath.repeat(reverse: true, min: 0, max: 1);
    }
  }

  @override
  void dispose() {
    _drawn.dispose();
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedBuilder(
            animation: _drawn,
            builder: (context, _) => CustomPaint(
              painter: DocumentScanPainter(
                aspect: widget.aspect,
                band: widget.band,
                scrim: _locked ? kDocumentScrimLocked : kDocumentScrimOpen,
                drawn: _drawn.value,
              ),
            ),
          ),
          if (widget.captured)
            LayoutBuilder(builder: (context, constraints) {
              final rect = documentGuideRect(constraints.biggest, widget.aspect, band: widget.band);
              return Stack(children: [
                Positioned.fromRect(
                  rect: rect,
                  child: CapturedTick(
                    visible: true,
                    announcement: widget.capturedAnnouncement,
                    borderRadius: BorderRadius.circular(kDocumentGuideRadius),
                  ),
                ),
              ]);
            }),
          AnimatedBuilder(
            animation: _breath,
            builder: (context, child) => Opacity(
              // 1 to 0.45 and back, eased in and out, 900ms each way.
              opacity: 0.45 + 0.55 * Curves.easeInOut.transform(_breath.value),
              child: child,
            ),
            child: CustomPaint(
              key: kDocumentGuideCornersKey,
              painter: DocumentGuideCornersPainter(aspect: widget.aspect, band: widget.band),
            ),
          ),
        ],
      ),
    );
  }
}

/// The corner marks' layer, so a test can read whether they breathe.
const kDocumentGuideCornersKey = ValueKey('kyc.document.guideCorners');
