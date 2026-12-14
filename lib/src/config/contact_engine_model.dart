import 'contact_engine_answer.dart';

export 'contact_engine_events.dart';

// ─── Phone code engine: the state ────────────────────────────────────────────
//
// The state the reducer (config/contact_engine_state.dart) works on, split
// out to keep each file inside the 200-line limit; its events and outputs are
// in contact_engine_events.dart. The semantics are the shared contract in
// test/contact_engine_vectors.json, mirrored by the web and React Native SDKs.

enum EngineMode { legacy, engine }

/// Why resend is hidden for this challenge.
enum EngineBlock { limit, paused, destination, gone }

/// Who owns an error's copy: the engine's key, or today's first-send describer.
enum EngineErrorSource { engine, legacy }

class EngineError {
  final String key;
  final String? serverMessage;
  final EngineErrorSource source;

  /// Today's describer output, for a legacy-source error.
  final String? legacyText;

  /// A send limit with a known wait: local ms until another send (the words
  /// count down to it, contact_rate_limit.dart).
  final int? waitUntilMs;

  const EngineError.engine(this.key, [this.serverMessage])
      : source = EngineErrorSource.engine,
        legacyText = null,
        waitUntilMs = null;

  const EngineError.legacy(this.key, String this.legacyText)
      : source = EngineErrorSource.legacy,
        serverMessage = null,
        waitUntilMs = null;

  const EngineError.waiting(this.key, this.waitUntilMs)
      : source = EngineErrorSource.engine,
        serverMessage = null,
        legacyText = null;
}

const Object _keep = Object();

/// The step's challenge as the engine knows it; lives and dies with the step.
class EngineState {
  final EngineMode mode;

  /// A code sent with no session that Core handed a bearer for (4.9.0). The
  /// bearer itself never enters the state: the controller holds it in memory
  /// for this challenge (contact_engine_bearer.dart).
  final bool sessionless;
  final String? challengeId, expiresAt, serverChannel;
  final int? codeLength;
  final EngineDelivery? delivery;
  final int offsetMs;
  final int? capAtMs, retryUntilMs;
  final EngineBlock? block;
  final bool inProgress, retryPending, pollStopped, needsFreshSend;
  final EngineError? error;

  /// The request id kept after Core did not answer a tap, and when (local
  /// ms) the answer that kept it arrived: it is reused for 60 s at most.
  final String? pendingRequestId;
  final int? pendingRequestIdAt;
  final int codeEpoch, generation;

  /// 409 `send_in_progress` answers for the current code (0 again with each
  /// new code): each one gets the status poll a fresh budget (pollBudgetKey).
  final int sendInProgressCount;
  final bool usedUp, newCodeSeen;

  /// Core texted this WhatsApp code by itself (its SMS fallback), as a
  /// status poll showed.
  final bool smsFallback;

  const EngineState({
    this.mode = EngineMode.legacy,
    this.sessionless = false,
    this.challengeId,
    this.expiresAt,
    this.serverChannel,
    this.codeLength,
    this.delivery,
    this.offsetMs = 0,
    this.capAtMs,
    this.retryUntilMs,
    this.block,
    this.inProgress = false,
    this.retryPending = false,
    this.pollStopped = false,
    this.needsFreshSend = false,
    this.error,
    this.pendingRequestId,
    this.pendingRequestIdAt,
    this.codeEpoch = 0,
    this.generation = 0,
    this.sendInProgressCount = 0,
    this.usedUp = false,
    this.newCodeSeen = false,
    this.smsFallback = false,
  });

  bool get isEngine => mode == EngineMode.engine;

  /// Nullable fields take [_keep] to stay as they are.
  EngineState copyWith({
    EngineMode? mode,
    bool? sessionless,
    Object? challengeId = _keep,
    Object? expiresAt = _keep,
    Object? serverChannel = _keep,
    Object? codeLength = _keep,
    Object? delivery = _keep,
    int? offsetMs,
    Object? capAtMs = _keep,
    Object? retryUntilMs = _keep,
    Object? block = _keep,
    bool? inProgress,
    bool? retryPending,
    bool? pollStopped,
    bool? needsFreshSend,
    Object? error = _keep,
    Object? pendingRequestId = _keep,
    Object? pendingRequestIdAt = _keep,
    int? codeEpoch,
    int? generation,
    int? sendInProgressCount,
    bool? usedUp,
    bool? newCodeSeen,
    bool? smsFallback,
  }) {
    T? pick<T>(Object? next, T? current) =>
        identical(next, _keep) ? current : next as T?;
    return EngineState(
      mode: mode ?? this.mode,
      sessionless: sessionless ?? this.sessionless,
      challengeId: pick(challengeId, this.challengeId),
      expiresAt: pick(expiresAt, this.expiresAt),
      serverChannel: pick(serverChannel, this.serverChannel),
      codeLength: pick(codeLength, this.codeLength),
      delivery: pick(delivery, this.delivery),
      offsetMs: offsetMs ?? this.offsetMs,
      capAtMs: pick(capAtMs, this.capAtMs),
      retryUntilMs: pick(retryUntilMs, this.retryUntilMs),
      block: pick(block, this.block),
      inProgress: inProgress ?? this.inProgress,
      retryPending: retryPending ?? this.retryPending,
      pollStopped: pollStopped ?? this.pollStopped,
      needsFreshSend: needsFreshSend ?? this.needsFreshSend,
      error: pick(error, this.error),
      pendingRequestId: pick(pendingRequestId, this.pendingRequestId),
      pendingRequestIdAt: pick(pendingRequestIdAt, this.pendingRequestIdAt),
      codeEpoch: codeEpoch ?? this.codeEpoch,
      generation: generation ?? this.generation,
      sendInProgressCount: sendInProgressCount ?? this.sendInProgressCount,
      usedUp: usedUp ?? this.usedUp,
      newCodeSeen: newCodeSeen ?? this.newCodeSeen,
      smsFallback: smsFallback ?? this.smsFallback,
    );
  }
}

const EngineState initialEngineState = EngineState();
