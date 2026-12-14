import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart' show PhoneVerificationConfig;
import 'package:toden_flutter/src/config/contact_engine_view.dart';
import 'package:toden_flutter/src/screens/contact_delivery_status.dart';
import 'package:toden_flutter/src/utils/step_log.dart';

import 'contact_engine_controller_harness.dart';
import 'contact_engine_harness.dart';

// ─── A sessionless code's bearer (4.9.0, Core PR #873) ───────────────────────
//
// Core answers the sessionless send that creates a phone code with
// `resendToken` and no `delivery`. The step enters the engine as a session's
// step does, sends the bearer as `resendToken` on a resend (with the length
// its send asked for) and in `X-Toden-Challenge-Token` on a status read,
// keeps it through Core's repeat of the send, drops it on any other send and
// on a fallback to today's send, and never writes it anywhere else.

const _token = 'rt_Q2hhbGxlbmdlQmVhcmVyMDE';
const _other = 'rt_U2Vjb25kQmVhcmVyVG9rZW4';
const _header = 'X-Toden-Challenge-Token';

Map<String, dynamic> _sessionless(
        {String id = 'chal_1', String? token = _token}) =>
    {
      'challengeId': id,
      'expiresAt': '2026-11-17T10:10:00.000Z',
      'deliveryChannel': 'whatsapp',
      'codeLength': 6,
      if (token != null) 'resendToken': token,
    };

/// The status reads' bearer headers, in order.
List<Object?> _statusHeaders(EngineAdapter adapter) => [
      for (final r in adapter.requests)
        if (r.path.startsWith('/api/v1/contact/challenges/')) r.headers[_header]
    ];

