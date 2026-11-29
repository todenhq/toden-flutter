import 'package:flutter/material.dart';

import '../config/theme.dart';
import 'icons/icons.dart';

// A bank's logo beside its name in the bank account step. Mirrors the RN SDK's
// components/BankLogo.tsx.
//
// A logo fills a white circle (a square logo becomes a round badge, a wordmark
// sits across it), white in both themes because logos are drawn for white.
// Around it, touching it, runs a thick ring in the logo's own colour (served
// with the bank list as `logoColor`), strong enough to read as the bank's own
// colour and a little transparent so it frames the logo rather than
// competing. While a logo loads the circle is a quiet placeholder and the logo
// fades in once it arrives, so a long list never pops. A bank with no logo, or
// one that fails to load, shows a bank building in the organisation's colour,
// ringed the same way.

const double _ringAlpha = 0.55;

/// `#rrggbb` as a colour, or null for anything else.
Color? _hexColor(String? hex) {
  if (hex == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
  return Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
}

class BankLogo extends StatelessWidget {
  final String? logo;
  final String? color;

  /// The whole mark, ring included: 44 in the list, 32 in the field.
  final double size;

  const BankLogo({super.key, this.logo, this.color, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final ringWidth = size >= 40 ? 4.0 : 3.0;
    final brandRing = colors.primary.withValues(alpha: _ringAlpha);

    Widget ring(Color ringColor, Widget child) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: ringColor, width: ringWidth)),
          child: ClipOval(child: child),
        );

    final fallback = ring(
      brandRing,
      ColoredBox(
        color: colors.primary100,
        child: Center(child: UiIcon(UiIcons.landmark, size: (size - 2 * ringWidth) * 0.5, color: colors.primary)),
      ),
    );
    final url = logo;
    if (url == null) return ExcludeSemantics(child: fallback);

    final logoRing = _hexColor(color)?.withValues(alpha: _ringAlpha) ?? brandRing;
    return ExcludeSemantics(
      child: Image.network(
        url,
        fit: BoxFit.contain,
        // Opacity only, which reduced motion allows; a cached logo is drawn at once.
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          final loaded = wasSynchronouslyLoaded || frame != null;
          return ring(
            logoRing,
            ColoredBox(
              color: loaded ? Colors.white : colors.backgroundSecondary,
              child: AnimatedOpacity(
                opacity: loaded ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                child: SizedBox.expand(child: child),
              ),
            ),
          );
        },
        errorBuilder: (context, error, stack) => fallback,
      ),
    );
  }
}
