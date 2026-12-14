import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/biometric_consent.dart';
import 'package:toden_flutter/src/config/biometric_consent_flow.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/i18n/defaults_biometric_consent.dart';
import 'package:toden_flutter/src/i18n/translate.dart';
import 'package:toden_flutter/src/screens/biometric_consent_screen.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/ui_button.dart';

// ─── Biometric consent: the words, the gating, the wire and the screen ──────

class _Adapter implements HttpClientAdapter {
  _Adapter(this.body, {this.status = 200});
  final Object body;
  final int status;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

VerificationApiService _api(_Adapter adapter) =>
    VerificationApiService(baseUrl: 'https://api.example', apiKey: 'pk_test_x', httpClientAdapter: adapter);

const Map<String, Object?> _show = {
  'show': true,
  'status': 'pending',
  'trigger': 'US-IL',
  'policyUrl': 'https://example.com/policy',
  'retentionMonths': 24,
};

const _declined = VerificationApiException(statusCode: 409, error: 'session_declined', message: 'Declined.');

void main() {
  group('the text', () {
    test('uses the shared version and the exact English wording', () {
      expect(kBiometricConsentTextVersion, '2026-12-11');
      final copy = biometricConsentCopy(defaultText, 24);
      expect(copy.title, 'Consent to use your face data');
      expect(copy.paragraphs, [
        'To verify your identity, we collect face geometry from your selfie and from the photo on your ID. This is biometric data.',
        'It is used only to confirm that you are the person on the ID and to detect fraud.',
        'It is shared with the organisation that asked you to verify, and processed by Toden on its behalf.',
        'It is kept for no longer than 24 months, and deleted sooner once it is no longer needed.',
      ]);
      expect(copy.policyLink, 'Read the biometric data policy');
      expect(copy.agree, 'Agree and continue');
      expect(copy.text, [copy.title, ...copy.paragraphs].join('\n\n'));
    });

    test('names 36 months when the server gives no usable number', () {
      expect(retentionMonthsOf(null), 36);
      expect(retentionMonthsOf(0), 36);
      expect(retentionMonthsOf(2.5), 36);
      expect(retentionMonthsOf(12.0), 12);
      expect(biometricConsentCopy(defaultText, null).text, contains('no longer than 36 months'));
    });

    test('carries no em dash', () {
      expect(kBiometricConsentTexts.values.join(' '), isNot(contains('—')));
    });

    test('sends the language the words were shown in', () {
      final english = biometricConsentCopy(defaultText, 36);
      expect(consentLocale('en', english, english), 'en');
      expect(consentLocale('fr', english, english), 'en');
      final title = kBiometricConsentTexts['biometricConsent.title']!;
      final t = createTextFn(null, 'pt-BR', const {}, {title: 'Consentimento'});
      final shown = biometricConsentCopy(t, 36);
      expect(shown.title, 'Consentimento');
      expect(consentLocale('pt-BR', shown, english), 'pt-BR');
    });
  });

  group('reading the check', () {
    test('reads a full answer, keeping only a web policy link', () {
      final check = BiometricConsentCheck.fromJson(_show)!;
      expect(check.show, isTrue);
      expect(check.status, 'pending');
      expect(check.policyUrl, 'https://example.com/policy');
      expect(check.retentionMonths, 24);
      expect(BiometricConsentCheck.fromJson({..._show, 'policyUrl': 'javascript:alert(1)'})!.policyUrl, isNull);
    });

    test('is no answer without a boolean show', () {
      expect(BiometricConsentCheck.fromJson(null), isNull);
      expect(BiometricConsentCheck.fromJson({'show': 'true'}), isNull);
    });

    test('describes the ID with the back side first', () {
      expect(consentDocumentOf(country: 'us', idType: 'drivers-license', front: 'm_front', back: 'm_back'),
          {'country': 'US', 'idType': 'drivers-license', 'mediaId': 'm_back'});
      expect(consentDocumentOf(country: 'US', front: 'm_front')!['mediaId'], 'm_front');
      expect(consentDocumentOf(), isNull);
    });

    test('calls the step a selfie only when the liveness check is off', () {
      expect(biometricConsentStepOf(enableLiveness: true), 'liveness');
      expect(biometricConsentStepOf(enableLiveness: false), 'selfie');
    });
  });

  group('the check outcome', () {
    bool notDeclined(Object _) => false;

    test('asks only when the server says show', () async {
      final ask = await checkBiometricConsent(check: () async => _show, onRefusal: notDeclined);
      expect(ask, isA<ConsentAsk>());
      final skip = await checkBiometricConsent(check: () async => {..._show, 'show': false}, onRefusal: notDeclined);
      expect(skip, isA<ConsentSkip>());
    });

    test('carries on when the server is older, failing or slow', () async {
      const missing = VerificationApiException(statusCode: 404, error: 'not_found');
      expect(await checkBiometricConsent(check: () async => throw missing, onRefusal: notDeclined), isA<ConsentSkip>());
      expect(await checkBiometricConsent(check: () async => throw const SocketException('offline'), onRefusal: notDeclined),
          isA<ConsentSkip>());
      expect(await checkBiometricConsent(check: () async => 'not json', onRefusal: notDeclined), isA<ConsentSkip>());
      final never = Completer<Object?>();
      expect(
        await checkBiometricConsent(
            check: () => never.future, onRefusal: notDeclined, timeout: const Duration(milliseconds: 5)),
        isA<ConsentSkip>(),
      );
    });

    test('ends the flow on a declined session', () async {
      Object? seen;
      final outcome = await checkBiometricConsent(
        check: () async => throw _declined,
        onRefusal: (e) {
          seen = e;
          return true;
        },
      );
      expect(outcome, isA<ConsentDeclined>());
      expect(seen, same(_declined));
    });
  });

  group('agreeing', () {
    test('continues only on a recorded agreement', () async {
      expect(await agreeToBiometricConsent(agree: () async => {'status': 'given'}, onRefusal: (_) => false),
          ConsentAgreeOutcome.given);
      const failure = VerificationApiException(statusCode: 500, error: 'server_error');
      expect(await agreeToBiometricConsent(agree: () async => throw failure, onRefusal: (_) => false),
          ConsentAgreeOutcome.failed);
      expect(await agreeToBiometricConsent(agree: () async => throw _declined, onRefusal: (_) => true),
          ConsentAgreeOutcome.declined);
    });

    test('is remembered for the flow and session, never asked twice', () {
      final flow = Object();
      expect(hasAgreedInFlow(flow, 'ses_1'), isFalse);
      rememberAgreedInFlow(flow, 'ses_1');
      expect(hasAgreedInFlow(flow, 'ses_1'), isTrue);
      expect(hasAgreedInFlow(flow, 'ses_2'), isFalse);
      expect(hasAgreedInFlow(Object(), 'ses_1'), isFalse);
    });
  });

  group('the API calls', () {
    test('posts the check with the step and the ID', () async {
      final adapter = _Adapter(_show);
      final body = {
        'sessionId': 'ses_1',
        'step': 'liveness',
        'document': {'country': 'US', 'idType': 'passport', 'mediaId': 'm_1'},
      };
      expect(await _api(adapter).biometricConsentCheck(body), _show);
      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.path, '/api/v1/biometric-consent/check');
      expect(request.data, body);
    });

    test('posts the agreement with the text shown', () async {
      final adapter = _Adapter({'status': 'given', 'givenAt': '2026-12-11T10:00:00.000Z'});
      final body = {'textVersion': '2026-12-11', 'text': 'Consent', 'locale': 'en', 'step': 'selfie'};
      await _api(adapter).biometricConsentAgree(body);
      expect(adapter.requests.single.path, '/api/v1/biometric-consent/agree');
      expect(adapter.requests.single.data, body);
    });

    test('an older server answers 404, which the check reads as do not ask', () async {
      final api = _api(_Adapter({'error': 'not_found'}, status: 404));
      final outcome = await checkBiometricConsent(check: () => api.biometricConsentCheck({'step': 'liveness'}), onRefusal: (_) => false);
      expect(outcome, isA<ConsentSkip>());
    });

    test('a declined session reaches the caller as the refusal', () async {
      final api = _api(_Adapter({'error': 'session_declined', 'message': 'Declined.'}, status: 409));
      await expectLater(
        api.biometricConsentAgree({'step': 'liveness'}),
        throwsA(isA<VerificationApiException>().having((e) => e.error, 'error', 'session_declined')),
      );
    });
  });

