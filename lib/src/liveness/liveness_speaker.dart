import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'voice_clips.dart';

// ─── The liveness speaker ────────────────────────────────────────────────────
//
// Says each liveness prompt: with the workflow's Toden voice when a clip for
// that exact text is loaded, else with the device's speech engine, as before.
// Nothing here throws or makes the flow wait: a manifest that does not come,
// a clip that does not load and a clip that will not play all leave that
// phrase to the device voice. The platform parts sit behind the three
// interfaces below (voice_playback.dart), so tests need no platform channels.
//
// Turn-taking (the same in all three SDKs). A phrase is never cut off
// mid-word: one that arrives while another is being said waits for it to
// finish, then a short pause, and only the NEWEST waiting phrase is said
// (guidance that changed twice meanwhile skips the stale one in between).
// Cutting the last phrase off for every new one made the prompts run into
// each other ("Hold sti- Turn your head"), which a person following them can
// mistake for one garbled instruction.
//
// The flow's language (kyc-core docs/VOICE_GUIDANCE.md, "Other languages",
// 2026-12-07). Where the screen shows a downloaded language pack, each line
// is said in that language by a Toden voice that speaks it, else by the
// device in it when the device has a voice for it, else the line's English
// as before: a French sentence read by an English voice would help nobody.

/// The pause between the end of one phrase and the start of the next. A
/// breath, as between two things a person says to you: at a quarter of a
/// second the prompts came back to back ("Hold still" "Turn your head"
/// "Good.") and read as rushed, barked commands, though each clip alone is
/// calm (user, 2026-11-17). The web SDK's PAUSE_BETWEEN_PHRASES_MS.
const kPauseBetweenPhrases = Duration(milliseconds: 700);

/// PURE. Far longer than any prompt takes to say, at the device voice's
/// slowest: a phrase whose end event never comes is taken as said after it,
/// so the phrases after it are not held up for ever.
Duration longestPhrase(String text) =>
    Duration(milliseconds: 2000 + text.length * 120);

/// How long a phrase whose Toden clip is still on its way waits for it before
/// the device voice says it. The clips start loading when the flow opens
/// (voice_playback.dart preloadVoiceClips), so by the liveness step they are
/// usually in; this covers a slow network on the first run, where the device
/// voice used to say the first prompt or two and then the Toden voice took
/// over (user, 2026-11-20). Never waited when there is no voice, the manifest
/// failed, or the phrase has no clip.
const kFirstClipGrace = Duration(milliseconds: 2000);

/// The flow's language, for a voice that may speak it: the language the
/// screen is shown in (a pack code, e.g. `fr`) and the English line for each
/// of its lines, for when nothing can say it in that language.
class SpokenLanguage {
  const SpokenLanguage({required this.language, required this.toEnglish});

  final String language;
  final String Function(String text) toEnglish;
}

/// The device's speech engine.
abstract interface class DeviceVoice {
  /// Starts saying [text], and calls [onDone] once it has been said, stopped
  /// or has failed. [language] is a BCP-47 tag or pack code to say it in;
  /// null keeps the engine's own language.
  Future<void> speak(String text, {required void Function() onDone, String? language});

  /// Whether the device has any voice for [language] (its primary subtag).
  Future<bool> speaks(String language);
  Future<void> stop();
  Future<void> dispose();
}

/// Plays a clip that [VoiceAssets.clip] made ready.
abstract interface class ClipPlayer {
  /// Sets the platform up for playing beside the camera and microphone.
  Future<void> prepare();

  /// Starts [clip], and calls [onDone] once it has played to the end or has
  /// failed. Throws when it cannot be played.
  Future<void> play(String clip, {required void Function() onDone});
  Future<void> stop();
  Future<void> dispose();
}

/// The server's voice assets.
abstract interface class VoiceAssets {
  /// The manifest. Throws when there is none (the switch is off: 404).
  Future<VoiceManifest> manifest();

  /// Makes one clip ready to play and answers its handle for
  /// [ClipPlayer.play]. Throws when it cannot.
  Future<String> clip(VoiceClipRef ref);
}

