import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/i18n/language_pack.dart';

// The flow's language pack is downloaded from Core and kept on the device
// (i18n/language_pack.dart): fetched once, revalidated with its version, kept
// through a failed network, and never fetched for English.

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.respond);
  final ResponseBody Function(RequestOptions options) respond;
  final List<RequestOptions> calls = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

const _pack = {
  'code': 'fr',
  'version': 'v1',
  'texts': {'Continue': 'Continuer'},
  'regions': {'NG': 'Nigéria'},
};

ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

void main() {
  late Directory dir;
  late _FakeAdapter adapter;

  void serve(ResponseBody Function(RequestOptions) respond) {
    adapter = _FakeAdapter(respond);
    languagePackClient = () => Dio()..httpClientAdapter = adapter;
  }

  setUp(() async {
    resetLanguagePacksForTests();
    dir = await Directory.systemTemp.createTemp('packs');
    languagePackDirectory = () async => dir;
  });
  tearDown(() => dir.delete(recursive: true));

  test('builds the pack URL on the server the SDK talks to', () {
    expect(packUrl('https://api.example.test/', 'pt-BR'),
        'https://api.example.test/api/kyc/assets/i18n/pt-BR.json');
  });

  test('downloads a pack, keeps it on disk, and serves it without the network next time', () async {
    serve((_) => _json(_pack));
    expect((await fetchLanguagePack('https://s', 'fr'))?.texts['Continue'], 'Continuer');
    expect(languagePack('fr'), {'Continue': 'Continuer'});
    expect(regionsIn('fr'), {'NG': 'Nigéria'});
    resetLanguagePacksForTests();
    serve((_) => throw DioException(requestOptions: RequestOptions()));
    expect((await fetchLanguagePack('https://s', 'fr'))?.version, 'v1');
  });

  test('revalidates with the held version and keeps the pack on a 304', () async {
    serve((_) => _json(_pack));
    await fetchLanguagePack('https://s', 'fr');
    serve((_) => ResponseBody.fromString('', 304));
    expect((await fetchLanguagePack('https://s', 'fr'))?.version, 'v1');
    expect(adapter.calls.single.headers['If-None-Match'], '"v1"');
  });

  test('refuses a body that is not this language’s pack', () async {
    expect(DownloadedPack.parse({..._pack, 'code': 'de'}, 'fr'), isNull);
    serve((_) => _json({'nope': true}));
    expect(await fetchLanguagePack('https://s', 'fr'), isNull);
  });

  test('never fetches English, whose words are the defaults', () async {
    serve((_) => _json(_pack));
    expect(await fetchLanguagePack('https://s', 'en'), isNull);
    expect(adapter.calls, isEmpty);
  });
}
