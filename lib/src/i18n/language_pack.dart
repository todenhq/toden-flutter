import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart' show getApplicationSupportDirectory;

import '../config/verification_config.dart';
import '../utils/resolve_url.dart';
import 'language.dart';

// ─── Language packs, downloaded ──────────────────────────────────────────────
//
// Bundling all 53 languages cost about 4 MB of every host app, so the flow
// fetches only the language it is shown in, from the server it already talks
// to (Core: /api/kyc/assets/i18n/<code>.json), and keeps it on the device. A
// pack is English text to its translation plus the country names. Kept on
// disk, a pack serves the next flow at once, offline too, and is revalidated
// (an ETag answers 304 when nothing changed). Any failure leaves the flow in
// English: never a broken screen.

/// One language's translations and country names.
class DownloadedPack {
  const DownloadedPack({
    required this.code,
    required this.version,
    required this.texts,
    required this.regions,
  });

  final String code;
  final String version;

  /// English text to its translation.
  final Map<String, String> texts;

  /// Country names by ISO 3166 code.
  final Map<String, String> regions;

  /// The pack in [raw], or null when it is not one for [code].
  static DownloadedPack? parse(Object? raw, String code) {
    if (raw is! Map) return null;
    final version = raw['version'];
    final texts = _stringMap(raw['texts']);
    if (raw['code'] != code || version is! String || texts == null) return null;
    return DownloadedPack(
      code: code,
      version: version,
      texts: texts,
      regions: _stringMap(raw['regions']) ?? const {},
    );
  }

  Map<String, Object> toJson() =>
      {'code': code, 'version': version, 'texts': texts, 'regions': regions};
}

Map<String, String>? _stringMap(Object? value) {
  if (value is! Map) return null;
  final out = <String, String>{};
  for (final entry in value.entries) {
    if (entry.key is! String || entry.value is! String) return null;
    out[entry.key as String] = entry.value as String;
  }
  return out;
}

const Duration _kPackTimeout = Duration(seconds: 8);

/// How long a flow waits for its pack before opening in English (the pack
/// still lands, and is on the device for the next flow).
const Duration kLanguagePackWait = Duration(seconds: 3);

final Map<String, DownloadedPack> _memory = {};
final Map<String, Future<DownloadedPack?>> _pending = {};

/// Where packs are kept on the device. Replaceable in tests.
Future<Directory> Function() languagePackDirectory = getApplicationSupportDirectory;

/// The HTTP client packs are fetched with. Replaceable in tests.
Dio Function() languagePackClient = () => Dio();

/// Where a language's pack is served.
String packUrl(String server, String code) =>
    '${server.replaceAll(RegExp(r'/+$'), '')}/api/kyc/assets/i18n/${Uri.encodeComponent(code)}.json';

/// The pack held in memory for a language, or null. Never reads disk or fetches.
DownloadedPack? heldPack(String code) => _memory[code];

/// A language's translations held in memory, or null (English, or not loaded).
Map<String, String>? languagePack(String code) => _memory[code]?.texts;

/// A language's country names held in memory, or null.
Map<String, String>? regionsIn(String code) => _memory[code]?.regions;

Future<File> _file(String code) async =>
    File('${(await languagePackDirectory()).path}/toden-i18n-$code.json');

Future<DownloadedPack?> _readDisk(String code) async {
  try {
    final file = await _file(code);
    if (!await file.exists()) return null;
    return DownloadedPack.parse(jsonDecode(await file.readAsString()), code);
  } catch (_) {
    return null;
  }
}

Future<void> _writeDisk(DownloadedPack pack) async {
  try {
    final file = await _file(pack.code);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(pack.toJson()));
  } catch (_) {
    // Best-effort: the next flow downloads it again.
  }
}

/// Loads a language's pack: from this device first, then the server (once at
/// a time per language). Resolves the held pack when nothing changed or the
/// network fails, and null for English or when there is none at all.
Future<DownloadedPack?> fetchLanguagePack(String server, String code,
    {Duration timeout = _kPackTimeout}) {
  if (code == kFallbackLanguage) return Future.value(null);
  final inFlight = _pending[code];
  if (inFlight != null) return inFlight;
  final run = () async {
    final held = _memory[code] ?? await _readDisk(code);
    if (held != null) _memory[code] = held;
    try {
      final res = await languagePackClient().get<Object?>(
        packUrl(server, code),
        options: Options(
          headers: held == null ? null : {'If-None-Match': '"${held.version}"'},
          responseType: ResponseType.json,
          validateStatus: (_) => true,
          receiveTimeout: timeout,
          sendTimeout: timeout,
        ),
      ).timeout(timeout);
      if (res.statusCode != 200) return held;
      final data = res.data is String ? jsonDecode(res.data as String) : res.data;
      final pack = DownloadedPack.parse(data, code);
      if (pack == null) return held;
      _memory[code] = pack;
      await _writeDisk(pack);
      return pack;
    } catch (_) {
      return held;
    } finally {
      _pending.remove(code);
    }
  }();
  _pending[code] = run;
  return run;
}

/// Loads the flow's language pack before the flow shows, for at most
/// [kLanguagePackWait]. Never throws.
Future<void> preloadFlowLanguage(VerificationConfig config) async {
  try {
    final code = flowLanguageCodeOf(config);
    if (code == kFallbackLanguage) return;
    final server = resolveBaseUrl(config.apiKey, devUrl: config.devUrl);
    await fetchLanguagePack(server, code).timeout(kLanguagePackWait, onTimeout: () => null);
  } catch (_) {
    // English it is.
  }
}

/// Whether the flow must wait for its pack: another language whose pack is
/// not in memory yet.
bool needsLanguagePack(VerificationConfig config) {
  final code = flowLanguageCodeOf(config);
  return code != kFallbackLanguage && _memory[code] == null;
}

/// The supported language a config's flow is shown in.
String flowLanguageCodeOf(VerificationConfig config) =>
    resolveLanguage(config.language, deviceLanguageTags());

/// Forget every pack held in memory, for tests.
void resetLanguagePacksForTests() {
  _memory.clear();
  _pending.clear();
}

/// Holds [pack] in memory as if downloaded, for tests.
void holdLanguagePackForTests(DownloadedPack pack) => _memory[pack.code] = pack;
