import 'package:country_flags/country_flags.dart';
import 'package:flutter/material.dart';

import '../config/flag_accents.g.dart';
import '../config/theme.dart';

// ─── Country flag ─────────────────────────────────────────────────────────────
//
// Small circular country flag — the Flutter mirror of the web SDK's
// `CountryFlag` component (which uses `country-flag-icons`). Renders nothing for
// an unknown/null country.

class UiCountryFlag extends StatelessWidget {
  /// ISO-3166 alpha-2 code of the country whose flag to show (e.g. `'NG'`).
  final String? country;

  /// Diameter of the circular flag in logical pixels.
  final double size;

  const UiCountryFlag({
    super.key,
    required this.country,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    final code = country?.toUpperCase();
    if (code == null || code.isEmpty) return const SizedBox.shrink();

    return CountryFlag.fromCountryCode(
      code,
      height: size,
      width: size,
      shape: const Circle(),
    );
  }
}

/// A flag as the country sheets draw it, the way the bank list draws a bank
/// (bank_logo.dart, user request 2026-12-01): the flag fills a circle, and
/// around it, touching it, runs a thick ring in the flag's own accent
/// (config/flag_accents.g.dart) at 55%, so it reads as the country's colour
/// and frames the flag rather than competing. 44 in a list, 32 in a field,
/// 72 as a sheet's hero, 24 on a button. A
/// country with no accent is ringed in the organisation's colour.
class UiFlagMark extends StatelessWidget {
  final String? country;

  /// The whole mark, ring included.
  final double size;

  const UiFlagMark({super.key, required this.country, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final code = country?.toUpperCase();
    if (code == null || code.isEmpty) return SizedBox(width: size, height: size);
    final ringWidth = size >= 64 ? 5.0 : (size >= 40 ? 4.0 : (size >= 28 ? 3.0 : 2.0));
    final ring = flagAccentOf(code)?.withValues(alpha: 0.55) ??
        context.myazaColors.primary.withValues(alpha: 0.55);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: ring, width: ringWidth),
        ),
        // The flag is already cut to a circle; it fills the ring's inside.
        child: Center(child: UiCountryFlag(country: code, size: size - 2 * ringWidth)),
      ),
    );
  }
}

/// The flag's accent colour, or null for a code with none.
Color? flagAccentOf(String code) {
  final hex = kFlagAccents[code.toUpperCase()];
  if (hex == null) return null;
  return Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
}
