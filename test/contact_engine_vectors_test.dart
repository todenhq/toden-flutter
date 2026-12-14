import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/contact_engine_copy.dart';
import 'package:toden_flutter/src/config/contact_engine_state.dart';
import 'package:toden_flutter/src/config/contact_engine_view.dart';
import 'package:toden_flutter/src/config/contact_engine_watch.dart';
import 'package:toden_flutter/src/i18n/defaults_contact_delivery.dart';
import 'package:toden_flutter/src/i18n/translate.dart';

import 'contact_engine_fixtures.dart';

// ─── Phone code engine: the shared state table ───────────────────────────────
//
// Every row of test/contact_engine_vectors.json through the reducer and the
// view, asserting every field of its `expect`. The web and React Native SDKs
// read the same file, so a change here changes all three.

String? _enumName(Object? value) =>
    value is Enum ? value.name : value as String?;

Map<String, Object?> _observed(RowRun run) {
  final state = run.step.state;
  final view = engineView(state, nowMs: run.nowMs);
  return {
    'mode': view.mode.name,
    'challengeId': view.challengeId,
    'channel': view.channel,
    'smsFallback': view.smsFallback,
    'textInsteadOpen': view.textInsteadOpen,
    'delivery': _enumName(view.delivery),
    'statusKey': view.statusKey,
    'resend': view.resend.name,
    'resendSeconds': view.resendSeconds,
    'resendNoteKey': view.resendNoteKey,
    'resendTap': view.resendTap.name,
    'errorKey': view.errorKey,
    'errorText': engineErrorText(state.error,
        t: defaultText, language: 'en', nowMs: run.nowMs),
    'errorWaitSeconds': view.errorWaitSeconds,
    'primary': view.primary.name,
    'codeField': view.codeField.name,
    'expiresAt': view.expiresAt,
    'expired': view.expired,
    'codeLength': view.codeLength,
    'clearCode': run.step.clearCode,
    'poll': run.step.poll.name,
    'effect': run.step.effect.name,
    'requestId': run.step.requestId.name,
    'pollBudget': pollBudgetKey(state),
  };
}

void main() {
  test('the fixture file is the version-2 contract', () {
    expect(engineVectors['version'], 2);
    expect(vectorList('rows'), hasLength(161));
    expect(vectorConstants['keptRequestIdMs'], kKeptRequestIdMs);
    expect(vectorConstants['whatsappWatchDelaysMs'], kWhatsappWatchDelaysMs);
    expect(kWhatsappWatchDelaysMs.reduce((a, b) => a + b), 60000);
    expect(vectorConstants['retryBehindCheckMaxMs'], kRetryBehindCheckMaxMs);
    expect(
        vectorConstants['maxSendInProgressBudgets'], kMaxSendInProgressBudgets);
  });

  group('rows', () {
    for (final row in vectorList('rows')) {
      test(row['name'], () {
        final expected = row['expect'] as Map<String, dynamic>;
        final observed = _observed(runRow(row));
        for (final field in expected.keys) {
          expect(observed[field], expected[field],
              reason: '${row['name']}.$field');
        }
      });
    }
  });

  test('the generation drops a status answer from before the last tap', () {
    final after =
        runRow(vectorRow('S3_send_200_pending_local_clock')).step.state;
    final generation = engineGeneration(after);
    final tapped =
        engineStep(after, const ResendStarted('req_m5_00000002')).state;
    expect(engineGeneration(tapped), generation + 1);
  });

  test('a used-up event outside engine mode changes nothing', () {
    final legacy = runRow(vectorRow('S1_send_200_legacy')).step.state;
    final step = engineStep(legacy, const CodeUsedUp());
    expect(step.state.usedUp, isFalse);
    expect(engineView(step.state, nowMs: 0).primary, PrimaryAction.verify);
  });

  test('a check is stale only when a newer code is on screen', () {
    final state =
        runRow(vectorRow('R1_resend_200_pending_server_ahead')).step.state;
    expect(state.codeEpoch, 2);
    expect(isStaleCheck(state, 1), isTrue);
    expect(isStaleCheck(state, 2), isFalse);
  });

  test('the default copy for every engine key is the shared English', () {
    final texts = (engineVectors['texts'] as Map).cast<String, String>();
    expect(texts, hasLength(39));
    texts.forEach(
        (key, english) => expect(defaultText(key), english, reason: key));
  });

  test('the fixed waiting names are gone from the engine catalogue', () {
    // Replaced by `{label}, not available yet` (M5R2-08).
    expect(kContactDeliveryTexts.keys,
        isNot(contains('contact.delivery.resendWaitA11y')));
    expect(kContactDeliveryTexts.keys,
        isNot(contains('contact.code.sendNewWaitA11y')));
  });
}
