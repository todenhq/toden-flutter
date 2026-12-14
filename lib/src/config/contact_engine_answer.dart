import '../services/api_service.dart';

// ─── Phone code engine: reading the answers ──────────────────────────────────
//
// The edge schema of Core's phone code engine (4.9.0): what makes a send
// answer an engine answer, the delivery block, the channel label and the
// refusal reasons whose server message is shown. Type checks happen here and
// nowhere else, so the reducer works on typed values. Mirrored by the web
// and React Native SDKs (lib/contact-engine-answer.ts).

/// Where a code's delivery stands. A status Core does not send today reads
/// as [unknown]: we cannot tell the person it arrived.
enum DeliveryStatus { pending, accepted, unknown, failed }

/// The `delivery` block. Absent is not null: [hasResendAt] false means the
/// answer named no time (ready; Core's 429 is the authority), while
/// [hasResendAt] true with a null [resendAt] means no further code can be
/// sent (no resend control, no countdown).
class EngineDelivery {
  final DeliveryStatus status;
  final int? sendCount;
  final bool hasResendAt;
  final String? resendAt;

  /// Why Core says the delivery failed for good (`delivery.reason`): today
  /// only `sms_fallback_refused`, a WhatsApp code whose SMS fallback was
  /// refused. Null when absent.
  final String? reason;

  const EngineDelivery({
    required this.status,
    this.sendCount,
    this.hasResendAt = false,
    this.resendAt,
    this.reason,
  });

  bool get noMoreCodes => hasResendAt && resendAt == null;

  EngineDelivery withStatus(DeliveryStatus next) => EngineDelivery(
      status: next,
      sendCount: sendCount,
      hasResendAt: hasResendAt,
      resendAt: resendAt,
      reason: reason);

  EngineDelivery withResendAt(String at) => EngineDelivery(
      status: status,
      sendCount: sendCount,
      hasResendAt: true,
      resendAt: at,
      reason: reason);
}

/// Reasons on a phone `invalid_destination` whose server message is shown
/// (with the copy key the SDK falls back to). Any other reason keeps the
/// SDK's own copy.
const Map<String, String> kEngineDestinationReasons = {
  'country_not_supported': 'contact.error.countryNotSupported',
  'number_type_not_supported': 'contact.error.numberTypeNotSupported',
};

/// The `error` code of a refusal body, when it is a string.
String? errorCodeOf(Map<String, dynamic>? body) =>
    body?['error'] is String ? body!['error'] as String : null;

String? stringOf(Map<String, dynamic>? body, String key) =>
    body?[key] is String ? body![key] as String : null;

/// The body carries an object `delivery` (not null, not a list).
bool hasDeliveryObject(Map<String, dynamic>? body) => body?['delivery'] is Map;

/// A send answer that puts the step in engine mode: a 2xx with a delivery
/// object, or a 502 `send_failed` that also names the challenge.
bool isEngineSendAnswer(EngineAnswer answer) {
  final status = answer.status;
  final body = answer.body;
  if (status == null || !hasDeliveryObject(body)) return false;
  if (stringOf(body, 'challengeId') == null) return false;
  if (status >= 200 && status < 300) return true;
  return status == 502 && errorCodeOf(body) == 'send_failed';
}

DeliveryStatus _statusOf(Object? raw) => switch (raw) {
      'pending' => DeliveryStatus.pending,
      'accepted' => DeliveryStatus.accepted,
      'failed' => DeliveryStatus.failed,
      _ => DeliveryStatus.unknown,
    };

/// The delivery block of [body], or null without one. The time is read from
/// `delivery.resendAvailableAt`; the top-level copy is used only when the
/// delivery has no such key (absent, not null).
EngineDelivery? deliveryFrom(Map<String, dynamic>? body) {
  final raw = body?['delivery'];
  if (raw is! Map) return null;
  final count = raw['sendCount'];
  final source = raw.containsKey('resendAvailableAt')
      ? raw
      : (body!.containsKey('resendAvailableAt') ? body : null);
  final value = source?['resendAvailableAt'];
  final known = source != null && (value == null || value is String);
  return EngineDelivery(
    status: _statusOf(raw['status']),
    sendCount: count is num && count.isFinite ? count.toInt() : null,
    hasResendAt: known,
    resendAt: known ? value as String? : null,
    reason: raw['reason'] is String && (raw['reason'] as String).isNotEmpty
        ? raw['reason'] as String
        : null,
  );
}

/// The server's channel label as the screen names it: `sms` (sandbox `test`
/// reads as SMS) or `whatsapp`; null for anything else, and the screen then
/// keeps the channel the person picked.
String? channelFromServer(Object? raw) => switch (raw) {
      'sms' || 'test' => 'sms',
      'whatsapp' => 'whatsapp',
      _ => null,
    };

/// Core did not answer: no HTTP answer at all, or a 5xx whose body has no
/// string `error` (a gateway's or proxy's page; Core's own 5xx always names
/// one). Only then may a resend reuse its request id.
bool isNoCoreAnswer(EngineAnswer answer) {
  final status = answer.status;
  if (status == null) return true;
  return status >= 500 && errorCodeOf(answer.body) == null;
}

/// The session was ended by the server (the step's session-end helper runs
/// on the error first; the reducer still answers `endSession`).
bool endsSession(Map<String, dynamic>? body) =>
    const {'session_declined', 'session_cancelled'}.contains(errorCodeOf(body));