/// One voice's clips in one language, loading from [VoiceAssets] in the
/// background from the moment it is made: the manifest, then every clip of
/// the voice at once. Shared by the flow's early preload and the liveness
/// speaker ([VoicePreloads]), so nothing is fetched twice. Never throws.
class VoiceClipLoad {
  VoiceClipLoad(
    this._assets, {
    this.voice,
    required this.language,
    this.fallbackLanguage,
    this.applicant,
    Duration manifestTimeout = kVoiceManifestTimeout,
  }) {
    settled = _run(manifestTimeout);
  }

  final VoiceAssets _assets;

  /// The workflow's own Toden voice: who speaks when the person's country and its neighbours have none.
  final String? voice;

  /// The language to speak in: the flow's pack code or a BCP-47 tag ([clipLanguageOf]).
  final String language;

  /// Spoken in when [language] has no Toden voice: the workflow's voice
  /// language (English). Null where [language] is that language already.
  final String? fallbackLanguage;

  /// Who the prompts are for; the voice is chosen from them once the manifest is in ([pickVoice]).
  final VoiceApplicant? applicant;

  final Completer<Map<String, String>?> _keys = Completer();
  final Map<String, Future<String?>> _clips = {};
  bool _failed = false;
  String? _chosen;

  /// Which of [language] and [fallbackLanguage] the clips are in, once the
  /// manifest has answered; null before then, or when neither has a voice.
  String? get chosenLanguage => _chosen;

  /// Whether the manifest has answered (or failed): from then on
  /// [chosenLanguage] is final.
  bool get manifestAnswered => _keys.isCompleted;

  /// Resolves when the manifest and every clip have answered, however.
  late final Future<void> settled;

  /// Normalised text to phrase key; null when there is no manifest (off,
  /// failed or too slow) or it has no clips for this voice and language.
  Future<Map<String, String>?> get keys => _keys.future;

  /// Whether the manifest never gave clips: a later load may try again.
  bool get failed => _failed;

  /// One phrase's clip, ready to play; null when it did not load. Only
  /// meaningful once [keys] has answered.
  Future<String?> clip(String phraseKey) => _clips[phraseKey] ?? Future<String?>.value();

  Future<void> _run(Duration manifestTimeout) async {
    try {
      final manifest = await _assets.manifest().timeout(manifestTimeout);
      // Only now is it known who speaks, and in which language: the manifest
      // says which voices are whose and what each speaks.
      final pick = _spokenIn(manifest);
      if (pick == null) {
        _failed = true;
        _keys.complete(null);
        return;
      }
      for (final key in pick.keys.values.toSet()) {
        _clips[key] = _assets
            .clip(VoiceClipRef(version: manifest.version, voice: pick.voice, language: pick.lang, phraseKey: key))
            .then<String?>((path) => path, onError: (Object _) => null);
      }
      _chosen = pick.language;
      _keys.complete(pick.keys);
      await Future.wait(_clips.values);
    } catch (_) {
      // No manifest: the device voice speaks.
      _failed = true;
      if (!_keys.isCompleted) _keys.complete(null);
    }
  }

  /// The first of [language] and [fallbackLanguage] a Toden voice speaks,
  /// with that voice, the manifest's key for the language and its phrases;
  /// null when neither has one.
  ({String language, String lang, String voice, Map<String, String> keys})? _spokenIn(VoiceManifest manifest) {
    for (final candidate in [language, fallbackLanguage]) {
      if (candidate == null) continue;
      final lang = clipLanguageOf(manifest, candidate);
      if (lang == null) continue;
      final chosen = pickVoice(manifest, voice: voice, language: candidate, applicant: applicant);
      final keys = chosen == null ? null : manifest.phraseKeysByText(chosen, lang);
      if (chosen != null && keys != null) return (language: candidate, lang: lang, voice: chosen, keys: keys);
    }
    return null;
  }
}

/// Identifies a load among those of the app process: the server, the
/// workflow's voice, both languages (full tag, lower case: `pt-BR` and `pt`
/// are different clips) and the person.
String voiceLoadId(
  String server, {
  String? voice,
  required String language,
  String? fallbackLanguage,
  VoiceApplicant? applicant,
}) =>
    '$server|${voice ?? ''}|${language.toLowerCase()}|${fallbackLanguage?.toLowerCase() ?? ''}|${applicant?.id ?? ''}';

