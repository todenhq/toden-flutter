// KYB without a workflow (Core a10ee0c57): a mount configured as a business
// with no workflow starts its session as a business one. Without it the server
// files the session as a person's and refuses the business submission (422
// `workflow_subject_mismatch`).

import 'scope.dart';
import 'verification_config.dart';

/// What a session started with no workflow tells the server it verifies: the
/// business subject and its registry config. Null for a workflow mount (the
/// server takes the published workflow), for a scoped flow, and for every
/// individual mount, whose `/session/start` body is then unchanged.
Map<String, dynamic>? businessSessionConfig(VerificationConfig config) {
  final business = config.business;
  if (config.workflowId != null || business == null) return null;
  if (!isBusinessApplication(config.subjectType, config.scope)) return null;
  return {'subjectType': 'business', 'business': business.toJson()};
}
