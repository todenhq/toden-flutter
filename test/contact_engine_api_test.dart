import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/services/api_service.dart';

// ─── Phone code engine calls ─────────────────────────────────────────────────
//
// The send keeps 4.5.0's request and typed answer, now carrying the raw body
// and the Date header; its refusal keeps `_mapDioError`'s values exactly and
// exposes what `errorDetailsFrom` drops. Resend and status answer refusals
// instead of throwing, and throw only when no HTTP answer arrived.

class _Reply {
  final int status;
  final Object? body;
  final Map<String, List<String>> headers;
  const _Reply(this.status, this.body, [this.headers = const {}]);
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.replies);
  final List<_Reply?> replies;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final reply = replies.removeAt(0);
    if (reply == null) {
      throw DioException.connectionError(
          requestOptions: options, reason: 'offline');
    }
    final body = reply.body;
    return ResponseBody.fromString(
        body is String ? body : jsonEncode(body), reply.status,
        headers: {
          Headers.contentTypeHeader: [
            body is String ? 'text/html' : Headers.jsonContentType
          ],
          ...reply.headers,
        });
  }

  @override
  void close({bool force = false}) {}
}

VerificationApiService _api(_Adapter adapter) => VerificationApiService(
    baseUrl: 'https://api.example',
    apiKey: 'pk_test_x',
    httpClientAdapter: adapter);

const _date = 'Tue, 17 Nov 2026 10:00:20 GMT';
const _engineBody = {
  'challengeId': 'chal_1',
  'expiresAt': '2026-11-17T10:10:00.000Z',
  'deliveryChannel': 'sms',
  'codeLength': 6,
  'delivery': {'status': 'pending', 'sendCount': 1, 'resendAvailableAt': null},
  'resendAvailableAt': null,
};

