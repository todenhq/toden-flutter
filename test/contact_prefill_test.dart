import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/contact_prefill.dart';
import 'package:toden_flutter/src/config/verification_config.dart';

// The phone step opens on the number the organisation passed at session start
// (userData.phone, 2026-11-30). Synthetic numbers.
void main() {
  test('an international number opens ready to send', () {
    final seed = seededPhone('+2348031234567', 'NG');
    expect(seed.e164, '+2348031234567');
    expect(seed.valid, isTrue);
  });

  test('nothing, or a number without its country code, opens empty', () {
    expect(seededPhone(null, 'NG').e164, '');
    expect(seededPhone('08031234567', 'NG').e164, '');
  });

  test("the session's own `phone` key reads as the phone number", () {
    expect(UserData.fromJson({'phone': '+2348031234567'}).phoneNumber, '+2348031234567');
    expect(UserData.fromJson({'phoneNumber': '+254712345678', 'phone': '+2348031234567'}).phoneNumber, '+254712345678');
  });
}
