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

  group('Core\'s reason (no_colour)', () {
    test('no_colour wins over the problem older SDKs read, and is held like no face', () {
      final r = SelfieCaptureCheckResult.fromJson(
          {'face': true, 'usable': false, 'problem': 'dark', 'colour': false, 'reason': 'no_colour'});
      expect(r.colour, isFalse);
      expect(r.reason, 'no_colour');
      expect(r.problem, 'dark');
      expect(selfieRetakeAdvice(r, 0), const SelfieRetakeAdvice(problem: 'no_colour', canContinue: false));
      expect(selfieRetakeAdvice(r, kMaxForcedSelfieRetakes),
          const SelfieRetakeAdvice(problem: 'no_colour', canContinue: true));
      expect(selfieProblemMessage('no_colour'), contains('black and white'));
    });

    test('an unknown reason falls back to the problem', () {
      final r = SelfieCaptureCheckResult.fromJson(
          {'face': true, 'usable': false, 'problem': 'blurry', 'reason': 'glare_from_the_future'});
      expect(r.reason, isNull);
      expect(selfieRetakeAdvice(r, 0), const SelfieRetakeAdvice(problem: 'blurry', canContinue: true));
    });

    test('no reason is the old behaviour', () {
      final r = SelfieCaptureCheckResult.fromJson({'face': true, 'usable': false, 'problem': 'dark'});
      expect(r.reason, isNull);
      expect(r.colour, isNull);
      expect(selfieRetakeAdvice(r, 0), const SelfieRetakeAdvice(problem: 'dark', canContinue: true));
    });

    test('reads colour only as a real boolean', () {
      expect(SelfieCaptureCheckResult.fromJson({'colour': true}).colour, isTrue);
      expect(SelfieCaptureCheckResult.fromJson({'colour': 'no'}).colour, isNull);
      expect(SelfieCaptureCheckResult.fromJson({'reason': 7}).reason, isNull);
      // A colour face with no problem asks nothing.
      expect(
          selfieRetakeAdvice(
              SelfieCaptureCheckResult.fromJson({'face': true, 'usable': true, 'colour': true}), 0),
          isNull);
    });
  });

  test('selfieProblemMessage says what to do', () {
    expect(selfieProblemMessage('no_face'), contains('could not see your face'));
    expect(selfieProblemMessage('dark'), contains('brighter'));
  });
}