/// The voice loads of this app process, one per server, voice and language,
/// so the flow's early preload and the liveness step share one. A load whose
/// manifest failed is replaced the next time it is asked for.
class VoicePreloads {
  final Map<String, VoiceClipLoad> _loads = {};

  /// The load for [id], made with [create] unless a usable one exists.
  VoiceClipLoad obtain(String id, VoiceClipLoad Function() create) {
    final existing = _loads[id];
    if (existing != null && !existing.failed) return existing;
    return _loads[id] = create();
  }

  @visibleForTesting
  void clear() => _loads.clear();
}

class LivenessSpeaker {
  LivenessSpeaker({
    required bool enabled,
    required DeviceVoice device,
    ClipPlayer? player,
    VoiceAssets? assets,
    VoiceClipLoad? clips,
    SpokenLanguage? flow,
    Duration manifestTimeout = kVoiceManifestTimeout,
    Duration clipGrace = kFirstClipGrace,
  })  : _enabled = enabled,
        _device = device,
        _player = player,
        _assets = assets,
        _preloaded = clips,
        _flow = flow,
        _manifestTimeout = manifestTimeout,
        _clipGrace = clipGrace {
    if (enabled && flow != null) {
      // Asked now, not at the first phrase: by then it is known whether the
      // device can say a line in the flow's language.
      unawaited(device.speaks(flow.language).then((speaks) {
        _deviceSpeaksFlow = speaks;
      }, onError: (Object _) {}));
    }
  }

  final bool _enabled;
  final DeviceVoice _device;
  final ClipPlayer? _player;
  final VoiceAssets? _assets;
  final VoiceClipLoad? _preloaded;
  final Duration _manifestTimeout;
  final Duration _clipGrace;

  /// The flow's language where it is not the voice's own: what is said is the
  /// screen's line in it, by a Toden voice that speaks it, else by the device
  /// in it, else the English line as before (docs/VOICE_GUIDANCE.md, "Other
  /// languages", 2026-12-07). Null where the screen is in the voice's language.
  final SpokenLanguage? _flow;

  /// The device has a voice for the flow's language; false until it says so.
  bool _deviceSpeaksFlow = false;

  /// The clips this speaker plays from, once [start] has been asked for a voice.
  VoiceClipLoad? _load;

  /// Set once the load has settled: from then on nothing is waited for.
  bool _loadSettled = false;

  /// The player made ready, once (memoised so a waiting phrase and the load share it).
  Future<bool>? _playerReady;

  /// Normalised text to phrase key, once the manifest has answered.
  Map<String, String> _keysByText = const {};

  /// Phrase key to a clip ready to play.
  final Map<String, String> _readyClips = {};

  /// The last phrase asked for, normalised: the same phrase twice in a row is
  /// said once (a guidance line set again on every frame, say).
  String? _lastSpoken;

  /// The phrase being said, normalised, until the pause after it is over.
  String? _speaking;

  /// The newest phrase waiting for its turn.
  String? _waiting;

  /// The phrase being said has started to sound (its clip plays, or the
  /// device speaks it) and has not ended. False while it waits for its clip
  /// and during the pause after it.
  bool _sounding = false;

  /// The step has gone ([finish]): nothing new is said, and everything is
  /// released once the last phrase ends.
  bool _closing = false;

  /// Bumped by every phrase and every stop, so a late end event from an
  /// earlier phrase, or a phrase still starting after a stop, is ignored.
  int _turn = 0;

  /// The pause after a phrase, or the watchdog that ends a phrase whose end
  /// never came.
  Timer? _turnTimer;
  bool _disposed = false;
  Future<void>? _clipsLoaded;

  /// Resolves when the clip preload has finished, whatever its outcome.
  @visibleForTesting
  Future<void> get clipsLoaded => _clipsLoaded ?? Future<void>.value();

