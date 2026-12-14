// The biometric consent screen (screens/biometric_consent_screen.dart), shown
// before the first face capture when the server says the session must ask.
//
// Not customisable: the person agrees to exactly these words, versioned by
// kBiometricConsentTextVersion (config/biometric_consent.dart), so any change
// to the English needs a new version. Mirrors the web SDK's
// i18n/groups/biometricConsent.ts and the React Native SDK's
// src/i18n/fixed/biometricConsent.ts: the same keys, the same wording.

const Map<String, String> kBiometricConsentTexts = {
  'biometricConsent.title': 'Consent to use your face data',
  'biometricConsent.body.collect':
      'To verify your identity, we collect face geometry from your selfie and from the photo on your ID. This is biometric data.',
  'biometricConsent.body.purpose': 'It is used only to confirm that you are the person on the ID and to detect fraud.',
  'biometricConsent.body.sharing':
      'It is shared with the organisation that asked you to verify, and processed by Toden on its behalf.',
  'biometricConsent.body.retention':
      'It is kept for no longer than {months} months, and deleted sooner once it is no longer needed.',
  'biometricConsent.policyLink': 'Read the biometric data policy',
  'biometricConsent.agreeButton': 'Agree and continue',
};
