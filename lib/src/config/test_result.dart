// The tester's "Test result" pick (2026-12-11): at the start of a flow in
// Sandbox or Development, a tester chooses how the verification ends
// (approved, in review or declined) or keeps the real result. Every step still
// runs; Core forces only the final result and fills it with test data.
//
// Shown only when Core serves `testResultPicker: true` (GET /config, the
// workflow resolution or the session's config; Core serves it only while the
// platform switch is on and the environment is Sandbox or Development) AND the
// environment Core reported is Sandbox or Development. Never from the key's
// prefix, never in Production. Mirrors the web and React Native SDKs.
//
// Pure: tested without a provider or a network.

import '../providers/verification_state.dart';

/// The picks Core accepts, as sent in the submission's `testOutcome`.
const List<String> kTestOutcomes = ['approved', 'review', 'declined'];

/// A pick as the SDK keeps it: one of [kTestOutcomes], or null (Real result).
String? testOutcomeOf(Object? raw) =>
    raw is String && kTestOutcomes.contains(raw) ? raw : null;

/// Whether one served `testResultPicker` value offers the picker: only `true`.
bool testResultPickerServed(Object? raw) => raw == true;

/// Whether the picker is offered: Core served it, and the environment Core reported
/// is Sandbox or Development.
bool testResultPickerShown({required String? environment, required bool served}) =>
    served && (environment == 'SANDBOX' || environment == 'DEVELOPMENT');

/// Whether this flow offers the picker: [testResultPickerShown] over what the
/// server config (or, failing that, the session's config) served.
bool testResultPickerOn(VerificationState s) => testResultPickerShown(
      environment: s.serverConfig.environment,
      served: s.serverConfig.testResultPicker || s.testResultPickerFromSession,
    );

/// What the submission carries as `testOutcome`: the pick, only while the
/// picker is offered. Null leaves the key out (the real result).
String? testOutcomeToSend({required String? pick, required bool shown}) =>
    shown ? testOutcomeOf(pick) : null;

/// Whether the chip step mocks its read (2026-12-12, user: "on sandbox, the
/// NFC scan should be mocked"), so a tester needs no real passport. Sandbox:
/// always, it runs on test data. Development: only when the tester picked
/// Approved, In review or Declined, the same pick the submission sends as
/// `testOutcome` ([testOutcomeToSend]); Real result, no pick, or the picker
/// off reads the real chip. Production never. [environment] is the one Core
/// reported, never the key's prefix. Core accepts the mocked read on the same
/// terms and refuses it otherwise.
bool chipReadMocked({required String? environment, required bool pickerShown, required String? pick}) =>
    environment == 'SANDBOX' ||
    (environment == 'DEVELOPMENT' && testOutcomeToSend(pick: pick, shown: pickerShown) != null);

/// [chipReadMocked] for this flow.
bool chipReadMockedFor(VerificationState s) => chipReadMocked(
      environment: s.serverConfig.environment,
      pickerShown: testResultPickerOn(s),
      pick: s.testOutcome,
    );

/// The catalogue key of a pick's label (null is Real result).
String testOutcomeLabelKey(String? outcome) => switch (outcome) {
      'approved' => 'testResult.option.approved',
      'review' => 'testResult.option.review',
      'declined' => 'testResult.option.declined',
      _ => 'testResult.option.real',
    };

/// The Test result sheet's choices for the environment Core reported, the
/// first being the one selected when it opens (user, 2026-12-12). Null is Real
/// result. Sandbox runs on test data whose real result means nothing, so it
/// offers only the three results and opens on Approved; Development keeps Real
/// result, first and selected.
List<String?> testResultChoices(String? environment) =>
    environment == 'SANDBOX' ? List<String?>.of(kTestOutcomes) : <String?>[null, ...kTestOutcomes];

/// Whether the tester has answered the sheet for this environment. Real result
/// is not a choice in Sandbox, so a saved or resumed Real result there counts
/// as no pick and Continue asks again.
bool testResultPickMade({required String? environment, required bool chosen, required String? pick}) =>
    chosen && testResultChoices(environment).contains(testOutcomeOf(pick));

/// Whether Continue on the opening step opens the Test result sheet first: the
/// picker is offered and no pick was made this session.
bool testResultAskDue(VerificationState s) =>
    testResultPickerOn(s) &&
    !testResultPickMade(
      environment: s.serverConfig.environment,
      chosen: s.testOutcomeChosen,
      pick: s.testOutcome,
    );

/// Whether the header's tester control (the flask with a dot) shows, to change
/// the pick: the picker is offered, the tester has picked, and nothing is
/// submitted yet (not on the submitted or result screen).
bool testResultControlShown(VerificationState s, {required bool submitted}) =>
    !submitted &&
    testResultPickerOn(s) &&
    testResultPickMade(
      environment: s.serverConfig.environment,
      chosen: s.testOutcomeChosen,
      pick: s.testOutcome,
    );

/// How a result is tinted: on the sheet's rows and on the header control's dot.
enum TestResultTone { success, warning, error, neutral }

/// A result's tint: green Approved, amber In review, red Declined, neutral
/// Real result.
TestResultTone testResultTone(String? outcome) => switch (outcome) {
      'approved' => TestResultTone.success,
      'review' => TestResultTone.warning,
      'declined' => TestResultTone.error,
      _ => TestResultTone.neutral,
    };