void main() {
  group('the controller', () {
    testWidgets('stores the bearer and sends it on status reads and resends',
        (tester) async {
      final h = EngineHarness();
      h.controller.sendAnswered(engineHttp(200, _sessionless()));
      expect(h.controller.state.isEngine, isTrue);
      expect(h.controller.view.delivery?.name, 'pending');
      expect(h.controller.view.resend, ResendState.busy);
      h.statusAnswers
          .add(engineHttp(200, engineBody('accepted', resendAt: null)));
      await tester.pump(const Duration(seconds: 3));
      expect(h.statusTokens, [_token]);
      h.controller.dispose();
    });

    testWidgets('a resend and "Text me instead" carry the bearer and length',
        (tester) async {
      final h = EngineHarness();
      h.controller.sendAnswered(engineHttp(200, _sessionless()));
      h.statusAnswers.add(engineHttp(
          200, engineBody('accepted', resendAt: '2026-11-17T09:59:00.000Z')));
      await tester.pump(const Duration(seconds: 3));
      h.resendAnswers.add(engineHttp(
          200, engineBody('pending', resendAt: '2026-11-17T09:59:00.000Z')));
      await h.controller.resend(switchTo: 'sms');
      expect(h.resendSwitches, ['sms']);
      expect(h.resendExtras.single?.resendToken, _token);
      expect(h.resendExtras.single?.codeLength, 6);
      expect('${h.resendExtras.single}', isNot(contains(_token)));
      h.controller.dispose();
    });

    testWidgets("keeps the bearer through Core's repeat of the send",
        (tester) async {
      final h = EngineHarness();
      h.controller.sendAnswered(engineHttp(200, _sessionless()));
      h.controller.sendAnswered(engineHttp(200, _sessionless(token: null)));
      h.controller.sendAnswered(
          engineHttp(429, const {'error': 'send_rate_limited'}));
      expect(h.controller.state.isEngine, isTrue);
      await tester.pump(const Duration(seconds: 3));
      expect(h.statusTokens, [_token]);
      h.controller.dispose();
    });

    testWidgets('a new bearer replaces it; a send for another code drops it',
        (tester) async {
      final h = EngineHarness();
      h.controller.sendAnswered(engineHttp(200, _sessionless()));
      h.controller.sendAnswered(engineHttp(200, _sessionless(token: _other)));
      h.statusAnswers
          .add(engineHttp(200, engineBody('accepted', resendAt: null)));
      await tester.pump(const Duration(seconds: 3));
      h.controller.sendAnswered(
          engineHttp(200, _sessionless(id: 'chal_2', token: null)));
      expect(h.controller.state.isEngine, isFalse);
      await h.controller.resend();
      await tester.pump(const Duration(seconds: 60));
      expect(h.statusTokens, [_other]);
      expect(h.resendExtras, isEmpty);
      h.controller.dispose();
    });

    testWidgets(
        'a refused bearer (404): the status read stops quietly, the resend falls back and drops it',
        (tester) async {
      final h = EngineHarness();
      h.controller.sendAnswered(engineHttp(200, _sessionless()));
      h.statusAnswers
          .add(engineHttp(404, const {'error': 'feature_unavailable'}));
      await tester.pump(const Duration(seconds: 3));
      expect(h.controller.view.delivery?.name, 'unknown');
      expect(h.controller.view.resend, ResendState.ready);
      expect(h.controller.state.error, isNull);
      h.resendAnswers
          .add(engineHttp(404, const {'error': 'feature_unavailable'}));
      await h.controller.resend();
      expect(h.resendExtras.single?.resendToken, _token);
      expect(h.controller.state.isEngine, isFalse);
      // Core's repeat of today's send keeps today's mode; the bearer is gone.
      h.controller.sendAnswered(engineHttp(200, _sessionless(token: null)));
      expect(h.controller.state.isEngine, isFalse);
      await tester.pump(const Duration(seconds: 60));
      expect(h.statuses, hasLength(1));
      h.controller.dispose();
    });

    testWidgets('a session\'s code never sends a bearer', (tester) async {
      final h = EngineHarness();
      h.controller.sendAnswered(engineHttp(
          200, engineBody('failed', resendAt: '2026-11-17T09:59:00.000Z')));
      h.resendAnswers.add(engineHttp(
          200, engineBody('pending', resendAt: '2026-11-17T10:01:00.000Z')));
      await h.controller.resend();
      await tester.pump(const Duration(seconds: 3));
      expect(h.resendExtras, [null]);
      expect(h.statusTokens, [null]);
      h.controller.dispose();
    });
  });

  group('the phone step on the wire', () {
    setUp(StepLog.reset);

    testWidgets(
        'reads delivery with the bearer header, resends with it, and never logs it',
        (tester) async {
      final logs = <String>[];
      final previous = debugPrint;
      debugPrint = (message, {wrapWidth}) => logs.add('$message');
      final adapter = EngineAdapter()
        ..queue(
            '/contact/challenges',
            EngineReply(200, {
              ...sendBody(delivery: 'accepted', resendAt: inSeconds(-1)),
              'verified': false,
            }))
        ..queue('/contact/resend',
            EngineReply(200, sendBody(delivery: 'pending', resendAt: null)));
      await runZoned(
        () => pumpPhoneStep(tester, adapter, EngineReply(200, _sessionless())),
        zoneSpecification: ZoneSpecification(
            print: (self, parent, zone, line) => logs.add(line)),
      );
      final engaged = find.byType(ContactDeliveryStatus).evaluate().length;
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      await tester.tap(find.text('Resend code'));
      await settle(tester);
      // Restored before any expectation: the binding checks debugPrint is
      // unchanged when the body ends, which would hide a failure here.
      debugPrint = previous;
      expect(engaged, 1);
      expect(_statusHeaders(adapter), [_token]);
      final status = adapter.requests
          .firstWhere((r) => r.path.startsWith('/api/v1/contact/challenges/'));
      expect(status.uri.toString(), isNot(contains(_token)));
      final resend =
          adapter.bodiesOf('/contact/resend').single as Map<String, dynamic>;
      expect(resend['resendToken'], _token);
      expect(resend['codeLength'], 6);
      expect(resend.containsKey('sessionId'), isFalse);
      expect(adapter.bodiesOf('/contact/send'), hasLength(1));
      expect(logs.join('\n'), isNot(contains(_token)));
      expect('${StepLog.snapshot()}', isNot(contains(_token)));
    });

    testWidgets('"Text me instead" on a sessionless WhatsApp code',
        (tester) async {
      final adapter = EngineAdapter()
        ..queue(
            '/contact/challenges',
            EngineReply(200, {
              ...sendBody(delivery: 'accepted', resendAt: inSeconds(-1)),
              'deliveryChannel': 'whatsapp',
            }))
        ..queue(
            '/contact/resend',
            EngineReply(200, {
              ...sendBody(delivery: 'pending', resendAt: null),
              'deliveryChannel': 'sms',
            }));
      await pumpPhoneStep(tester, adapter, EngineReply(200, _sessionless()),
          phone: const PhoneVerificationConfig(
    enabled: true, channels: ['sms', 'whatsapp'], whatsappSender: 'toden'),
          servedName: 'Acme Bank');
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      await tester.tap(find.text('Get it by SMS'));
      await settle(tester);
      final resend =
          adapter.bodiesOf('/contact/resend').single as Map<String, dynamic>;
      expect(resend['switchTo'], 'sms');
      expect(resend['resendToken'], _token);
      expect(adapter.bodiesOf('/contact/send'), hasLength(1));
    });

    testWidgets('a send with no bearer stays 4.7.0: no status read, no header',
        (tester) async {
      final adapter = EngineAdapter();
      await pumpPhoneStep(
          tester, adapter, EngineReply(200, _sessionless(token: null)));
      expect(find.byType(ContactDeliveryStatus), findsNothing);
      await tester.pump(const Duration(seconds: 30));
      expect(adapter.paths, ['/contact/send']);
      expect(adapter.requests.every((r) => r.headers[_header] == null), isTrue);
    });
  });
}
