import 'dart:convert';
import 'dart:io';

import 'package:toden_flutter/src/config/contact_engine_state.dart';
import 'package:toden_flutter/src/services/api_service.dart';

// Reads test/contact_engine_vectors.json (the phone code engine's shared
// contract, read by all three SDKs) and drives its rows through the reducer
// with injected clocks, exactly as section 1.4 of the M5 design reads them.

final Map<String, dynamic> engineVectors =
    jsonDecode(File('test/contact_engine_vectors.json').readAsStringSync())
        as Map<String, dynamic>;

Map<String, dynamic> get vectorDefaults =>
    engineVectors['defaults'] as Map<String, dynamic>;
Map<String, dynamic> get vectorConstants =>
    engineVectors['constants'] as Map<String, dynamic>;
List<Map<String, dynamic>> vectorList(String name) =>
    (engineVectors[name] as List).cast<Map<String, dynamic>>();

int ms(String iso) => DateTime.parse(iso).millisecondsSinceEpoch;

/// The answer a row's `response` describes, received at [receivedAt].
EngineAnswer answerOf(Map<String, dynamic>? response, int receivedAt) {
  if (response == null) {
    return EngineAnswer.transport(
      clock: EngineClock(receivedAtMs: receivedAt),
      error:
          const VerificationApiException(statusCode: 0, error: 'network_error'),
    );
  }
  final status = response['status'] as int;
  final body = response['body'] == null
      ? null
      : Map<String, dynamic>.from(response['body'] as Map);
  final headers = (response['headers'] as Map? ?? const {})
      .map((k, v) => MapEntry('$k'.toLowerCase(), v as String?));
  return EngineAnswer.http(
    status: status,
    body: body,
    clock: EngineClock(
      date: headers['date'],
      retryAfter: headers['retry-after'],
      receivedAtMs: receivedAt,
    ),
    error: VerificationApiException(
      statusCode: status,
      error: body?['error'] as String? ?? 'network_error',
      message: body?['message'] as String?,
      details: body == null ? null : errorDetailsFrom(status, body),
    ),
  );
}

class RowRun {
  final EngineStep step;
  final int nowMs;
  const RowRun(this.step, this.nowMs);
}

final Map<String, Map<String, dynamic>> _rowsByName = {
  for (final row in vectorList('rows')) row['name'] as String: row,
};

Map<String, dynamic> vectorRow(String name) => _rowsByName[name]!;

/// Runs [row] (its `after` chain first) and answers its final step and `now`.
RowRun runRow(Map<String, dynamic> row) {
  final after = row['after'] as String?;
  final before =
      after == null ? initialEngineState : runRow(vectorRow(after)).step.state;
  final receivedAt =
      ms((row['receivedAt'] ?? vectorDefaults['receivedAt']) as String);
  final now = ms((row['now'] ?? vectorDefaults['now']) as String);
  final context =
      (row['context'] ?? vectorDefaults['context']) as Map<String, dynamic>;
  final preview = context['previewMode'] == true;
  final email = context['contactChannel'] == 'email';
  final attempt = (row['attempt'] ?? vectorDefaults['attempt']) as int;
  final response = row['response'] as Map<String, dynamic>?;
  EngineStep reduce(EngineState s, EngineEvent e) =>
      engineStep(s, e, previewMode: preview, emailStep: email);

  final EngineStep step;
  switch (row['call'] as String) {
    case 'send':
      step = reduce(before, SendAnswered(answerOf(response, receivedAt)));
    case 'resend':
      var state = before;
      if (attempt == 1) {
        state = reduce(state,
                ResendStarted(vectorConstants['resendRequestId'] as String))
            .state;
      }
      step = reduce(state,
          ResendAnswered(answerOf(response, receivedAt), attempt: attempt));
    case 'status':
      final generation = engineGeneration(before) -
          (row['statusGeneration'] == 'stale' ? 1 : 0);
      step = reduce(
          before,
          StatusAnswered(answerOf(response, receivedAt),
              generation: generation));
    case 'pollExhausted':
      step = reduce(before, const PollExhausted());
    case 'usedUp':
      // No `checkedEpoch`: the check was for the current code.
      step = reduce(
          before, CodeUsedUp(checkedEpoch: row['checkedEpoch'] as int?));
    case 'retryDropped':
      step = reduce(before, RetryDropped(receivedAt));
    default:
      throw StateError('unknown call ${row['call']}');
  }
  return RowRun(step, now);
}
