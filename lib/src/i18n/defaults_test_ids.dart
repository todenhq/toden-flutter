// Fixed texts of the tester's "Test data" control beside a number-only ID
// field and its "Test IDs" sheet (widgets/test_ids_picker.dart). Not
// customisable: a tester tool, never applicant copy. One label per outcome a
// number-only ID is published with; any other outcome shows the server's.
// The same keys and English as the web and React Native SDKs, so each
// language translates them once.

const Map<String, String> kTestIdsTexts = {
  'testIds.control': 'Test data',
  'testIds.title': 'Test IDs',
  'testIds.body': 'Pick the outcome to simulate',
  'testIds.outcome.verified': 'Verified',
  'testIds.outcome.notFound': 'Not found',
  'testIds.outcome.govValidationFailed': 'Government check failed',
  'testIds.outcome.selfieMismatch': 'Selfie mismatch',
  'testIds.outcome.govDataMismatch': 'Government data mismatch',
  'testIds.outcome.providerError': 'Provider error',
  'testIds.outcome.unsupportedIdType': 'Unsupported ID type',
  'testIds.outcome.mediaNotFound': 'Media not found',
  'testIds.outcome.insufficientCredits': 'Insufficient credits',
  'testIds.outcome.systemError': 'System error',
  'testIds.outcome.idTypeNotEnabled': 'ID type not enabled',
  'testIds.outcome.govDbCheckDisabled': 'Government check turned off',
  'testIds.outcome.sandboxNotFound': 'Not found (legacy)',
  'testIds.outcome.sandboxFailed': 'Failed (legacy)',
  'testIds.outcome.ageRestricted': 'Outside the age limits',
  'testIds.outcome.ageUnverified': 'Age not verified',
  'testIds.outcome.identitySuspended': 'Identity suspended',
};
