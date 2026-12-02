import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/liveness/voice_clips.dart';

// An open choice of gender (`any`, and `off`'s fallback) settles on a female
// voice for about 95 people in 100: calmer and more soothing (2026-12-02).
void main() {
  test('an open choice is female for about 95 people in 100, the same for one person every time', () {
    final female = List.generate(2000, (i) => openVoiceGender('person-$i')).where((g) => g == 'female').length;
    expect(kFemaleVoiceShare, 95);
    expect(female / 2000, greaterThan(0.92));
    expect(female / 2000, lessThan(0.98));
    expect(openVoiceGender('person-7'), openVoiceGender('person-7'));
  });
}
