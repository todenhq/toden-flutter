import 'dart:async';

import 'biometric_consent.dart';

// ─── Biometric consent: the two calls and what each outcome means ────────────
//
// Kept out of the gate (screens/biometric_consent_gate.dart) so every outcome
// is tested without widgets:
//
// - the check: show the screen ONLY on `show: true`. Anything else (an answer
//   that is not one, offline, a 5xx, a timeout, a 404 from an older server)
//   asks nothing and the flow carries on, as the selfie check does. A
//   declined session ends the flow on its own screen.
// - the agreement: only a success lets the flow continue to the camera. A
//   failure keeps the screen with a retryable error; a declined session ends
//   the flow.
//
// Agreement is remembered in memory for the flow (per flow object, per
// session), so the screen never comes back in that flow even if the server
// were not asked again. Mirrors the web SDK's `lib/biometric-consent-flow.ts`
// and the React Native SDK's `lib/biometricConsentFlow.ts`.

/// What the check means for the flow.
sealed class ConsentCheckOutcome {
  const ConsentCheckOutcome();
}

/// Show the consent screen.
class ConsentAsk extends ConsentCheckOutcome {
  final BiometricConsentCheck check;
  const ConsentAsk(this.check);
}

/// Go straight on to the face capture.
class ConsentSkip extends ConsentCheckOutcome {
  const ConsentSkip();
}

/// The session was declined; the flow is on its declined screen.
class ConsentDeclined extends ConsentCheckOutcome {
  const ConsentDeclined();
}

enum ConsentAgreeOutcome { given, failed, declined }

/// Ask the server whether this session must show the consent screen. Never
/// throws. [onRefusal] is handed every error and answers whether it ended the
/// flow (a declined session).
Future<ConsentCheckOutcome> checkBiometricConsent({
  required Future<Object?> Function() check,
  required bool Function(Object error) onRefusal,
  Duration timeout = kBiometricConsentCheckTimeout,
}) async {
  try {
    final raw = await check().timeout(timeout);
    final answer = BiometricConsentCheck.fromJson(raw);
    return answer != null && answer.show ? ConsentAsk(answer) : const ConsentSkip();
  } on TimeoutException {
    return const ConsentSkip();
  } catch (e) {
    return onRefusal(e) ? const ConsentDeclined() : const ConsentSkip();
  }
}

/// Record the person's agreement. Only [ConsentAgreeOutcome.given] lets the
/// flow go on to the camera.
Future<ConsentAgreeOutcome> agreeToBiometricConsent({
  required Future<Object?> Function() agree,
  required bool Function(Object error) onRefusal,
}) async {
  try {
    await agree();
    return ConsentAgreeOutcome.given;
  } catch (e) {
    return onRefusal(e) ? ConsentAgreeOutcome.declined : ConsentAgreeOutcome.failed;
  }
}

// ── Agreement, remembered for the flow ───────────────────────────────────────

final Expando<Set<String>> _agreed = Expando<Set<String>>('biometricConsentAgreed');

/// Whether the person already agreed in this flow (for this session).
bool hasAgreedInFlow(Object flow, String? sessionId) => _agreed[flow]?.contains(sessionId ?? '') ?? false;

/// Remember the agreement for the rest of the flow.
void rememberAgreedInFlow(Object flow, String? sessionId) {
  (_agreed[flow] ??= <String>{}).add(sessionId ?? '');
}