void main() {
  test('contactSend posts 4.5.0 body and returns the raw body and the clock',
      () async {
    final adapter = _Adapter([
      const _Reply(200, _engineBody, {
        'date': [_date]
      }),
    ]);
    final res = await _api(adapter).contactSend(
        channel: 'phone',
        destination: '+2348000000000',
        via: 'sms',
        codeLength: 6,
        sessionId: 'hs_1');
    final request = adapter.requests.single;
    expect(request.path, '/api/v1/contact/send');
    expect(request.method, 'POST');
    expect(request.data, {
      'channel': 'phone',
      'destination': '+2348000000000',
      'via': 'sms',
      'codeLength': 6,
      'sessionId': 'hs_1',
    });
    expect(request.headers['X-SDK-Version'], kSdkVersion);
    expect(res, isA<ContactEngineSendResponse>());
    expect(
        (res.challengeId, res.expiresAt, res.deliveryChannel, res.codeLength),
        ('chal_1', '2026-11-17T10:10:00.000Z', 'sms', 6));
    final engine = res as ContactEngineSendResponse;
    expect(engine.raw['delivery'], isA<Map>());
    expect(engine.clock.date, _date);
  });

  test('a send refusal keeps the mapped values and exposes the raw body',
      () async {
    final adapter = _Adapter([
      const _Reply(
          429, {'error': 'send_rate_limited', 'reason': 'destination_limit'}),
    ]);
    final error = await _api(adapter)
        .contactSend(channel: 'phone', destination: '+2348000000000')
        .then<Object?>((_) => null, onError: (Object e) => e);
    expect(error, isA<ContactEngineRefusal>());
    final refusal = error as ContactEngineRefusal;
    expect(refusal.statusCode, 429);
    expect(refusal.error, 'send_rate_limited');
    expect(
        refusal.details,
        errorDetailsFrom(429,
            {'error': 'send_rate_limited', 'reason': 'destination_limit'}));
    expect(refusal.raw?['reason'], 'destination_limit');
  });

  test('a send with no HTTP answer throws the mapped network error', () async {
    final error = await _api(_Adapter([null]))
        .contactSend(channel: 'phone', destination: '+2348000000000')
        .then<Object?>((_) => null, onError: (Object e) => e);
    expect(error, isNot(isA<ContactEngineRefusal>()));
    expect((error as VerificationApiException).error, 'network_error');
  });

  test('resend posts the challenge, session and request id', () async {
    final adapter = _Adapter([const _Reply(200, _engineBody)]);
    final answer = await _api(adapter).contactResend(
        challengeId: 'chal_1',
        sessionId: 'hs_1',
        clientRequestId: 'req_00000001');
    final request = adapter.requests.single;
    expect(request.path, '/api/v1/contact/resend');
    expect(request.data, {
      'challengeId': 'chal_1',
      'sessionId': 'hs_1',
      'clientRequestId': 'req_00000001'
    });
    expect(answer.status, 200);
    expect(answer.body?['delivery'], isA<Map>());
  });

  test('a resend refusal answers with the body, headers and mapped error',
      () async {
    final adapter = _Adapter([
      const _Reply(429, {
        'error': 'resend_too_soon',
        'resendAvailableAt': '2026-11-17T10:00:40.000Z'
      }, {
        'date': [_date],
        'retry-after': ['5']
      }),
    ]);
    final answer = await _api(adapter)
        .contactResend(challengeId: 'chal_1', clientRequestId: 'req_00000001');
    expect(answer.status, 429);
    expect(answer.body?['resendAvailableAt'], '2026-11-17T10:00:40.000Z');
    expect((answer.clock.date, answer.clock.retryAfter), (_date, '5'));
    expect((answer.error as VerificationApiException).error, 'resend_too_soon');
    expect(adapter.requests.single.data, isNot(contains('sessionId')));
  });

  test('a gateway page answers with no body', () async {
    final answer = await _api(
            _Adapter([const _Reply(504, '<html>Gateway Timeout</html>')]))
        .contactResend(challengeId: 'chal_1', clientRequestId: 'req_00000001');
    expect(answer.status, 504);
    expect(answer.body, isNull);
  });

  test('a resend with no HTTP answer throws', () async {
    await expectLater(
      _api(_Adapter([null])).contactResend(
          challengeId: 'chal_1', clientRequestId: 'req_00000001'),
      throwsA(isA<VerificationApiException>()),
    );
  });

  test('status GETs the encoded challenge with the session as a query',
      () async {
    final adapter = _Adapter([
      const _Reply(404, {'error': 'feature_unavailable'})
    ]);
    final answer =
        await _api(adapter).contactChallengeStatus('chal/x', sessionId: 's');
    final request = adapter.requests.single;
    expect(request.method, 'GET');
    expect(request.uri.toString(),
        'https://api.example/api/v1/contact/challenges/chal%2Fx?sessionId=s');
    expect(answer.status, 404);
    expect(answer.body?['error'], 'feature_unavailable');
  });

  test('status sends a sessionless bearer in its header only, beside the key',
      () async {
    final adapter = _Adapter([
      const _Reply(200, _engineBody),
      const _Reply(200, _engineBody),
    ]);
    await _api(adapter)
        .contactChallengeStatus('chal_1', challengeToken: 'rt_Q2hhbGxlbmdlQmVhcmVyMDE');
    await _api(adapter).contactChallengeStatus('chal_1', sessionId: 's');
    final [withToken, plain] = adapter.requests;
    expect(withToken.headers[kChallengeTokenHeader], 'rt_Q2hhbGxlbmdlQmVhcmVyMDE');
    expect(withToken.headers['Authorization'], 'Bearer pk_test_x');
    expect(withToken.uri.toString(),
        'https://api.example/api/v1/contact/challenges/chal_1');
    expect(plain.headers.containsKey(kChallengeTokenHeader), isFalse);
  });

  test('resend posts a sessionless bearer and length, and no length without one',
      () async {
    final adapter = _Adapter([
      const _Reply(200, _engineBody),
      const _Reply(200, _engineBody),
    ]);
    await _api(adapter).contactResend(
        challengeId: 'chal_1',
        clientRequestId: 'req_00000001',
        switchTo: 'sms',
        resendToken: 'rt_Q2hhbGxlbmdlQmVhcmVyMDE',
        codeLength: 6);
    await _api(adapter).contactResend(
        challengeId: 'chal_1', clientRequestId: 'req_00000002', codeLength: 6);
    expect(adapter.requests[0].data, {
      'challengeId': 'chal_1',
      'clientRequestId': 'req_00000001',
      'switchTo': 'sms',
      'resendToken': 'rt_Q2hhbGxlbmdlQmVhcmVyMDE',
      'codeLength': 6,
    });
    expect(adapter.requests[1].data,
        {'challengeId': 'chal_1', 'clientRequestId': 'req_00000002'});
    expect(adapter.requests[0].headers.containsKey(kChallengeTokenHeader),
        isFalse);
  });
}