  /// Starts loading the clips of the voice chosen for [applicant] in
  /// [language] (the voice guidance's), in the background ([voice] is the
  /// workflow's own). With a flow language, its clips are asked for first and
  /// [language]'s only where it has none. Guidance off, the device's voice
  /// chosen, or no player leaves every phrase to the device voice and fetches
  /// nothing.
  void start({String? voice, required String language, VoiceApplicant? applicant, bool deviceVoice = false}) {
    final player = _player;
    if (!_enabled || deviceVoice || player == null) return;
    if (_clipsLoaded != null) return;
    final flow = _flow;
    final load = _preloaded ??
        (_assets == null
            ? null
            : VoiceClipLoad(_assets,
                voice: voice,
                language: flow?.language ?? language,
                fallbackLanguage: flow == null ? null : language,
                applicant: applicant,
                manifestTimeout: _manifestTimeout));
    if (load == null) return;
    _load = load;
    _clipsLoaded = _loadClips(load);
  }

  Future<bool> _preparedPlayer() => _playerReady ??= _player!
      .prepare()
      .then((_) => true, onError: (Object _) => false);

  Future<void> _loadClips(VoiceClipLoad load) async {
    try {
      final keys = await load.keys;
      if (keys == null || _disposed) return;
      if (!await _preparedPlayer() || _disposed) return;
      _keysByText = keys;
      await Future.wait(keys.values.toSet().map((key) async {
        final clip = await load.clip(key);
        if (clip != null && !_disposed) _readyClips[key] = clip;
      }));
    } catch (_) {
      // No manifest, no voice or no audio set-up: the device voice speaks.
    } finally {
      _loadSettled = true;
    }
  }

  /// The words a clip would say for the screen's [text]: the line itself, or
  /// its English where the clips are English (no Toden voice speaks the
  /// flow's language). Null where no clip should: the clips are English but
  /// the device can say the line in the flow's language, which a person
  /// reading it follows better. While the manifest is coming, the line itself.
  String? _clipWords(String text) {
    final flow = _flow;
    final load = _load;
    if (flow == null || load == null || !load.manifestAnswered) return text;
    if (load.chosenLanguage?.toLowerCase() == flow.language.toLowerCase()) return text;
    return _deviceSpeaksFlow ? null : flow.toEnglish(text);
  }

  /// [text]'s clip, ready to play: at once when it is in; while the clips
  /// are still loading, waited for up to [_clipGrace]; else null, for the
  /// device voice. Nothing is waited for with no voice, once loading has
  /// settled, when the manifest failed, or for a phrase with no clip.
  Future<String?> _clipFor(String text) async {
    final words = _clipWords(text);
    final known = words == null ? null : _keysByText[normaliseVoicePhrase(words)];
    if (known != null && _readyClips[known] != null) return _readyClips[known];
    final load = _load;
    if (load == null || _loadSettled) return null;
    try {
      return await _awaitClip(load, text).timeout(_clipGrace);
    } on TimeoutException {
      return null;
    }
  }

  Future<String?> _awaitClip(VoiceClipLoad load, String text) async {
    final keys = await load.keys;
    // Only once the manifest has answered is it known which language the
    // clips are in, and so which words to look for.
    final words = _clipWords(text);
    final key = words == null ? null : keys?[normaliseVoicePhrase(words)];
    if (key == null) return null;
    final clip = await load.clip(key);
    if (clip == null || !await _preparedPlayer()) return null;
    return clip;
  }

  /// Says [text] once the phrase being said has finished. A loaded clip whose
  /// text matches plays; anything else goes to the device voice.
  void speak(String text) {
    if (!_enabled || _disposed || _closing) return;
    final phrase = normaliseVoicePhrase(text);
    if (phrase.isEmpty || phrase == _lastSpoken) return;
    _lastSpoken = phrase;
    if (_speaking != null) {
      _waiting = phrase == _speaking ? null : text;
      return;
    }
    _startPhrase(text);
  }

  void _startPhrase(String text) {
    _speaking = normaliseVoicePhrase(text);
    _sounding = false;
    final turn = ++_turn;
    void finished() => _finishPhrase(turn);
    // The watchdog allows for the wait on a loading clip; it starts over once
    // the phrase actually starts (_say).
    _setTurnTimer(longestPhrase(text) + _clipGrace, finished);
    unawaited(_say(text, turn, finished));
  }

