import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/utils/step_log.dart';

import 'contact_engine_harness.dart';

// ─── Phone code engine: the 15 s deadline on resend and status ───────────────
//
// `POST /contact/resend` and `GET /contact/challenges/:id` give up after 15 s
// and read as no answer from Core, as on web and React Native, so Resend is
// busy for the same time in all three SDKs and the same-id retry follows
// (round 3 decision 1, QA3-07). `POST /contact/send` keeps 4.5.0's timeouts:
// no new deadline. The fake clock of testWidgets runs the timers.

/// Records each request and never answers it; notes when Dio cancels it.
class _SilentAdapter implements HttpClientAdapter {
  final List<String> paths = [];
  bool cancelled = false;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) {
    paths.add(options.path);
    cancelFuture?.then((_) => cancelled = true);
    return Completer<ResponseBody>().future;
  }

  @override
  void close({bool force = false}) {}
}

VerificationApiService _api(HttpClientAdapter adapter) =>
    VerificationApiService(
        baseUrl: 'https://api.example',
        apiKey: 'pk_test_x',
        httpClientAdapter: adapter);

/// Starts [call] and reports how it ended, once it has.
List<Object?> _outcome(Future<Object?> call) {
  final ended = <Object?>[];
  unawaited(call.then(ended.add, onError: (Object e) => ended.add(e)));
  return ended;
}

void main() {
  final calls = <String, Future<Object?> Function(VerificationApiService)>{
    'resend': (api) => api.contactResend(
        challengeId: 'chal_1', clientRequestId: 'req_m5_00000001'),
    'status': (api) => api.contactChallengeStatus('chal_1', sessionId: 's'),
  };

  setUp(StepLog.reset);

  calls.forEach((name, call) {
    testWidgets('$name gives up after 15 s as no answer', (tester) async {
      final adapter = _SilentAdapter();
      final ended = _outcome(call(_api(adapter)));
      await tester.pump(const Duration(milliseconds: 14999));
      expect(adapter.paths, hasLength(1));
      expect(ended, isEmpty);
      expect(adapter.cancelled, isFalse);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(ended, hasLength(1));
      // The request itself is cancelled, not left running.
      expect(adapter.cancelled, isTrue);
      // Thrown, so the controller reads it as a transport failure.
      expect(ended.single, isA<VerificationApiException>());
      expect((ended.single as VerificationApiException).statusCode, 0);
    });
  });

  testWidgets('the first send has no new deadline', (tester) async {
    final adapter = EngineAdapter()
      ..queue(
          '/contact/send',
          EngineReply(200, sendBody(delivery: 'pending'),
              delay: const Duration(seconds: 20)));
    final ended = _outcome(_api(adapter).contactSend(
        channel: 'phone', destination: '+2348031234567', via: 'sms'));
    await tester.pump(const Duration(seconds: 20));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(ended.single, isA<ContactSendResponse>());
  });

  // REL-02: the person's resend timing out is a network failure on the step
  // log, as web and RN record it; the background status check records none.
  for (final (name, recorded) in [('resend', true), ('status', false)]) {
    testWidgets('$name at the deadline records ${recorded ? '' : 'no '}'
        'network_error', (tester) async {
      final ended = _outcome(calls[name]!(_api(_SilentAdapter())));
      await tester.pump(const Duration(seconds: 15));
      await tester.pump();
      expect(ended, hasLength(1));
      final events = ((StepLog.snapshot()?['events'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map((e) => '${e['code']}:${e['detail']}');
      expect(events, recorded ? ['network_error:timeout'] : isEmpty);
    });
  }
}
