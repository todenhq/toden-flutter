import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/sms_fallback_copy.dart';
import 'package:toden_flutter/src/config/whatsapp_optin.dart';
import 'package:toden_flutter/src/i18n/translate.dart';
import 'package:toden_flutter/src/config/contact_code_screen.dart' show contactEntryCopy;
import 'package:toden_flutter/src/i18n/translate.dart' show defaultText;

import 'contact_engine_harness.dart';

// What the phone step says about the channel around the WhatsApp choice: the
// header before a code names no channel when WhatsApp is offered, the code
// screen says a text follows if WhatsApp does not arrive, and after Core
// texted the code by itself (its SMS fallback, seen by the status poll) the
// screen says so and offers only Resend. Also the refusals that are not the
// person's to fix: 402, and 422 with SMS on offer.

const _optInOn =
    PhoneVerificationConfig(
    enabled: true, channels: ['sms', 'whatsapp'], whatsappSender: 'toden');

Map<String, Object?> _whatsappSent() =>
    {...sendBody(delivery: 'unknown'), 'deliveryChannel': 'whatsapp'};

Map<String, Object?> _polled(String channel, int sendCount) => {
      'challengeId': 'chal_1',
      'verified': false,
      'expiresAt': inSeconds(600),
      'deliveryChannel': channel,
      'delivery': {'status': 'accepted', 'sendCount': sendCount},
    };

String _intro(List<String> offered) =>
    contactEntryCopy(defaultText, isPhone: true, offered: offered).intro;

void main() {
  group('the phone entry line before a code is out', () {
    test('names both channels when WhatsApp and SMS are offered', () {
      expect(_intro(const ['whatsapp', 'sms']),
          "We'll send a code by WhatsApp or SMS to check it's yours.");
    });

    test('names WhatsApp alone when it is the only channel', () {
      expect(_intro(const ['whatsapp']),
          "We'll send a code by WhatsApp to check it's yours.");
    });

    test('keeps saying SMS when only SMS is offered', () {
      expect(_intro(const ['sms']), contains('by SMS'));
    });
  });

  group('the SMS fallback on the code screen', () {
    testWidgets(
        'after a WhatsApp code, adds no line: no promise of a text, no "Code sent"',
        (tester) async {
      final adapter = EngineAdapter();
      await pumpPhoneStep(tester, adapter, EngineReply(200, _whatsappSent()),
          phone: _optInOn, servedName: 'Acme Bank');
      expect(find.textContaining("we'll text it to you"), findsNothing);
      expect(find.text('Code sent'), findsNothing);
      expect(find.text(defaultText(kTextMeInsteadKey)), findsOneWidget);
    });

    for (final reply in [_polled('whatsapp', 2), _polled('sms', 2)]) {
      testWidgets(
          'once Core texted the code (${reply['deliveryChannel']}), says so and '
          'drops "Text me instead"', (tester) async {
        final adapter = EngineAdapter();
        adapter.queue('/contact/challenges', EngineReply(200, reply));
        await pumpPhoneStep(tester, adapter, EngineReply(200, _whatsappSent()),
            phone: _optInOn, servedName: 'Acme Bank');
        await tester.pump(const Duration(seconds: 3));
        await settle(tester);
        expect(find.text("We've sent your code by text message instead."),
            findsOneWidget);
        expect(find.textContaining("we'll text it to you"), findsNothing);
        expect(find.text(defaultText(kTextMeInsteadKey)), findsNothing);
        expect(find.widgetWithText(TextButton, 'Send code on WhatsApp'), findsNothing);
      });
    }
  });

  group('refusals the person cannot fix', () {
    testWidgets('on 402, asks them to try later or contact the organisation',
        (tester) async {
      final adapter = EngineAdapter();
      await pumpPhoneStep(tester, adapter,
          const EngineReply(402, {'error': 'insufficient_credits'}),
          phone: _optInOn, servedName: 'Acme Bank');
      expect(find.text(cannotSendNowText('Acme Bank')), findsOneWidget);
    });

    testWidgets('on 402 with no organisation name, leaves the clause out',
        (tester) async {
      final adapter = EngineAdapter();
      await pumpPhoneStep(tester, adapter,
          const EngineReply(402, {'error': 'payment_required'}));
      expect(
          find.text("We can't send a code right now. Please try again later."),
          findsOneWidget);
    });

    testWidgets('on 422 whatsapp_unavailable with SMS offered, points to SMS',
        (tester) async {
      final adapter = EngineAdapter();
      await pumpPhoneStep(tester, adapter,
          const EngineReply(422, {'error': 'whatsapp_unavailable'}),
          phone: _optInOn, servedName: 'Acme Bank');
      expect(find.text(whatsappUnavailableUseSmsText()), findsOneWidget);
      expect(find.byKey(const Key('contact-send-by-row')), findsOneWidget);
    });
  });
}
