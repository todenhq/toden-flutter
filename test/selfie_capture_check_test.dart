import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/selfie_capture_check.dart';

// The web SDK's lib/selfie-capture-check.test.ts, for the same rules.

void main() {
  group('selfieRetakeAdvice', () {
    test('asks nothing of a selfie the comparison can read, or when the check could not answer', () {
      expect(selfieRetakeAdvice(const SelfieCaptureCheckResult(face: true, usable: true), 0), isNull);
      expect(selfieRetakeAdvice(const SelfieCaptureCheckResult(), 0), isNull);
      expect(selfieRetakeAdvice(null, 0), isNull);
    });

    test('holds Continue back when no face could be read, until the retakes run out', () {
      const noFace = SelfieCaptureCheckResult(face: false, usable: false, problem: 'no_face');
      expect(selfieRetakeAdvice(noFace, 0), const SelfieRetakeAdvice(problem: 'no_face', canContinue: false));
      expect(selfieRetakeAdvice(noFace, kMaxForcedSelfieRetakes), const SelfieRetakeAdvice(problem: 'no_face', canContinue: true));
    });

    test('asks for a retake of a blurry, dark or distant face, with Continue anyway', () {
      for (final problem in ['blurry', 'dark', 'small']) {
        final result = SelfieCaptureCheckResult(face: true, usable: false, problem: problem);
        expect(selfieRetakeAdvice(result, 0), SelfieRetakeAdvice(problem: problem, canContinue: true));
      }
    });
  });

  group('SelfieCaptureCheckResult.fromJson', () {
    test('reads the answer, and treats anything unknown as no problem', () {
      final r = SelfieCaptureCheckResult.fromJson({'face': false, 'usable': false, 'problem': 'no_face'});
      expect(r.problem, 'no_face');
      expect(SelfieCaptureCheckResult.fromJson({'face': 'yes', 'problem': 'shiny'}).problem, isNull);
      expect(SelfieCaptureCheckResult.fromJson({'face': 'yes'}).face, isNull);
    });
  });

  test('selfieProblemMessage says what to do', () {
    expect(selfieProblemMessage('no_face'), contains('could not see your face'));
    expect(selfieProblemMessage('dark'), contains('brighter'));
  });
}
