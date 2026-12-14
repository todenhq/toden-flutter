import '../services/api_service.dart' show EngineAnswer;
import 'contact_engine_answer.dart';
import 'contact_engine_model.dart';

// ─── Phone code engine: a sessionless code's bearer ──────────────────────────
//
// Core answers the sessionless send that creates a phone code with
// `resendToken` and no `delivery` (4.9.0, Core PR #873); resend, "Text me
// instead" and the delivery reads of that code need it. The reducer only
// learns that the code is sessionless; the bearer itself is held here, in
// memory, by the controller, beside the challenge it came with, and nowhere
// else: never in the engine state, in storage, in a log or in a journey
// event. Core's repeat of the send answers the same code with no bearer, so
// the one held stays; any other send answer, and any state that leaves that
// sessionless code (a fallback to today's send, a new code), drops it.
// Mirrors web and React Native lib/contact-engine-bearer.ts.

final RegExp _resendToken = RegExp(r'^[A-Za-z0-9_-]{16,64}$');

/// The bearer a sessionless send handed out, when the body carries a
/// well-formed one. Only the send that created the code carries it.
String? resendTokenOf(Map<String, dynamic>? body) {
  final token = body?['resendToken'];
  return token is String && _resendToken.hasMatch(token) ? token : null;
}

bool _ok(EngineAnswer answer) {
  final status = answer.status;
  return status != null && status >= 200 && status < 300;
}

/// A sessionless send's answer that opens the engine: a 2xx with no
/// `delivery`, but a challenge and its bearer.
bool isSessionlessSendAnswer(EngineAnswer answer) =>
    _ok(answer) &&
    !hasDeliveryObject(answer.body) &&
    stringOf(answer.body, 'challengeId') != null &&
    resendTokenOf(answer.body) != null;

/// Core's repeat of the sessionless send on screen: the same code, no bearer
/// and no delivery. The bearer held stays, and the step reads it as a replay.
bool isSessionlessRepeat(EngineState state, EngineAnswer answer) =>
    _ok(answer) &&
    state.isEngine &&
    state.sessionless &&
    stringOf(answer.body, 'challengeId') == state.challengeId &&
    !hasDeliveryObject(answer.body) &&
    resendTokenOf(answer.body) == null;

/// A sessionless code reads as pending, and the resend control waits (busy)
/// for the first status read, which carries the bearer and names the real
/// resend time.
EngineState awaitingFirstRead(EngineState state) => state.copyWith(
      sessionless: true,
      delivery: const EngineDelivery(status: DeliveryStatus.pending),
      inProgress: true,
    );

/// The bearer of the sessionless code on screen, held in memory only.
class ContactEngineBearer {
  String? _challengeId;
  String? _token;

  static bool _opens(EngineState state) =>
      state.isEngine && state.sessionless && state.challengeId != null;

  void _drop() => _challengeId = _token = null;

  /// A send answer was reduced to [state]: hold the bearer it handed out, or
  /// keep the one for the same code.
  void sendAnswered(EngineAnswer answer, EngineState state) {
    final token = _ok(answer) ? resendTokenOf(answer.body) : null;
    final kept = _challengeId == state.challengeId ? _token : null;
    _drop();
    if (!_opens(state)) return;
    _token = token ?? kept;
    if (_token != null) _challengeId = state.challengeId;
  }

  /// Any reduction: a state that no longer holds the bearer's sessionless
  /// code drops it.
  void follow(EngineState state) {
    if (!_opens(state) || _challengeId != state.challengeId) _drop();
  }

  /// The bearer for [challengeId], when one is held for it.
  String? tokenFor(String challengeId) =>
      _challengeId == challengeId ? _token : null;

  @override
  String toString() => 'ContactEngineBearer(${_token == null ? 'none' : 'held'})';
}
