import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/pinned_workflow.dart';
import 'package:toden_flutter/src/config/workflow_merge.dart';
import 'package:toden_flutter/src/providers/step_order.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/verification_flow_scope.dart';

// ─── A resumed session runs the version it was pinned to ─────────────────────
//
// User report 2026-12-02: a session pinned at v56 had a bank account step, the
// workflow was republished as v61 without one, and the resumed SDK walked v61:
// the bank step never showed and /verify refused with `bank_account_required`,
// because Core judges a session by its pinned config. On resume the flow now
// switches to the pinned config /session/start serves.

const _props = VerificationConfig(
  apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  workflowId: 'wf_1',
  userId: 'user_1',
);

/// v61, as GET /workflows/:id serves it now: no bank account step.
const Map<String, dynamic> _latest = {
  'country': 'NG',
  'idTypes': ['nin'],
};

/// v56, the config the session was pinned to: a bank account step.
const Map<String, dynamic> _pinned = {
  'country': 'NG',
  'idTypes': ['nin'],
  'bankAccount': {
    'enabled': true,
    'countries': ['NG'],
  },
};

VerificationConfig get _fetched => workflowConfigFor(_props, WorkflowFlowConfig.fromJson(_latest), null);

const _mount = WorkflowMount(props: _props, version: 61);

SessionStartResponse _start({
  bool resumed = true,
  int? version = 56,
  Map<String, dynamic>? snapshot = _pinned,
  ApplicantWorkflow? applicant,
  Map<String, dynamic>? progress,
}) =>
    SessionStartResponse(
      sessionId: 'hs_pinned',
      resumed: resumed,
      workflowVersion: version,
      configSnapshot: snapshot,
      applicantWorkflow: applicant,
      progress: progress,
    );

class _Api extends VerificationApiService {
  _Api(this.answer) : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

  final SessionStartResponse answer;

  @override
  Future<SessionStartResponse> startSession({
    String? externalUserId,
    String? workflowId,
    String? deviceRef,
    Map<String, dynamic>? device,
  }) async =>
      answer;

  @override
  Future<void> saveProgress(String sessionId, Map<String, dynamic> progress) async {}
}

/// A workflow mount, as Verification.show mounts one, whose session start
/// answers [answer]. Waits for the session, as journey_progress_save_test does.
Future<ProviderContainer> _mountFlow(SessionStartResponse answer) async {
  final c = ProviderContainer(overrides: [
    ...verificationFlowOverrides(
      _fetched,
      const ServerSdkConfig(status: ServerConfigStatus.ready),
      workflow: _mount,
    ),
    verificationApiServiceProvider.overrideWithValue(_Api(answer)),
  ]);
  c.read(kYCNotifierProvider);
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (c.read(kYCNotifierProvider).sessionId == null && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('pinnedWorkflowConfig', () {
    test('a resumed session at another version runs its snapshot, merged over the props', () {
      expect(buildStepOrder(_fetched, const VerificationState()), isNot(contains(VerificationStep.bankAccount)));

      final pinned = pinnedWorkflowConfig(_mount, _start())!;
      expect(pinned.bankAccount?.enabled, isTrue);
      expect(buildStepOrder(pinned, const VerificationState()), contains(VerificationStep.bankAccount));
      // Runtime props survive the re-merge, as they survive the first one.
      expect(pinned.userId, 'user_1');
      expect(pinned.workflowId, 'wf_1');
      expect(pinned.apiKey, _props.apiKey);
      expect(pinned.country, 'NG');
    });

    test('takes the applicant workflow Core resolved from the pinned config', () {
      const applicant = ApplicantWorkflow(id: 'aw_old', name: 'Applicant', version: 3, config: {'country': 'KE'});
      final pinned = pinnedWorkflowConfig(_mount, _start(applicant: applicant))!;
      expect(pinned.applicantWorkflowId, 'aw_old');
      expect(pinned.country, 'KE');
      expect(pinnedWorkflowConfig(_mount, _start())!.applicantWorkflowId, isNull);
    });

    test('changes nothing for a fresh session, the same version, a null version or no snapshot', () {
      expect(pinnedWorkflowConfig(_mount, _start(resumed: false)), isNull);
      expect(pinnedWorkflowConfig(_mount, _start(version: 61)), isNull);
      expect(pinnedWorkflowConfig(_mount, _start(version: null)), isNull);
      expect(pinnedWorkflowConfig(_mount, _start(snapshot: null)), isNull);
      // A prop-configured mount has no other version to switch to.
      expect(pinnedWorkflowConfig(null, _start()), isNull);
    });
  });

  group('a workflow mount resuming its session', () {
    test('switches the flow to the pinned config, keeps the session, and restores against it', () async {
      final c = await _mountFlow(_start(progress: {'step': 'bank-account', 'data': <String, dynamic>{}}));
      addTearDown(c.dispose);

      final config = c.read(verificationConfigProvider);
      expect(config.bankAccount?.enabled, isTrue);
      final state = c.read(kYCNotifierProvider);
      expect(state.sessionId, 'hs_pinned');
      expect(buildStepOrder(config, state), contains(VerificationStep.bankAccount));
      // The saved step exists only in the pinned flow, so it was restored
      // against that flow.
      expect(state.currentStep, VerificationStep.bankAccount);
    });

    for (final (name, answer) in [
      ('a fresh session', _start(resumed: false)),
      ('the same version', _start(version: 61)),
      ('a null version', _start(version: null)),
      ('no snapshot', _start(snapshot: null)),
    ]) {
      test('leaves the fetched config alone for $name', () async {
        final c = await _mountFlow(answer);
        addTearDown(c.dispose);
        expect(c.read(kYCNotifierProvider).sessionId, 'hs_pinned');
        final config = c.read(verificationConfigProvider);
        expect(config.bankAccount, isNull);
        expect(buildStepOrder(config, c.read(kYCNotifierProvider)), isNot(contains(VerificationStep.bankAccount)));
      });
    }
  });

  group('wire parsing', () {
    test('WorkflowResolution reads the version from `workflow`, falling back to `flow`', () {
      final res = WorkflowResolution.fromJson({
        'workflow': {'id': 'wf_1', 'name': 'Onboarding', 'version': 61},
        'config': _latest,
      });
      expect(res.flowId, 'wf_1');
      expect(res.flowName, 'Onboarding');
      expect(res.flowVersion, 61);

      final legacy = WorkflowResolution.fromJson({
        'flow': {'id': 'wf_1', 'name': 'Onboarding', 'version': 7},
        'config': _latest,
      });
      expect(legacy.flowVersion, 7);
    });

    test('SessionStartResponse carries the pinned config, its version and applicant workflow', () {
      final res = SessionStartResponse.fromJson({
        'sessionId': 'hs_1',
        'resumed': true,
        'configSnapshot': _pinned,
        'workflowVersion': 56,
        'applicantWorkflow': {'id': 'aw_1', 'name': 'Applicant', 'version': 2, 'config': <String, dynamic>{}},
      });
      expect(res.configSnapshot?['bankAccount'], isA<Map>());
      expect(res.workflowVersion, 56);
      expect(res.applicantWorkflow?.id, 'aw_1');

      final bare = SessionStartResponse.fromJson({'sessionId': 'hs_2', 'resumed': false, 'workflowVersion': null});
      expect(bare.configSnapshot, isNull);
      expect(bare.workflowVersion, isNull);
      expect(bare.applicantWorkflow, isNull);
    });
  });
}
