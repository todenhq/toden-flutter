import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../services/nfc_reader.dart';
import 'icons/icons.dart';

// ─── The chip read ring ───────────────────────────────────────────────────────
//
// The chip read, once the chip is found (redesigned 2026-12-02, with the
// document scanner): one ring that fills as the read goes, the chip in its
// middle, and the current step in plain words. It replaced a four-line
// checklist of ticks and spinners.
//
// Android has no system sheet for a chip read, so this is what keeps a person
// from lifting the document mid-read: the ring keeps moving, and the words say
// to keep still. Once read, the ring closes and the tick a captured side shows
// (captured_tick.dart: a green ticked circle that pops in) sits in its middle.
// Mirrors the React Native SDK's screens/nfc/NfcReadRing.tsx.

/// The read's steps after the chip is found, in order. `waiting` (and
/// `repositionNeeded`, still waiting) are not steps: they are the state before
/// any step starts, shown with the illustration. Flutter's read has no
/// separate "extra details" stage, so it has four steps where RN has five.
const List<NfcReadStage> kNfcRingSteps = [
  NfcReadStage.authenticating,
  NfcReadStage.readingData,
  NfcReadStage.readingSecurity,
  NfcReadStage.readingPhoto,
];

/// PURE. How far round the ring a stage is: halfway through its own step, so
/// the ring is visibly moving while the step runs, and full once read.
double nfcRingProgress(NfcReadStage stage) {
  if (stage == NfcReadStage.done) return 1;
  final at = kNfcRingSteps.indexOf(stage);
  if (at < 0) return 0;
  return (at + 0.5) / kNfcRingSteps.length;
}

/// Whether the ring has taken over from the illustration: once the chip is
/// found. While waiting (or asking for the document to be placed again) the
/// illustration still shows where to hold the phone.
bool nfcRingShowing(NfcReadStage stage) =>
    stage != NfcReadStage.waiting && stage != NfcReadStage.repositionNeeded;

/// How long the closed ring's tick stays before the success panel: the
/// captured tick's own hold (captured_tick.dart, 600ms), long enough to
/// register, short enough not to wait on.
const Duration kNfcTickHold = Duration(milliseconds: 600);

/// The ring's words once the chip is read: the iOS sheet closes on the same.
const String kNfcRingDoneLabel = kNfcSheetDone;
/// The line under the ring while it reads, in English; the key is
/// [kNfcRingKeepStillKey].
const String kNfcRingKeepStill = 'Keep still until this finishes.';

/// The key of [kNfcRingKeepStill].
const String kNfcRingKeepStillKey = 'nfc.ring.keepStill';

const double _size = 168;
const double _stroke = 6;

class NfcReadRing extends StatefulWidget {
  const NfcReadRing({super.key, required this.stage});

  final NfcReadStage stage;

  @override
  State<NfcReadRing> createState() => _NfcReadRingState();
}

class _NfcReadRingState extends State<NfcReadRing> with SingleTickerProviderStateMixin {
  late final AnimationController _tick;
  String? _said;

  bool get _done => widget.stage == NfcReadStage.done;
  String get _label => _done
      ? nfcSheetLine(kNfcRingDoneLabel, context.verificationText)
      : widget.stage.labelIn(context.verificationText);

  @override
  void initState() {
    super.initState();
    _tick = AnimationController(vsync: this);
    // Felt as the chip is found (this ring first shows then), so a person
    // watching the passport, not the screen, knows to keep still.
    HapticFeedback.lightImpact();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _announce();
      if (_done) _popTick();
    });
  }

  @override
  void didUpdateWidget(covariant NfcReadRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stage != widget.stage) {
      _announce();
      if (_done) _popTick();
    }
  }

  /// Said as each step starts. Android reads the live region below; iOS has
  /// none, so it is announced.
  void _announce() {
    if (!mounted || _said == _label) return;
    _said = _label;
    if (!Platform.isIOS) return;
    SemanticsService.sendAnnouncement(View.of(context), _label, Directionality.of(context));
  }

  /// The tick pops in once read; it fades in with reduced motion.
  void _popTick() {
    if (!mounted) return;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _tick.value = 0;
    if (still) {
      _tick.animateTo(1, duration: const Duration(milliseconds: 120));
    } else {
      _tick.animateWith(SpringSimulation(
        const SpringDescription(mass: 0.8, stiffness: 220, damping: 14),
        0,
        1,
        0,
      ));
    }
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final progress = nfcRingProgress(widget.stage);
    final label = _label;

    return Semantics(
      label: context.verificationText('nfc.ring.reading'),
      value: '${(progress * 100).round()}%, $label',
      liveRegion: true,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: SizedBox.square(
              dimension: _size,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // The ring eases to each step rather than jumping to it.
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: progress),
                    duration: Duration(milliseconds: still ? 0 : (_done ? 220 : 450)),
                    curve: Curves.easeOutCubic,
                    builder: (context, drawn, _) => CustomPaint(
                      key: const Key('nfc-read-ring'),
                      size: const Size.square(_size),
                      painter: _RingPainter(
                        progress: drawn,
                        track: colors.border,
                        fill: _done ? UiColors.success : colors.primary,
                      ),
                    ),
                  ),
                  if (_done)
                    AnimatedBuilder(
                      animation: _tick,
                      builder: (context, _) {
                        final t = _tick.value;
                        return Opacity(
                          opacity: t.clamp(0.0, 1.0),
                          child: Transform.scale(
                            scale: still ? 1 : 0.6 + 0.4 * t,
                            child: const _TickCircle(),
                          ),
                        );
                      },
                    )
                  else
                    Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0x14 / 255),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: UiIcon(UiIcons.nfc, size: 40, color: colors.primary),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: UiSpacing.lg),
          Text(label, style: text.heading3, textAlign: TextAlign.center),
          if (!_done) ...[
            const SizedBox(height: UiSpacing.xs),
            Text(
              context.verificationText(kNfcRingKeepStillKey),
              style: text.bodyMedium.copyWith(color: colors.textMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

/// The ticked circle a captured side shows (captured_tick.dart), at the
/// ring's middle.
class _TickCircle extends StatelessWidget {
  const _TickCircle();

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('nfc-read-ring-tick'),
        width: 72,
        height: 72,
        decoration: const BoxDecoration(color: UiColors.success, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: const CustomPaint(size: Size.square(36), painter: _TickPainter()),
      );
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.progress, required this.track, required this.fill});

  final double progress;
  final Color track;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: (size.width - _stroke) / 2);
    canvas.drawArc(
      rect,
      0,
      2 * math.pi,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke,
    );
    if (progress <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      Paint()
        ..color = fill
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.progress != progress || old.track != track || old.fill != fill;
}

/// The tick itself: M5 13 l4 4 L19 7 on a 24 grid, white, 3 wide, rounded.
class _TickPainter extends CustomPainter {
  const _TickPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    canvas.drawPath(
      Path()
        ..moveTo(5 * k, 13 * k)
        ..lineTo(9 * k, 17 * k)
        ..lineTo(19 * k, 7 * k),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * k
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _TickPainter oldDelegate) => false;
}
