import '../services/api_service.dart';

// ─── Phone code engine: a send's answer ──────────────────────────────────────
//
// `contactSend` answers with a typed response or throws; the reducer reads
// one shape for both. Split out of contact_engine_controller.dart for the
// 200-line rule. The original error is kept on the answer, so the legacy
// first-send copy and the session-end helper see exactly what 4.5.0 saw.

/// A send's answer as the reducer reads it. A plain [ContactSendResponse]
/// (a test fake, or an older path) carries no `delivery`, so it is legacy.
EngineAnswer sendAnswerOf(ContactSendResponse res, int receivedAtMs) {
  if (res is ContactEngineSendResponse) {
    return EngineAnswer.http(status: 200, body: res.raw, clock: res.clock);
  }
  return EngineAnswer.http(
    status: 200,
    body: {
      'challengeId': res.challengeId,
      if (res.expiresAt != null) 'expiresAt': res.expiresAt,
      if (res.deliveryChannel != null) 'deliveryChannel': res.deliveryChannel,
      if (res.codeLength != null) 'codeLength': res.codeLength,
    },
    clock: EngineClock(receivedAtMs: receivedAtMs),
  );
}

/// A send's failure as the reducer reads it: an HTTP refusal (with its raw
/// body when the api kept one), else no HTTP answer. [error] is kept, so the
/// first-send copy is today's describer exactly.
EngineAnswer sendFailureOf(Object error, int receivedAtMs) {
  if (error is ContactEngineRefusal) {
    return EngineAnswer.http(
        status: error.statusCode,
        body: error.raw,
        clock: error.clock,
        error: error);
  }
  final clock = EngineClock(receivedAtMs: receivedAtMs);
  if (error is VerificationApiException && error.statusCode > 0) {
    return EngineAnswer.http(
      status: error.statusCode,
      body: {
        ...?error.details,
        'error': error.error,
        if (error.message != null) 'message': error.message,
      },
      clock: clock,
      error: error,
    );
  }
  return EngineAnswer.transport(clock: clock, error: error);
}
