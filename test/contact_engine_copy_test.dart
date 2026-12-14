import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/contact_engine_copy.dart';
import 'package:toden_flutter/src/config/contact_engine_model.dart';
import 'package:toden_flutter/src/i18n/translate.dart';

import 'contact_engine_fixtures.dart';

// ─── Whose words: override, server message, default ─────────────────────────
//
// The `messages` vectors: for the three engine refusals a customer override
// wins, then Core's message, then the SDK's default. Every other refusal keeps
// the SDK's copy and never shows `message`.

void main() {
  group('messages', () {
    for (final row in vectorList('messages')) {
      test(row['name'], () {
        final raw = row['texts'] as Map<String, dynamic>?;
        final texts = raw == null ? null : parseWorkflowTexts(raw);
        expect(
          refusalText(
            key: row['key'] as String,
            serverMessage: row['serverMessage'] as String?,
            texts: texts,
            language: row['language'] as String,
            t: defaultText,
          ),
          row['text'],
        );
      });
    }
  });

  test('only the three engine keys take a server message', () {
    expect(kServerMessageKeys, {
      'contact.error.countryNotSupported',
      'contact.error.numberTypeNotSupported',
      'contact.error.engineUnavailable',
    });
    expect(
      engineErrorText(
          const EngineError.engine('contact.error.generic', 'Server words.'),
          t: defaultText),
      'Something went wrong. Please try again.',
    );
  });

  test('the S19 row ignores an email refusal message', () {
    final row = vectorRow('S19_email_undeliverable_flag_off_keeps_4_2_0_copy');
    final state = runRow(row).step.state;
    expect(state.error?.source, EngineErrorSource.legacy);
    expect(
        engineErrorText(state.error, t: defaultText), isNot(contains('mail')));
  });

  test('an override passed through texts beats the server on the engine alert',
      () {
    final state =
        runRow(vectorRow('R16_resend_503_engine_unavailable_keeps_challenge'))
            .step
            .state;
    final texts = {
      'en': {
        'contact.error.engineUnavailable': 'Our codes are taking a short break.'
      },
    };
    expect(
        engineErrorText(state.error,
            t: defaultText, texts: texts, language: 'en'),
        'Our codes are taking a short break.');
    expect(engineErrorText(state.error, t: defaultText),
        'Phone codes are briefly unavailable. Try again in a moment.');
  });
}
