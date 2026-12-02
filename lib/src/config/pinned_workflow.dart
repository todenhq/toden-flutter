import '../services/api_service.dart' show SessionStartResponse, WorkflowFlowConfig;
import 'verification_config.dart';
import 'workflow_merge.dart' show workflowConfigFor;

// ─── A resumed session runs the version it was pinned to ─────────────────────
//
// Core pins every session to the workflow version it started under, and /verify
// judges the submission by that pinned config. A workflow mount fetches the
// LATEST published version before the flow mounts, so a session resumed after
// the organisation republished walked the new version while Core judged it by
// the old one: a session pinned at v56 with a bank account step, resumed on
// v61 without one, never showed the step and /verify refused it with
// `bank_account_required` (user report 2026-12-02). On resume the flow now
// switches to the pinned config /session/start serves (user decision
// 2026-12-02). Mirrors the web and React Native SDKs.

/// What a workflow mount needs to re-merge a different version of its flow:
/// the consumer's own props, before any workflow was merged over them, and the
/// published version the mount fetched.
class WorkflowMount {
  final VerificationConfig props;
  final int version;

  const WorkflowMount({required this.props, required this.version});
}

/// The config a resumed session must run instead of the fetched one, or null
/// when the fetched one is already right.
///
/// Null for a fresh session (it was pinned to what was just fetched), for a
/// prop-configured mount or a legacy session (no version to compare), for the
/// same version, and when the server sent no snapshot to run. Otherwise the
/// snapshot is merged over the props exactly as the fetched flow was
/// ([workflowConfigFor]), with the applicant workflow Core resolved from the
/// pinned config: that one, not the latest mapping, is what Core stamps and
/// judges the applicant's leg by.
VerificationConfig? pinnedWorkflowConfig(WorkflowMount? mount, SessionStartResponse res) {
  if (mount == null || !res.resumed) return null;
  final version = res.workflowVersion;
  final snapshot = res.configSnapshot;
  if (version == null || snapshot == null || version == mount.version) return null;
  return workflowConfigFor(mount.props, WorkflowFlowConfig.fromJson(snapshot), res.applicantWorkflow);
}