  group('the screen', () {
    Future<void> pump(WidgetTester tester, {String? policyUrl, String? error, VoidCallback? onAgree}) =>
        tester.pumpWidget(MaterialApp(
          theme: ThemeData(extensions: const [UiColorScheme.light]),
          home: Scaffold(
            body: SingleChildScrollView(
              child: BiometricConsentScreen(
                copy: biometricConsentCopy(defaultText, 24),
                policyUrl: policyUrl,
                sending: false,
                errorMessage: error,
                onAgree: onAgree ?? () {},
              ),
            ),
          ),
        ));

    testWidgets('shows the text above ONE button, with no checkbox and no link without a policy', (tester) async {
      var agreed = false;
      await pump(tester, onAgree: () => agreed = true);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Consent to use your face data'), findsOneWidget);
      expect(find.textContaining('no longer than 24 months'), findsOneWidget);
      expect(find.byType(UiButton), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('Read the biometric data policy'), findsNothing);
      final button = find.widgetWithText(UiButton, 'Agree and continue');
      await tester.ensureVisible(button);
      await tester.tap(button);
      expect(agreed, isTrue);
    });

    testWidgets('links the policy when the server gives one, and keeps the button under an error', (tester) async {
      await pump(tester, policyUrl: 'https://example.com/policy', error: 'Something went wrong. Please try again.');
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Read the biometric data policy'), findsOneWidget);
      expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
      expect(find.widgetWithText(UiButton, 'Agree and continue'), findsOneWidget);
    });
  });

  test('the gate stands in front of the face capture, and remembers only a recorded agreement', () {
    final widget = File('lib/src/widgets/verification_widget.dart').readAsStringSync();
    expect(widget, matches(RegExp(r'VerificationStep\.liveness => BiometricConsentGate\(\s*child: LivenessScreen\(')));
    final gate = File('lib/src/screens/biometric_consent_gate.dart').readAsStringSync();
    expect(gate, contains('if (outcome == ConsentAgreeOutcome.given) {\n      rememberAgreedInFlow(_flow, sessionId);'));
    expect(gate, contains('hasAgreedInFlow(_flow, ref.read(kYCNotifierProvider).sessionId) ? _Phase.clear : _Phase.checking'));
  });
}
