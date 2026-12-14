import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/phone_seed.dart';

// Guards the two behaviours the phone field relies on: national grouping for
// display, and REAL validity from the country's numbering plan rather than the
// 6–15 digit length guess the field used to make. Pinned here because both come
// from the parser package, so an upgrade that changed either would otherwise
// only surface on a device. Both go through config/phone_seed.dart, the one
// place the SDK calls the parser.

String format(String digits, String iso) => formatNationalDigits(digits, iso);

bool isValid(String digits, String iso) => phoneDigitsValid(digits, iso);

void main() {
  group('national formatting', () {
    test('groups a Nigerian mobile number', () {
      final out = format('8031234567', 'NG');
      expect(out.replaceAll(RegExp(r'\s'), ''), '8031234567');
      expect(out, contains(' ')); // actually grouped, not passed through
    });

    test('groups a UK mobile number', () {
      final out = format('7911123456', 'GB');
      expect(out.replaceAll(RegExp(r'\s'), ''), '7911123456');
    });

    test('never shows the national prefix beside the dial code', () {
      // 9.1 of the parser put the trunk 0 into its national format; the field
      // sits next to "+234", so it must stay out of the display.
      expect(format('8031234567', 'NG'), '803 123 4567');
      expect(format('08031234567', 'NG'), '803 123 4567');
      expect(format('07400123456', 'GB'), '7400 123456');
      expect(format('4155550123', 'US'), '(415) 555-0123');
    });

    test('leaves a partial number usable while typing', () {
      expect(() => format('803', 'NG'), returnsNormally);
    });
  });

  group('validity', () {
    test('accepts a real Nigerian mobile number', () {
      expect(isValid('8031234567', 'NG'), isTrue);
    });

    test('rejects a wrong-length Nigerian number', () {
      // 6 digits passed the old length-only heuristic; the numbering plan
      // rejects it.
      expect(isValid('803123', 'NG'), isFalse);
    });

    test('rejects an obviously invalid prefix', () {
      expect(isValid('0000000000', 'NG'), isFalse);
    });
  });
}
