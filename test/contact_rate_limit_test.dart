import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/contact_engine_copy.dart';
import 'package:toden_flutter/src/config/contact_engine_model.dart';
import 'package:toden_flutter/src/config/contact_rate_limit.dart';
import 'package:toden_flutter/src/config/resend_countdown.dart';
import 'package:toden_flutter/src/i18n/translate.dart';

import 'contact_engine_fixtures.dart';

// Why Core would not send a code, from the table the three SDKs share
// (test/contact_engine_vectors.json `rateLimits`, `waitPhrases`).

void main() {
  test('counts down at most as long as the table says', () {
    expect(
        kMaxRateLimitWaitSeconds, vectorConstants['maxRateLimitWaitSeconds']);
  });

  group('rateLimits', () {
    for (final row in vectorList('rateLimits')) {
      test(row['name'], () {
        expect(isRateLimitCode(row['code'] as String), isTrue);
        final body = <String, dynamic>{
          'error': row['code'],
          if (row['reason'] != null) 'reason': row['reason'],
          if (row['retryAfterSeconds'] != null)
            'retryAfterSeconds': row['retryAfterSeconds'],
        };
        final wait = rateLimitWaitSeconds(body, row['retryAfter'] as String?);
        final copy = rateLimitCopy(row['reason'] as String?, wait,
            phone: row['channel'] == 'phone');
        expect(copy.key, row['key']);
        expect(copy.waitSeconds, row['waitSeconds']);
      });
    }
  });

  group('waitPhrases', () {
    for (final row in vectorList('waitPhrases')) {
      test('${row['seconds']} seconds', () {
        final phrase = waitPhrase(row['seconds'] as int);
        expect(phrase.key, row['key']);
        expect(phrase.count, row['count']);
      });
    }
  });

  test('names the organisation when a verification has had all its codes', () {
    const error = EngineError.engine(kSessionCodeLimitKey);
    expect(engineErrorText(error, t: defaultText, orgName: 'Acme Bank'),
        "You've reached the number of codes for this verification. Please start again or contact Acme Bank.");
    expect(engineErrorText(error, t: defaultText),
        "You've reached the number of codes for this verification. Please start again or contact the organisation that asked you to verify.");
  });

  test('counts a known wait down and is gone when it is over', () {
    const error = EngineError.waiting('contact.error.waitSeconds', 30000);
    expect(errorNow(error, 0).waitSeconds, 30);
    expect(errorNow(error, 29500).count, 1);
    expect(errorNow(error, 29500).error?.key, 'contact.error.waitSecond');
    expect(errorNow(error, 30000).error, isNull);
    expect(engineErrorText(error, t: defaultText, nowMs: 0),
        'A code was just sent to this number. You can ask for a new one in 30 seconds.');
  });

  test('is not a send limit for any other refusal', () {
    expect(isRateLimitCode('send_failed'), isFalse);
    expect(isRateLimitCode(null), isFalse);
  });

  test('an oversized Retry-After never throws (security review L4)', () {
    const huge = '99999999999999999999999';
    expect(retryAfterSeconds(huge), 60);
    expect(rateLimitWaitSeconds(null, huge), isNull);
    expect(rateLimitWaitSeconds({'retryAfterSeconds': huge}, null), isNull);
    expect(
        rateLimitWaitSeconds({'retryAfterSeconds': 1e30}, null), isNull);
  });
}
