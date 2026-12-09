import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'nfc_scan_painter.dart';

/// The NFC scan illustration, ported 1:1 from the web SDK's
/// `NfcScanIllustration` — same 320×240 geometry, same three beats: a
/// document with a CHIP, a phone held over it, a FIELD between them.
///
/// Animated with the React Native SDK (2026-12-02; the web follows when it is
/// ported): the document and the phone slide together, the field switches on
/// once they meet, and the phone leans in with each pulse. Simplified the same
/// day: no glow rings behind the arcs, three arcs not four, finer lines, a
/// calmer tilt, and the phone without its buttons and caption bars. With
/// reduced motion everything simply stands in place. Mirrors RN's
/// screens/nfc/NfcScanIllustration.tsx.
///
/// Same footprint as the web too: full width up to 384 (`max-w-sm`), 320:240.
class NfcScanIllustration extends StatefulWidget {
  const NfcScanIllustration({super.key});

  @override
  State<NfcScanIllustration> createState() => _NfcScanIllustrationState();
}

/// The intro's beats: the two meet over 600ms, the field comes on from 450ms
/// for 400ms, and the lean starts at 700ms.
const Duration kNfcScanIntro = Duration(milliseconds: 850);
const double _arriveEnd = 600 / 850;
const double _fieldStart = 450 / 850;
const double _leanStart = 700 / 850;

class _NfcScanIllustrationState extends State<NfcScanIllustration>
    with TickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );
  late final AnimationController _intro = AnimationController(vsync: this, duration: kNfcScanIntro);

  @override
  void dispose() {
    _pulse.dispose();
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Same rule as the web's reduced-motion media query: the pulse stops and
    // the arcs stay visible at their base opacity; the two stand in place.
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion) {
      _pulse.stop();
      _intro.value = 1;
    } else {
      if (!_pulse.isAnimating) _pulse.repeat();
      if (_intro.isDismissed) _intro.forward();
    }

    return Center(
      child: Semantics(
        image: true,
        label: context.verificationText('nfc.illustration.label'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 384),
          child: AspectRatio(
            aspectRatio: 320 / 240,
            child: AnimatedBuilder(
              animation: _intro,
              builder: (context, _) {
                final t = _intro.value;
                return CustomPaint(
                  painter: NfcScanPainter(
                    colors: context.myazaColors,
                    pulse: _pulse,
                    reduceMotion: reduceMotion,
                    arrive: Curves.easeOutCubic.transform((t / _arriveEnd).clamp(0.0, 1.0)),
                    fieldIn: Curves.easeOutQuad
                        .transform(((t - _fieldStart) / (1 - _fieldStart)).clamp(0.0, 1.0)),
                    leanIn: ((t - _leanStart) / (1 - _leanStart)).clamp(0.0, 1.0),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
