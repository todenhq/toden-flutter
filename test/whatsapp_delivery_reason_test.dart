import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/contact_engine_answer.dart';
import 'package:toden_flutter/src/config/whatsapp_optin.dart';
import 'package:toden_flutter/src/i18n/translate.dart';
import 'package:toden_flutter/src/i18n/defaults_contact_delivery.dart';

import 'contact_engine_harness.dart';

// What the code screen says when Core cannot confirm a WhatsApp code. During
// Core's grace period after a refused SMS fallback the status reads
// `unknown`: the code may still arrive and still works, so the screen never
// says it failed, and "Text me instead" stays only while Core allows another
// code. Once Core says the fallback was refused for good (`delivery.reason`
// `sms_fallback_refused`), the screen says neither way worked.

const _optInOn =
    PhoneVerificationConfig(
    enabled: true, channels: ['sms', 'whatsapp'], whatsappSender: 'toden');

Map<String, Object?> _whatsappSent() => {
      ...sendBody(delivery: 'pending', resendAt: inSeconds(30)),
      'deliveryChannel': 'whatsapp',
    };

Map<String, Object?> _polled(Map<String, Object?> delivery) => {
      'challengeId': 'chal_1',
      'verified': false,
      'expiresAt': inSeconds(600),
      'deliveryChannel': 'whatsapp',
      'delivery': {'sendCount': 1, ...delivery},
    };

String _text(String key) => kContactDeliveryTexts[key]!;

Future<void> _pollOnce(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await settle(tester);
}

void main() {
  test('delivery.reason is read when Core sends it, and null otherwise', () {
    Map<String, dynamic> body(Object? reason) => {
          'delivery': {'status': 'failed', 'sendCount': 1, 'reason': reason},
        };
    expect(deliveryFrom(body('sms_fallback_refused'))!.reason,
        'sms_fallback_refused');
    expect(deliveryFrom(body(null))!.reason, isNull);
    expect(deliveryFrom(body(7))!.reason, isNull);
  });

  group('a WhatsApp code Core cannot confirm yet', () {
    testWidgets(
        'says it may still arrive and drops "Text me instead" when Core '
        'allows no further code', (tester) async {
      final adapter = EngineAdapter();
      adapter.queue(
          '/contact/challenges',
          EngineReply(
              200, _polled({'status': 'unknown', 'resendAvailableAt': null})));
      await pumpPhoneStep(tester, adapter, EngineReply(200, _whatsappSent()),
          phone: _optInOn, servedName: 'Acme Bank');
      await _pollOnce(tester);
      expect(find.text(_text('contact.delivery.unknownWhatsappNoResend')),
          findsOneWidget);
      expect(find.textContaining('could not send'), findsNothing);
      expect(find.text(defaultText(kTextMeInsteadKey)), findsNothing);
    });

    testWidgets('keeps "Text me instead" while Core still allows another code',
        (tester) async {
      final adapter = EngineAdapter();
      adapter.queue(
          '/contact/challenges',
          EngineReply(
              200,
              _polled(
                  {'status': 'unknown', 'resendAvailableAt': inSeconds(0)})));
      await pumpPhoneStep(tester, adapter, EngineReply(200, _whatsappSent()),
          phone: _optInOn, servedName: 'Acme Bank');
      await _pollOnce(tester);
      expect(
          find.text(_text('contact.delivery.unknownWhatsapp')), findsOneWidget);
      expect(find.text(defaultText(kTextMeInsteadKey)), findsOneWidget);
    });

    testWidgets('stays honest once the polls run out', (tester) async {
      final adapter = EngineAdapter();
      for (var i = 0; i < 12; i++) {
        adapter.queue(
            '/contact/challenges',
            EngineReply(
                200,
                _polled({
                  'status': 'pending',
                  'resendAvailableAt': inSeconds(30)
                })));
      }
      await pumpPhoneStep(tester, adapter, EngineReply(200, _whatsappSent()),
          phone: _optInOn, servedName: 'Acme Bank');
      // Ten polls over a minute (a WhatsApp code backs off), then it stops.
      for (var i = 0; i < 22; i++) {
        await _pollOnce(tester);
      }
      expect(find.textContaining('Your code may still arrive on WhatsApp'),
          findsOneWidget);
      expect(find.textContaining('could not send'), findsNothing);
    });
  });

  testWidgets(
      'a refused fallback says neither WhatsApp nor a text message worked',
      (tester) async {
    final adapter = EngineAdapter();
    adapter.queue(
        '/contact/challenges',
        EngineReply(
            200,
            _polled({
              'status': 'failed',
              'resendAvailableAt': null,
              'reason': 'sms_fallback_refused',
            })));
    await pumpPhoneStep(tester, adapter, EngineReply(200, _whatsappSent()),
        phone: _optInOn, servedName: 'Acme Bank');
    await _pollOnce(tester);
    expect(find.text(_text('contact.delivery.failedFallbackRefusedNoResend')),
        findsOneWidget);
    expect(find.text(defaultText(kTextMeInsteadKey)), findsNothing);
  });
}
