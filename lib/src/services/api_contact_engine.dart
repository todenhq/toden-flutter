part of 'api_service.dart';

// ─── Phone code engine calls (4.9.0) ─────────────────────────────────────────
//
// The send, resend and status calls of Core's phone code engine. A `part` so
// it reaches the library-private Dio client and `_mapDioError`, like the
// address calls. `contactSend` keeps its signature (test fakes override it)
// and delegates here; its answer and its refusal now also carry the raw body
// and the `Date` / `Retry-After` headers, which the reducer
// (config/contact_engine_state.dart) needs and the typed classes drop.

/// Header values as received, before parsing, and the LOCAL time the answer
/// arrived. Header names are looked up case-insensitively by Dio.
class EngineClock {
  final String? date;
  final String? retryAfter;
  final int receivedAtMs;

  const EngineClock({this.date, this.retryAfter, required this.receivedAtMs});

  factory EngineClock.of(Headers? headers) => EngineClock(
        date: headers?.value('date'),
        retryAfter: headers?.value('retry-after'),
        receivedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
}

/// One answer to a contact call: an HTTP answer ([status] set, [body] the
/// JSON object or null) or a transport failure (no HTTP answer at all).
/// [error] is what today's code would have thrown, so the existing helpers
/// (`endOnSessionRefusal`, `describeSendError`) see the same values.
class EngineAnswer {
  final int? status;
  final Map<String, dynamic>? body;
  final EngineClock clock;
  final Object? error;

  const EngineAnswer.http({
    required int this.status,
    required this.body,
    required this.clock,
    this.error,
  });

  const EngineAnswer.transport({required this.clock, required this.error})
      : status = null,
        body = null;

  bool get isTransport => status == null;
}

/// The header a sessionless code's status read carries its bearer in.
const String kChallengeTokenHeader = 'X-Toden-Challenge-Token';

/// How long a resend or status call may take, the body read included,
/// before it reads as no answer from Core (as on web and React Native,
/// QA3-07). The first send keeps 4.5.0's timeouts.
const Duration kEngineCallDeadline = Duration(seconds: 15);

Map<String, dynamic>? _jsonObject(Object? data) =>
    data is Map ? Map<String, dynamic>.from(data) : null;

/// `POST /contact/send`'s answer: the same four fields, plus the raw body
/// (`delivery`, `resendAvailableAt`) and the clock.
class ContactEngineSendResponse extends ContactSendResponse {
  final Map<String, dynamic> raw;
  final EngineClock clock;

  ContactEngineSendResponse(this.raw, this.clock)
      : super(
          challengeId: raw['challengeId'] as String,
          expiresAt: raw['expiresAt'] as String?,
          deliveryChannel: raw['deliveryChannel'] as String?,
          codeLength:
              raw['codeLength'] is int ? raw['codeLength'] as int : null,
        );
}

/// A refused contact call: exactly what `_mapDioError` produces, plus the raw
/// body (which `errorDetailsFrom` trims) and the clock.
class ContactEngineRefusal extends VerificationApiException {
  final Map<String, dynamic>? raw;
  final EngineClock clock;

  ContactEngineRefusal(VerificationApiException mapped,
      {required this.raw, required this.clock})
      : super(
          statusCode: mapped.statusCode,
          error: mapped.error,
          message: mapped.message,
          details: mapped.details,
        );
}

extension VerificationApiContactEngine on VerificationApiService {
  /// Today's `contactSend` body, moved here verbatim, plus the headers.
  Future<ContactSendResponse> _sendContactCode({
    required String channel,
    required String destination,
    String? country,
    String? via,
    int? codeLength,
    int? maxAttempts,
    String? sessionId,
    Map<String, dynamic>? consent,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/contact/send',
        data: {
          'channel': channel,
          'destination': destination,
          if (country != null) 'country': country,
          if (via != null) 'via': via,
          if (codeLength != null) 'codeLength': codeLength,
          if (maxAttempts != null) 'maxAttempts': maxAttempts,
          if (sessionId != null) 'sessionId': sessionId,
          if (consent != null && channel == 'phone') 'consent': consent,
        },
        options: Options(contentType: 'application/json'),
      );
      return ContactEngineSendResponse(
          response.data!, EngineClock.of(response.headers));
    } on DioException catch (e) {
      final mapped = _mapDioError(e);
      final response = e.response;
      if (response == null) throw mapped;
      throw ContactEngineRefusal(mapped,
          raw: _jsonObject(response.data),
          clock: EngineClock.of(response.headers));
    }
  }

