import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import 'dial_codes.g.dart';

// ─── Phone field helpers ─────────────────────────────────────────────────────
//
// The pure half of phone_number_input.dart (200-line rule): splitting a value
// handed down from above into a dial-code country + national digits, national
// grouping for display, and real validity from the country's numbering plan.
// The widget owns the controller and the caret; nothing here touches either.

/// Split a value handed down from above (the register's number, a restored
/// session) into the dial-code country to adopt and the national digits.
///
/// An E.164 ("+2348031234567") is matched against the dial-code table,
/// preferring [currentIso] when its code matches, since +1 alone cannot say
/// US or CA. Bare digits are national digits for [currentIso]; [iso] is then
/// null, meaning "keep the country you have".
({String? iso, String digits}) splitPhoneSeed(String raw, String currentIso) {
  final trimmed = raw.trim();
  final digits = trimmed.replaceAll(RegExp(r'\D'), '');
  if (!trimmed.startsWith('+') || digits.isEmpty) return (iso: null, digits: digits);
  final currentDial = kDialCodes[currentIso] ?? '234';
  String? matchedIso;
  var matchedDial = '';
  if (digits.startsWith(currentDial)) {
    matchedIso = currentIso;
    matchedDial = currentDial;
  } else {
    kDialCodes.forEach((iso, dial) {
      if (digits.startsWith(dial) && dial.length > matchedDial.length) {
        matchedIso = iso;
        matchedDial = dial;
      }
    });
  }
  if (matchedIso == null) return (iso: null, digits: digits);
  return (iso: matchedIso, digits: digits.substring(matchedDial.length));
}

/// National-format the raw digits for display ("8031234567" → "803 123 4567").
/// The grouping leaves out the national prefix: the dial code sits next to the
/// field, and "+234" beside "0803 123 4567" reads as a wrong number. Falls
/// back to the bare digits when the country has no known format.
String formatNationalDigits(String raw, String iso) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return '';
  final formatted = _parse(digits, iso)?.format(format: PhoneNumberFormat.nsn);
  return (formatted ?? '').isEmpty ? digits : formatted!;
}

/// The E.164 value for national digits typed in [iso]'s field
/// ("08031234567" in NG → "+2348031234567").
///
/// Built from the parser's national significant number, never from the digits
/// on screen: the display format is the parser's to change (9.1 added the
/// national prefix to it), and a trunk 0 must not reach the payload. Digits the
/// parser cannot place for [iso] (a partial or unknown number) are used as
/// typed, so the field still emits on every keystroke.
String phoneE164(String raw, String iso) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  final dial = kDialCodes[iso] ?? '234';
  final parsed = _parse(digits, iso);
  final national = parsed != null && parsed.isoCode.name == iso && parsed.nsn.isNotEmpty
      ? parsed.nsn
      : digits;
  return '+$dial$national';
}

/// Real validity from the country's numbering plan, mirroring the web SDK's
/// libphonenumber check: a wrong-length NG number is rejected while a
/// legitimately short number elsewhere is not. Falls back to the 6–15 digit
/// length guess for a country the parser does not cover, rather than blocking
/// the user on it.
bool phoneDigitsValid(String digits, String iso) {
  final parsed = _parse(digits, iso);
  if (parsed == null) return digits.length >= 6 && digits.length <= 15;
  return parsed.isValid();
}

/// [digits] read as a number dialled in [iso], or null when [iso] is not a
/// country the parser knows or the digits cannot be parsed.
PhoneNumber? _parse(String digits, String iso) {
  try {
    final country = IsoCode.values.byName(iso);
    return PhoneNumber.parse(digits, callerCountry: country, destinationCountry: country);
  } catch (_) {
    return null;
  }
}
