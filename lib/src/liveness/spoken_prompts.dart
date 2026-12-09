import '../providers/liveness_provider.dart'
    show LivenessNotifier, LivenessState;
import 'liveness_speaker.dart' show SpokenLanguage;
import 'liveness_types.dart' show kNoColourLine;

// ─── What the liveness step says ─────────────────────────────────────────────
//
// The words are the ones on screen, and each is a Toden voice clip's text
// (kyc-core docs/VOICE_GUIDANCE.md), so a clip can say it. Each is the raw
// English line: [spokenPrompts] turns every phrase into the words on screen
// (liveness_types.dart presenceInstruction), in the flow's language. The
// speaker is given those words; [spokenLanguageOf] finds their English for
// when nothing can say them in the flow's language.

/// The flow's language for the liveness voice (liveness_speaker.dart): the
/// language the screen is shown in, and the English line for each line shown,
/// for when nothing can say it in that language. Null while the screen is in
/// English (no pack: English, or a pack not downloaded yet, which shows
/// English too). A line the pack does not hold (one with a value filled in,
/// or the workflow's own words) is its own English.
SpokenLanguage? spokenLanguageOf(String flowLanguage, Map<String, String>? pack) {
  if (pack == null) return null;
  // The pack is English text to its translation; the first English line for
  // a translation wins, as two English lines may share one.
  final english = <String, String>{};
  pack.forEach((source, translated) => english.putIfAbsent(translated, () => source));
  return SpokenLanguage(language: flowLanguage, toEnglish: (text) => english[text] ?? text);
}

/// The line for the distance guidance ('too_far', 'too_close', 'off_centre').
String positionGuidanceText(String guidance) => switch (guidance) {
      'too_far' => 'Move closer',
      'too_close' => 'Move further away',
      'off_centre' => 'Centre your face',
      _ => '',
    };

/// The line for the lighting guidance ('dark', 'bright').
String lightingGuidanceText(String guidance) => switch (guidance) {
      'dark' => 'Move to a brighter area',
      'bright' => 'Too bright. Reduce the glare',
      _ => '',
    };

/// The phrases to say for the change from [previous] to [next], in order;
/// each one waits for the one before to finish. [shown] turns a raw
/// line into the words on screen (a workflow may reword it, and another
/// language translates it).
///
/// A camera with no colour comes first (no clip says it: the device voice
/// does), then a second face, then the lighting, then the instruction, which
/// is said whenever its text changes, not only when the phase does: the flash
/// hold, the flash retry, the final capture's guidance, the retake and the
/// gesture restored after a second face are all said. The distance guidance
/// follows when it appears or changes.
List<String> spokenPrompts(
  LivenessState? previous,
  LivenessState next,
  String Function(String raw) shown,
) {
  final phrases = <String>[];
  final lighting = next.lightingGuidance;
  final instructionChanged = previous?.phase != next.phase ||
      previous?.instruction != next.instruction;

  if (next.noColour && previous?.noColour != true) {
    phrases.add(shown(kNoColourLine));
  } else if (next.multipleFaces && previous?.multipleFaces != true) {
    phrases.add(shown(LivenessNotifier.multipleFacesGuidance));
  } else if (lighting != null && previous?.lightingGuidance != lighting) {
    phrases.add(shown(lightingGuidanceText(lighting)));
  } else if (instructionChanged &&
      next.instruction.isNotEmpty &&
      !next.multipleFaces) {
    phrases.add(shown(next.instruction));
  }

  final position = next.positionGuidance;
  if (position != null &&
      previous?.positionGuidance != position &&
      !next.multipleFaces) {
    phrases.add(shown(positionGuidanceText(position)));
  }
  return [
    for (final phrase in phrases)
      if (phrase.isNotEmpty) phrase
  ];
}