  /// `POST /contact/resend`. Answers every HTTP answer (refusals included);
  /// throws only when no HTTP answer arrived.
  /// [switchTo] `'sms'` is "Text me instead": the same challenge, its code
  /// by SMS. Never WhatsApp, which needs a fresh opt-in. [resendToken] is a
  /// sessionless code's bearer (4.9.0), with the [codeLength] its send asked
  /// for, since Core reads a sessionless code's settings from the body.
  Future<EngineAnswer> contactResend({
    required String challengeId,
    String? sessionId,
    required String clientRequestId,
    String? switchTo,
    String? resendToken,
    int? codeLength,
  }) =>
      _engineCall((cancel) => _dio.post<Object?>(
            '/api/v1/contact/resend',
            data: {
              'challengeId': challengeId,
              if (sessionId != null) 'sessionId': sessionId,
              'clientRequestId': clientRequestId,
              if (switchTo != null) 'switchTo': switchTo,
              if (resendToken != null) 'resendToken': resendToken,
              if (resendToken != null && codeLength != null)
                'codeLength': codeLength,
            },
            options: Options(contentType: 'application/json'),
            cancelToken: cancel,
          ));

  /// `GET /contact/challenges/:id?sessionId=`. Same answer rules as resend.
  /// [challengeToken] is a sessionless code's bearer (4.9.0), sent in the
  /// `X-Toden-Challenge-Token` header only, never in the URL.
  Future<EngineAnswer> contactChallengeStatus(String challengeId,
          {String? sessionId, String? challengeToken}) =>
      _engineCall(
          (cancel) => _dio.get<Object?>(
                '/api/v1/contact/challenges/${Uri.encodeComponent(challengeId)}',
                queryParameters: {if (sessionId != null) 'sessionId': sessionId},
                options: challengeToken == null
                    ? null
                    : Options(
                        headers: {kChallengeTokenHeader: challengeToken}),
                cancelToken: cancel,
              ),
          journey: false);

  /// [journey]: a call with no answer (a transport failure or the 15 s
  /// deadline) is recorded as `network_error`, as the person's resend is;
  /// the background status poll is not (web and RN record the resend only,
  /// as Flutter now does).
  Future<EngineAnswer> _engineCall(
      Future<Response<Object?>> Function(CancelToken cancel) call,
      {bool journey = true}) async {
    final cancel = CancelToken();
    try {
      final response = await call(cancel).timeout(kEngineCallDeadline,
          onTimeout: () {
        cancel.cancel();
        // No answer in time is a network failure, as web and RN record it.
        if (journey) recordJourneyEvent('network_error', detail: 'timeout');
        throw const VerificationApiException(statusCode: 0, error: 'timeout');
      });
      return EngineAnswer.http(
        status: response.statusCode ?? 200,
        body: _jsonObject(response.data),
        clock: EngineClock.of(response.headers),
      );
    } on DioException catch (e) {
      final response = e.response;
      if (response == null) throw _mapDioError(e, recordNetwork: journey);
      return EngineAnswer.http(
        status: response.statusCode ?? 0,
        body: _jsonObject(response.data),
        clock: EngineClock.of(response.headers),
        error: _mapDioError(e, recordNetwork: journey),
      );
    }
  }
}
