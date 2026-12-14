import 'dart:async';

import '../services/api_service.dart' show VerificationApiException;
import 'biometric_consent.dart';

// ─── Silent capture and biometric consent ────────────────────────────────────
//
// A silent front-camera frame (config/silent_capture.dart) is a face capture,
// taken on the document review, which comes before the consent step
// (screens/biometric_consent_gate.dart). So before the frame is taken the SDK
// asks the same question the gate asks, and takes it only when the answer
// allows:
//
// - the server answered and does not ask for consent (the feature is off, no
//   trigger applied, or consent was already given): take it, as before;
// - an older server that has no consent check (404): take it, as before;
// - the server asks for consent that has not been given yet, or gave no
//   answer (offline, a 5xx, a timeout, a declined session): skip the frame.
//   The person is asked at the consent step, before the selfie.
//
// Consent given earlier in this flow allows it without asking. Mirrors the
// React Native SDK's `lib/silentCaptureConsent.ts` and the web SDK's
// `lib/silent-capture-consent.ts`.

/// A refusal that only means the server has no consent check at all.
bool isMissingConsentRoute(Object error) => error is VerificationApiException && error.statusCode == 404;

/// Whether a silent frame may be taken now. Never throws.
Future<bool> consentAllowsSilentCapture({
  required Future<Object?> Function() check,
  required bool agreedInFlow,
  Duration timeout = kBiometricConsentCheckTimeout,
}) async {
  if (agreedInFlow) return true;
  try {
    final answer = BiometricConsentCheck.fromJson(await check().timeout(timeout));
    return answer != null && !answer.show;
  } on TimeoutException {
    return false;
  } catch (e) {
    return isMissingConsentRoute(e);
  }
}
