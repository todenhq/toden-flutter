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
//   no_colour the camera shows a black and white picture (an infrared or
//             night-vision camera), which the face match cannot use: taken
//             again as no_face is (Continue held back), with its own words
//
// Core answers `reason` (add-only, 2026-12-09): one of the four problems, or
// `no_colour`, which wins. It still answers `problem` for older SDKs (a
// colourless face reads there as `dark`), so `reason` is read first and an
// unknown or missing one falls back to `problem`.
//
// After kMaxForcedSelfieRetakes retakes the server still flags, Continue
// anyway is always offered. A missing answer asks nothing. Pure; unit-tested.
// The words are fixed texts (i18n/defaults_config.dart, under the web SDK's
// keys), not in the customisable text contract.

import '../i18n/translate.dart';

/// Whether the face comparison can read the selfie. `false` asks for a
/// retake; `null` was not checked (an older server, a timeout).
class SelfieCaptureCheckResult {
  final bool? face;
  final bool? usable;

  /// `no_face` | `blurry` | `dark` | `small`, or null.
  final String? problem;

  /// Whether the selfie shows colour; null when not checked (an older
  /// server).
  final bool? colour;

  /// Core's reason, read before [problem]: one of [kSelfieProblems] or
  /// `no_colour`; null when absent or unknown.
  final String? reason;

  const SelfieCaptureCheckResult(
      {this.face, this.usable, this.problem, this.colour, this.reason});

  factory SelfieCaptureCheckResult.fromJson(Map<String, dynamic> json) {
    final problem = json['problem'];
    final reason = json['reason'];
    return SelfieCaptureCheckResult(
      // Anything but a real boolean is "could not look", never a problem.
      face: json['face'] is bool ? json['face'] as bool : null,
      usable: json['usable'] is bool ? json['usable'] as bool : null,
      problem: problem is String && kSelfieProblems.contains(problem)
          ? problem
          : null,
      colour: json['colour'] is bool ? json['colour'] as bool : null,
      reason: reason is String && kSelfieReasons.contains(reason)
          ? reason
          : null,
    );
  }

  /// What to ask about: the reason when Core named a known one, else the
  /// problem, as before the reason existed.
  String? get shownProblem => reason ?? problem;
}

/// The problems the server can name. Anything else is ignored.
const Set<String> kSelfieProblems = {'no_face', 'blurry', 'dark', 'small'};

/// The reasons the server can name: the problems, and `no_colour`.
const Set<String> kSelfieReasons = {...kSelfieProblems, 'no_colour'};

/// What to ask of the person.
class SelfieRetakeAdvice {
  final String problem;

  /// Whether Continue anyway is offered.
  final bool canContinue;

  const SelfieRetakeAdvice({required this.problem, required this.canContinue});

  @override
  bool operator ==(Object other) =>
      other is SelfieRetakeAdvice &&
      other.problem == problem &&
      other.canContinue == canContinue;

  @override
  int get hashCode => Object.hash(problem, canContinue);
}

/// Retakes after which Continue anyway is always offered.
const int kMaxForcedSelfieRetakes = 2;

/// The retake button's label while the check asks for one.
const String kSelfieCheckRetake = 'Take it again';

/// The line shown while the check answers.
const String kSelfieCheckChecking = 'Checking your selfie…';

/// The text key for each problem the check names.
const Map<String, String> _messageKeys = {
  'no_face': 'presence.check.noFace',
  'blurry': 'presence.check.blurry',
  'dark': 'presence.check.dark',
  'small': 'presence.check.small',
  // The same sentence as the camera's own check (liveness/camera_colour.dart).
  'no_colour': 'general.camera.noColour',
};

/// What to ask, or null when the selfie is fine or nothing is known.
/// [retakes]: the retakes the check already asked for. [colourCheck]: false
/// while the platform has the camera colour check off
/// (liveness/camera_colour_switch.dart); a `no_colour` then asks nothing.
SelfieRetakeAdvice? selfieRetakeAdvice(
    SelfieCaptureCheckResult? result, int retakes, {bool colourCheck = true}) {
  final problem = result?.shownProblem;
  if (problem == null) return null;
  if (problem == 'no_colour' && !colourCheck) return null;
  // No face and no colour both leave the face match nothing to compare.
  final held = problem == 'no_face' || problem == 'no_colour';
  return SelfieRetakeAdvice(
    problem: problem,
    canContinue: !held || retakes >= kMaxForcedSelfieRetakes,
  );
}

/// The words for a problem.
String selfieProblemMessage(String problem, {TextFn t = defaultText}) =>
    t(_messageKeys[problem] ?? _messageKeys['no_face']!);
