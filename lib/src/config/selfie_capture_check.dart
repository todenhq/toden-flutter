// Reading the server's selfie check into what the person is asked to do.
// Mirrors the web SDK's `lib/selfie-capture-check.ts` and React Native's
// `lib/selfieCaptureCheck.ts` (2026-11-30): a selfie the face comparison
// cannot read would be submitted, charged, and then held or declined, and the
// person sent to do it all again. Asked before they move on instead.
//
//   no_face   the comparison could not read a face: take the liveness step
//             again (Continue held back)
//   blurry    out of focus, too dark or too far: asked to take it again, with
//   dark      Continue anyway
//   small
//
// After kMaxForcedSelfieRetakes retakes the server still flags, Continue
// anyway is always offered. A missing answer asks nothing. Pure; unit-tested.
// The words are fixed English, like the review's soft-photo notice beside
// them: not (yet) in the customisable text contract.

/// Whether the face comparison can read the selfie. `false` asks for a
/// retake; `null` was not checked (an older server, a timeout).
class SelfieCaptureCheckResult {
  final bool? face;
  final bool? usable;

  /// `no_face` | `blurry` | `dark` | `small`, or null.
  final String? problem;

  const SelfieCaptureCheckResult({this.face, this.usable, this.problem});

  factory SelfieCaptureCheckResult.fromJson(Map<String, dynamic> json) {
    final problem = json['problem'];
    return SelfieCaptureCheckResult(
      // Anything but a real boolean is "could not look", never a problem.
      face: json['face'] is bool ? json['face'] as bool : null,
      usable: json['usable'] is bool ? json['usable'] as bool : null,
      problem: problem is String && kSelfieProblems.contains(problem) ? problem : null,
    );
  }
}

/// The problems the server can name. Anything else is ignored.
const Set<String> kSelfieProblems = {'no_face', 'blurry', 'dark', 'small'};

/// What to ask of the person.
class SelfieRetakeAdvice {
  final String problem;

  /// Whether Continue anyway is offered.
  final bool canContinue;

  const SelfieRetakeAdvice({required this.problem, required this.canContinue});

  @override
  bool operator ==(Object other) =>
      other is SelfieRetakeAdvice && other.problem == problem && other.canContinue == canContinue;

  @override
  int get hashCode => Object.hash(problem, canContinue);
}

/// Retakes after which Continue anyway is always offered.
const int kMaxForcedSelfieRetakes = 2;

/// The retake button's label while the check asks for one.
const String kSelfieCheckRetake = 'Take it again';

/// The line shown while the check answers.
const String kSelfieCheckChecking = 'Checking your selfie…';

const Map<String, String> _messages = {
  'no_face': 'We could not see your face clearly enough to match it. Take the selfie again, facing the camera in good light.',
  'blurry': 'Your selfie is blurry, so it may not match. Take it again, holding the phone steady until your face is sharp.',
  'dark': 'Your selfie is too dark, so it may not match. Take it again somewhere brighter, with the light on your face.',
  'small': 'Your face is too far from the camera, so it may not match. Take it again, holding the phone closer.',
};

/// What to ask, or null when the selfie is fine or nothing is known.
/// [retakes]: the retakes the check already asked for.
SelfieRetakeAdvice? selfieRetakeAdvice(SelfieCaptureCheckResult? result, int retakes) {
  final problem = result?.problem;
  if (problem == null) return null;
  return SelfieRetakeAdvice(
    problem: problem,
    canContinue: problem != 'no_face' || retakes >= kMaxForcedSelfieRetakes,
  );
}

/// The words for a problem.
String selfieProblemMessage(String problem) => _messages[problem] ?? _messages['no_face']!;
