import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show ServerConfigStatus, ServerSdkConfig;
import 'package:toden_flutter/src/services/api_service.dart';

// ─── Uploads name the attempt session, as the web SDK's do ───────────────────
//
// Core counts a document's uploads per attempt from the upload form's
// `sessionId`, and pairs an upload with the capture check run on it. The
// service is built before the session starts, so the id is read at upload
// time. Over 64 characters it is not sent (the web rule). Synthetic ids only.

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(jsonEncode({'mediaId': 'med_1'}), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Map<String, String> _fields(RequestOptions request) =>
    Map.fromEntries((request.data as FormData).fields);

/// The last upload's form (the flow makes other calls of its own meanwhile).
Map<String, String> _lastUpload(_CapturingAdapter adapter) =>
    _fields(adapter.requests.lastWhere((r) => r.path == '/api/v1/upload'));

Future<Map<String, String>> _uploadFields(String? Function()? session) async {
  final adapter = _CapturingAdapter();
  final api = VerificationApiService(
    baseUrl: 'https://api.example',
    apiKey: 'pk_test_x',
    uploadSession: session,
    httpClientAdapter: adapter,
  );
  await api.upload(Uint8List.fromList([1, 2, 3]), 'image/jpeg', MediaType.documentFront);
  return _fields(adapter.requests.single);
}

void main() {
  group('the upload form', () {
    test('carries the session when there is one', () async {
      final fields = await _uploadFields(() => 'ses_attempt_1');
      expect(fields['sessionId'], 'ses_attempt_1');
      expect(fields['type'], MediaType.documentFront);
    });

    test('carries none when there is no session', () async {
      expect((await _uploadFields(null)).containsKey('sessionId'), isFalse);
      expect((await _uploadFields(() => null)).containsKey('sessionId'), isFalse);
      expect((await _uploadFields(() => '')).containsKey('sessionId'), isFalse);
    });

    test('carries none when the id is longer than 64 characters', () async {
      expect((await _uploadFields(() => 'a' * 64))['sessionId'], 'a' * 64);
      expect((await _uploadFields(() => 'a' * 65)).containsKey('sessionId'), isFalse);
    });

    test('a source that throws sends none and still uploads', () async {
      final fields = await _uploadFields(() => throw StateError('x'));
      expect(fields.containsKey('sessionId'), isFalse);
    });
  });

  group('the flow binds its session', () {
    ProviderContainer container({VerificationApiService? provided}) {
      final c = ProviderContainer(overrides: [
        verificationConfigProvider.overrideWithValue(const VerificationConfig(
          apiKey: 'pk_test_stub',
          country: 'NG',
          consentStep: false,
          enableSelfie: false,
          silentCapture: false,
        )),
        verificationApiServiceProvider.overrideWithValue(provided),
        preloadedServerConfigProvider.overrideWithValue(
          const ServerSdkConfig(status: ServerConfigStatus.ready),
        ),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    test('a host-provided service names the current session on its uploads', () async {
      final adapter = _CapturingAdapter();
      final provided = VerificationApiService(
        baseUrl: 'https://api.example',
        apiKey: 'pk_test_x',
        httpClientAdapter: adapter,
      );
      final c = container(provided: provided);
      final notifier = c.read(kYCNotifierProvider.notifier);

      await notifier.api.upload(Uint8List.fromList([1]), 'image/jpeg', MediaType.selfie);
      expect(_lastUpload(adapter).containsKey('sessionId'), isFalse);

      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      notifier.state = notifier.state.copyWith(sessionId: 'ses_attempt_2');
      await notifier.api.upload(Uint8List.fromList([1]), 'image/jpeg', MediaType.selfie);
      expect(_lastUpload(adapter)['sessionId'], 'ses_attempt_2');
    });

    test('the built service reads the session at upload time', () {
      final c = container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      final api = notifier.api;
      expect(api.uploadSession?.call(), isNull);
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      notifier.state = notifier.state.copyWith(sessionId: 'ses_attempt_3');
      expect(api.uploadSession?.call(), 'ses_attempt_3');
    });

    test('a source outliving its flow answers none rather than throwing', () {
      final c = ProviderContainer(overrides: [
        verificationConfigProvider.overrideWithValue(const VerificationConfig(
          apiKey: 'pk_test_stub',
          country: 'NG',
          consentStep: false,
          enableSelfie: false,
          silentCapture: false,
        )),
        preloadedServerConfigProvider.overrideWithValue(
          const ServerSdkConfig(status: ServerConfigStatus.ready),
        ),
      ]);
      final source = c.read(kYCNotifierProvider.notifier).api.uploadSession!;
      c.dispose();
      expect(source(), isNull);
    });
  });
}
