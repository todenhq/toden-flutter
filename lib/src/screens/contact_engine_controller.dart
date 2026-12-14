import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/challenge_poller.dart';
import '../config/contact_engine_bearer.dart';
import '../config/contact_engine_state.dart';
import '../config/contact_engine_view.dart';
import '../config/contact_engine_watch.dart';
import '../config/contact_request_id.dart';
import '../services/api_service.dart';
import 'contact_engine_hooks.dart';
import 'contact_engine_timers.dart';
import 'contact_resend_retry.dart';

export 'contact_engine_hooks.dart';

// ─── Phone code engine: the step's controller ────────────────────────────────
//
// Binds the pure reducer (config/contact_engine_state.dart) to time and the
// network for one contact step: the status poller, the 1 s countdown ticker,
// the resend tap with its request id and its one automatic retry (which
// waits behind a check, contact_resend_retry.dart), and the generation
// stamped on each status request. Created and disposed by the
// screen state; everything the screen must do (set the challenge, write the
// alert, send again) arrives through [ContactEngineHooks.apply]. A
// sessionless code's bearer (4.9.0) is held here in memory only and handed
// to the resend and status hooks (config/contact_engine_bearer.dart).

class ContactEngineController extends ChangeNotifier {
  ContactEngineController(
    this._hooks, {
    int Function()? now,
    PollTimers? timers,
    this.retryDelay = const Duration(seconds: 1),
    this.emailStep = false,
  }) : _now = now ?? _wallClock {
    _poller = ChallengePoller(
      tick: _tick,
      timers: timers,
      // A WhatsApp code Core may still text instead: backoff, a minute in all.
      intervalFor: (polled) => watchesWhatsapp(_state) &&
              polled < kWhatsappWatchDelaysMs.length
          ? kWhatsappWatchDelaysMs[polled]
          : 3000,
      onExhausted: () => _reduce(const PollExhausted(), EngineCall.status),
    );
  }

  static int _wallClock() => DateTime.now().millisecondsSinceEpoch;

  final ContactEngineHooks _hooks;
  final int Function() _now;
  final Duration retryDelay;

  /// The email step: a send limit's words never name "this number".
  final bool emailStep;
  late final ChallengePoller _poller;
  late final ResendRetry _retry = ResendRetry(
      delay: retryDelay, checkInFlight: () => _hooks.requestInFlight());
  EngineState _state = initialEngineState;
  final _bearer = ContactEngineBearer();
  bool _resending = false;
  bool _disposed = false;
  late final _timers = ContactEngineTimers(() {
    if (_disposed) return;
    _syncTimers();
    notifyListeners();
  });

  EngineState get state => _state;

  /// A resend request (or its automatic retry) is in flight.
  bool get resending => _resending || _state.retryPending;

  EngineView get view => engineView(_state, nowMs: _now());

  /// The clock the view reads (a send limit's words count down by it).
  int get nowMs => _now();

  /// Any send answer of the step: first, fresh, fallback or other-channel.
  void sendAnswered(EngineAnswer answer) {
    final before = _state.challengeId;
    _reduce(SendAnswered(answer), EngineCall.send);
    if (_state.challengeId != before) _cancelRetry();
  }

  /// A check made for [checkedEpoch] answered "used up" (engine mode only).
  void codeUsedUp([int? checkedEpoch]) =>
      _reduce(CodeUsedUp(checkedEpoch: checkedEpoch), null);

  /// The resend tap: a new request id, or the one kept after Core did not
  /// answer the last tap. Never beside another request of the step.
  /// [switchTo] `'sms'` is "Text me instead": the same challenge by SMS, a
  /// new request rather than a retry of an earlier same-channel one.
  Future<void> resend({String? switchTo}) async {
    final challengeId = _state.challengeId;
    if (challengeId == null || !_state.isEngine || _resending) return;
    if (_hooks.requestInFlight() || view.resend != ResendState.ready) return;
    final kept = switchTo == null ? keptRequestId(_state, _now()) : null;
    final requestId = kept ?? newClientRequestId();
    _hooks.resendStarting();
    _reduce(ResendStarted(requestId), null);
    await _post(challengeId, requestId, 1, switchTo);
  }

  Future<void> _post(String challengeId, String requestId, int attempt,
      [String? switchTo]) async {
    _resending = true;
    notifyListeners();
    EngineAnswer answer;
    try {
      final token = _bearer.tokenFor(challengeId);
      answer = await _hooks.resend(challengeId, requestId, switchTo,
          token == null ? null : SessionlessResend(token, _state.codeLength));
    } catch (e) {
      answer = EngineAnswer.transport(
          clock: EngineClock(receivedAtMs: _now()), error: e);
    }
    _resending = false;
    if (_disposed) return;
    if (_state.challengeId != challengeId) return notifyListeners();
    final error = answer.error;
    if (!answer.isTransport && error != null && _hooks.endsSession(error)) {
      return notifyListeners();
    }
    final step =
        _reduce(ResendAnswered(answer, attempt: attempt), EngineCall.resend);
    if (step.effect == EngineEffect.retrySameRequest) {
      _retry.schedule(
        send: () => _post(challengeId, requestId, 2, switchTo),
        drop: () => _reduce(RetryDropped(_now()), null),
      );
    }
  }

  Future<PollTick> _tick() async {
    // Skipped while a resend or its retry is under way, or a send or check.
    if (resending || _hooks.requestInFlight()) return PollTick.skip;
    final challengeId = _state.challengeId;
    if (challengeId == null || !_state.isEngine) return PollTick.stop;
    final generation = engineGeneration(_state);
    EngineAnswer answer;
    try {
      answer = await _hooks.status(challengeId, _bearer.tokenFor(challengeId));
    } catch (e) {
      answer = EngineAnswer.transport(
          clock: EngineClock(receivedAtMs: _now()), error: e);
    }
    if (_disposed || _state.challengeId != challengeId) return PollTick.stop;
    final step = _reduce(
        StatusAnswered(answer, generation: generation), EngineCall.status);
    return step.poll == PollCommand.stop ? PollTick.stop : PollTick.keepPolling;
  }

  EngineStep _reduce(EngineEvent event, EngineCall? call) {
    final step = engineStep(_state, event, emailStep: emailStep);
    _state = step.state;
    if (event is SendAnswered) {
      _bearer.sendAnswered(event.answer, _state);
    } else {
      _bearer.follow(_state);
    }
    // A disposed step starts no poll, no ticker and no screen update.
    if (_disposed) return step;
    // One poll budget per code and per 409 `send_in_progress` on it: a
    // replay of the same code keeps the count (pollBudgetKey).
    if (step.poll == PollCommand.start) _poller.start(pollBudgetKey(_state));
    if (step.poll == PollCommand.stop) _poller.stop();
    _syncTimers();
    if (call != null) _hooks.apply(step, view, call);
    notifyListeners();
    return step;
  }

  /// The resend countdown and a send limit's wait tick; the code's expiry
  /// fires once (contact_engine_timers.dart).
  void _syncTimers() {
    final shown = view;
    _timers.sync(
      waiting: !_disposed &&
          (shown.resendWaiting || shown.errorWaitSeconds != null),
      untilExpiryMs: _disposed ? null : msUntilExpiry(_state, _now()),
    );
  }

  void _cancelRetry() => _retry.cancel();

  @override
  void dispose() {
    _disposed = true;
    _poller.stop();
    _timers.cancel();
    _cancelRetry();
    super.dispose();
  }
}
