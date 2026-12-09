import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/verification_config.dart'
    show VoiceGuidanceConfig;
import 'package:toden_flutter/src/i18n/english_texts.dart';
import 'package:toden_flutter/src/i18n/language_pack.dart';
import 'package:toden_flutter/src/i18n/translate.dart';
import 'package:toden_flutter/src/liveness/liveness_types.dart';
import 'package:toden_flutter/src/liveness/spoken_prompts.dart';
import 'package:toden_flutter/src/liveness/voice_playback.dart'
    show flowVoiceLanguage, preloadVoiceClips;
import 'package:toden_flutter/src/providers/liveness_provider.dart';

// The liveness step in the flow's language: every line it shows or says goes
// through a key, and the voice is given the shown line, with its English for
// when nothing can say it in the flow's language (liveness_speaker.dart).

void main() {
  test('every keyed liveness line has its English as the default', () {
    for (final entry in kPresenceInstructionKeys.entries) {
      expect(kEnglishTexts[entry.value], entry.key, reason: entry.value);
    }
    expect('Hold still…'.shownWith(defaultText), 'Hold still…');
    expect('Selfie taken'.shownWith(defaultText), 'Selfie taken');
  });

  test('a line is shown in the language its pack gives', () {
    final t = createTextFn(null, 'fr', const {}, {
      'Move to a brighter area': 'Allez dans un endroit plus lumineux',
      'Make sure only your face is visible':
          'Seul votre visage doit être visible',
      'Move closer': 'Rapprochez-vous',
    });
    String shown(String raw) => presenceInstruction(raw, t);
    const base = LivenessState(
        phase: LivenessPhase.challenge, instruction: 'Nod your head');
    expect(spokenPrompts(base, base.copyWith(lightingGuidance: 'dark'), shown),
        ['Allez dans un endroit plus lumineux']);
    expect(
      spokenPrompts(
          base,
          base.copyWith(
              multipleFaces: true,
              instruction: LivenessNotifier.multipleFacesGuidance),
          shown),
      ['Seul votre visage doit être visible'],
    );
    expect(
        spokenPrompts(base, base.copyWith(positionGuidance: 'too_far'), shown),
        ['Rapprochez-vous']);
  });

  group('the spoken line', () {
    const pack = {'Hold still': 'Ne bougez plus'};

    test('knows the English of a translated line, for when nothing can say it in the flow language', () {
      expect(spokenLanguageOf('fr', pack)?.toEnglish('Ne bougez plus'), 'Hold still');
      expect(spokenLanguageOf('fr', pack)?.language, 'fr');
    });

    test('leaves a line the pack lacks as shown, and has nothing to say while the screen is English', () {
      expect(spokenLanguageOf('fr', pack)?.toEnglish('Bonjour Ada'), 'Bonjour Ada');
      expect(spokenLanguageOf('fr', null), isNull);
    });
  });

  group("the flow's language for the voice", () {
    setUp(resetLanguagePacksForTests);
    tearDown(resetLanguagePacksForTests);
    void hold(String code) => holdLanguagePackForTests(DownloadedPack(
        code: code, version: '1', texts: const {'Hold still': 'Ne bougez plus'}, regions: const {}));

    test('an English flow, or a pack not held, keeps the voice language as before', () {
      expect(flowVoiceLanguage(const VoiceGuidanceConfig(), null), isNull);
      expect(flowVoiceLanguage(const VoiceGuidanceConfig(), 'en'), isNull);
      expect(flowVoiceLanguage(const VoiceGuidanceConfig(), 'fr'), isNull,
          reason: 'the screen still shows English');
    });

    test('a held pack in another language is the flow language', () {
      hold('fr');
      final flow = flowVoiceLanguage(const VoiceGuidanceConfig(), 'fr');
      expect(flow?.language, 'fr');
      expect(flow?.toEnglish('Ne bougez plus'), 'Hold still');
    });

    test("the workflow's voice language stays when it is the flow's language", () {
      hold('fr');
      expect(flowVoiceLanguage(const VoiceGuidanceConfig(language: 'fr-CA'), 'fr'), isNull);
    });

    test("the flow's early preload asks for the flow language first, English after", () {
      hold('fr');
      final load = preloadVoiceClips(const VoiceGuidanceConfig(enabled: true),
          baseUrl: 'http://127.0.0.1:7', country: 'SN', userId: 'u', flowLanguage: 'fr');
      expect(load?.language, 'fr');
      expect(load?.fallbackLanguage, 'en-US');
      final english = preloadVoiceClips(const VoiceGuidanceConfig(enabled: true),
          baseUrl: 'http://127.0.0.1:7', country: 'SN', userId: 'u', flowLanguage: 'en');
      expect(english?.language, 'en-US');
      expect(english?.fallbackLanguage, isNull);
      expect(english, isNot(same(load)));
    });
  });
}
