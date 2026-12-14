import '../services/api_service.dart';
import 'contact_engine_model.dart';

// ─── Phone code engine: events and step outputs ──────────────────────────────
//
// What happens to the step (the reducer's events) and what the reducer tells
// the screen to do (EngineStep). Split out of contact_engine_model.dart for
// the 200-line rule; the semantics are the shared contract in
// test/contact_engine_vectors.json, mirrored by the web and React Native SDKs.

sealed class EngineEvent {
  const EngineEvent();
}

/// First send, fresh send, fallback send or other-channel send answered.
class SendAnswered extends EngineEvent {
  final EngineAnswer answer;
  const SendAnswered(this.answer);
}

class ResendStarted extends EngineEvent {
  final String requestId;
  const ResendStarted(this.requestId);
}

class ResendAnswered extends EngineEvent {
  final EngineAnswer answer;

  /// 1 for the tap, 2 for the one automatic retry.
  final int attempt;
  const ResendAnswered(this.answer, {this.attempt = 1});
}

class StatusAnswered extends EngineEvent {
  final EngineAnswer answer;

  /// The generation the request was made in (engineGeneration at the time).
  final int generation;
  const StatusAnswered(this.answer, {required this.generation});
}

class PollExhausted extends EngineEvent {
  const PollExhausted();
}

/// A check answered "used up". [checkedEpoch] is the code epoch the check
/// was made for (null: the current code). An answer about an older code is
/// ignored: a resend landed while the check was out, and Core resets the
/// attempts when it promotes the newer code (isStaleCheck).
class CodeUsedUp extends EngineEvent {
  final int? checkedEpoch;
  const CodeUsedUp({this.checkedEpoch});
}

/// The resend's automatic retry waited behind a check for
/// kRetryBehindCheckMaxMs and gave up at [atMs] (local ms): its id is kept
/// for the next tap, for 60 s from now.
class RetryDropped extends EngineEvent {
  final int atMs;
  const RetryDropped(this.atMs);
}

enum EngineEffect {
  none,
  fallbackSend,
  freshSend,
  retrySameRequest,
  endSession,
  focusCode,
}

enum PollCommand { start, keep, stop }

enum RequestIdCommand { clear, keep, none }

class EngineStep {
  final EngineState state;
  final EngineEffect effect;
  final PollCommand poll;

  /// Empty the code field and remount it.
  final bool clearCode;
  final RequestIdCommand requestId;

  const EngineStep(
    this.state, {
    this.effect = EngineEffect.none,
    this.poll = PollCommand.keep,
    this.clearCode = false,
    this.requestId = RequestIdCommand.none,
  });
}
