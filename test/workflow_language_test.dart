import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/workflow_merge.dart';
import 'package:toden_flutter/src/services/api_service.dart';

// A workflow's language is a default: the host's own `language` wins.
void main() {
  const base = VerificationConfig(apiKey: 'pk_test_x');

  test('the workflow language applies when the host set none', () {
    final merged = mergeWorkflowIntoConfig(base, WorkflowFlowConfig.fromJson(const {'language': 'fr'}));
    expect(merged.language, 'fr');
  });

  test('the host language wins over the workflow', () {
    final merged = mergeWorkflowIntoConfig(
      base.copyWith(language: 'ar'),
      WorkflowFlowConfig.fromJson(const {'language': 'fr'}),
    );
    expect(merged.language, 'ar');
  });
}