  Future<void> _say(String text, int turn, void Function() finished) async {
    // Nothing should be playing; this only clears a phrase the watchdog ended.
    await _silence();
    if (turn != _turn) return;
    final clip = await _clipFor(text);
    if (turn != _turn || _disposed) return;
    _setTurnTimer(longestPhrase(text), finished);
    _sounding = true;
    if (clip != null && await _played(clip, finished)) return;
    if (turn != _turn) return;
    try {
      await _sayWithDevice(text, finished);
    } catch (_) {
      finished(); // a device voice that fails has finished
    }
  }

  /// The device says the line: in the flow's language where it has a voice
  /// for it, else the English line in the voice's own language.
  Future<void> _sayWithDevice(String text, void Function() finished) {
    final flow = _flow;
    if (flow == null) return _device.speak(text, onDone: finished);
    if (_deviceSpeaksFlow) return _device.speak(text, onDone: finished, language: flow.language);
    return _device.speak(flow.toEnglish(text), onDone: finished);
  }

  Future<bool> _played(String clip, void Function() finished) async {
    try {
      await _player!.play(clip, onDone: finished);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The phrase of [turn] has been said: pause, then say the one waiting.
  /// After [finish] it was the last: everything is released, nothing follows.
  void _finishPhrase(int turn) {
    if (turn != _turn || _speaking == null) return;
    _sounding = false;
    if (_closing) {
      // Ended, or given up on by its watchdog: the phrase is over, so
      // releasing cuts nothing.
      unawaited(_release());
      return;
    }
    _setTurnTimer(kPauseBetweenPhrases, () {
      _speaking = null;
      final next = _waiting;
      _waiting = null;
      if (next != null && !_disposed) _startPhrase(next);
    });
  }

  void _setTurnTimer(Duration after, void Function() run) {
    _turnTimer?.cancel();
    _turnTimer = Timer(after, () {
      _turnTimer = null;
      run();
    });
  }

  /// Forgets the phrase waiting for its turn and lets the one being said
  /// finish (the flash starts: what was asked before it is out of date).
  void skipWaiting() {
    _waiting = null;
    _lastSpoken = _speaking;
  }

  /// Stops whatever is being said, forgets the phrase waiting and the last
  /// phrase, so the next one is said at once even when it repeats it (a retry
  /// starts over).
  Future<void> stop() async {
    _endTurns();
    _lastSpoken = null;
    await _silence();
  }

  void _endTurns() {
    _turn++;
    _turnTimer?.cancel();
    _turnTimer = null;
    _speaking = null;
    _waiting = null;
    _sounding = false;
  }

  /// Stops everything and releases the device voice and the player.
  Future<void> dispose() async {
    _disposed = true;
    _endTurns();
    _readyClips.clear();
    await _silence();
    await _release();
  }

  /// The step is going with its selfie taken. The phrase being said plays to
  /// its end, as on the web, where the step outlives the camera (the
  /// "Checking your selfie" hand-over) and its last words are heard out
  /// rather than cut as the camera leaves. Nothing new is said from here, the
  /// phrase waiting for its turn (or for its clip) is dropped, and the device
  /// voice and the player are released once the phrase ends or its watchdog
  /// fires. With nothing sounding it is [dispose].
  Future<void> finish() async {
    _closing = true;
    _waiting = null;
    _lastSpoken = null;
    if (_speaking == null || !_sounding) return dispose();
  }

  /// The step is going: with its selfie taken, [finish]; else (a person
  /// leaving mid-check) [dispose], so the voice stops at once, as the web's
  /// does when its step unmounts.
  Future<void> leave({required bool selfieTaken}) => selfieTaken ? finish() : dispose();

  Future<void> _release() async {
    _disposed = true;
    _endTurns();
    _readyClips.clear();
    await _quietly(_device.dispose);
    final player = _player;
    if (player != null) await _quietly(player.dispose);
  }

  Future<void> _silence() async {
    final player = _player;
    await Future.wait([
      if (player != null) _quietly(player.stop),
      _quietly(_device.stop),
    ]);
  }

  static Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      // Speech is best-effort: a failure never reaches the flow.
    }
  }
}
