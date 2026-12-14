// Fixed texts of the tester's "Test result" sheet (widgets/test_result_sheet.dart)
// and its indicator in the environment banner. Not customisable: a tester
// tool, never applicant copy. The same keys and English as the web and React
// Native SDKs, so each language translates them once.

const Map<String, String> kTestResultTexts = {
  'testResult.tag': 'For testers',
  'testResult.title': 'Test result',
  'testResult.body':
      'Choose how this test verification ends. Every step still runs, and the result is filled with test data.',
  'testResult.option.real': 'Real result',
  'testResult.option.approved': 'Approved',
  'testResult.option.review': 'In review',
  'testResult.option.declined': 'Declined',
  'testResult.indicator': 'Test result: {result}',
  'testResult.change': 'Change test result, now {result}',
};
