import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/screens/contact_verification_screen.dart';
import 'package:toden_flutter/src/services/api_service.dart';

// The phone step on a real VerificationApiService over a fake HTTP adapter,
// so the requests the step makes (send, resend, status, check) are recorded
// exactly as they go on the wire. Replies are queued per path.

class EngineReply {
  final int status;
  final Object? body;

  /// How long the answer takes, so a request can still be out when another
  /// one starts or answers.
  final Duration delay;
  const EngineReply(this.status, this.body, {this.delay = Duration.zero});
}

class EngineAdapter implements HttpClientAdapter {
  final Map<String, List<EngineReply>> replies = {};
  final List<RequestOptions> requests = [];

  void queue(String path, EngineReply reply) =>
      replies.putIfAbsent(path, () => []).add(reply);

  /// The paths requested, without the `/api/v1` base or a challenge id.
  List<String> get paths => requests
      .map((r) => r.path.replaceFirst('/api/v1', '').replaceFirst(
          RegExp(r'^/contact/challenges/.*'), '/contact/challenges'))
      .toList();

  List<Object?> bodiesOf(String path) => [
        for (final r in requests)
          if (r.path == '/api/v1$path') r.data
      ];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final key = options.path.startsWith('/api/v1/contact/challenges/')
        ? '/contact/challenges'
        : options.path.replaceFirst('/api/v1', '');
    final queue = replies[key];
    final reply = queue == null || queue.isEmpty
        ? const EngineReply(404, {'error': 'not_found'})
        : queue.removeAt(0);
    if (reply.delay > Duration.zero) await Future<void>.delayed(reply.delay);
    return ResponseBody.fromString(jsonEncode(reply.body), reply.status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        });
  }

  @override
  void close({bool force = false}) {}
}

class EngineApi extends VerificationApiService {
  EngineApi(EngineAdapter adapter)
      : super(
            baseUrl: 'https://api.example',
            apiKey: 'pk_test_x',
            httpClientAdapter: adapter);

  @override
  Future<SessionStartResponse> startSession({
    String? externalUserId,
    String? workflowId,
    String? deviceRef,
    Map<String, dynamic>? device,
  }) async =>
      const SessionStartResponse(sessionId: 'hs_test', resumed: false);

  @override
  Future<void> saveProgress(
      String sessionId, Map<String, dynamic> progress) async {}
}

String inSeconds(int seconds) =>
    DateTime.now().toUtc().add(Duration(seconds: seconds)).toIso8601String();

/// A send or resend answer. [delivery] null is a legacy (flag-OFF) answer;
/// [resendAt] `'absent'` leaves the time out of the delivery.
Map<String, Object?> sendBody({
  String challengeId = 'chal_1',
  String? delivery,
  Object? resendAt = 'absent',
}) =>
    {
      'challengeId': challengeId,
      'expiresAt': inSeconds(600),
      'deliveryChannel': 'sms',
      'codeLength': 6,
      if (delivery != null)
        'delivery': {
          'status': delivery,
          'sendCount': 1,
          if (resendAt != 'absent') 'resendAvailableAt': resendAt,
        },
    };

/// Pumps the phone step and sends the first code, answered by [first].
Future<void> pumpPhoneStep(
    WidgetTester tester, EngineAdapter adapter, EngineReply first,
    {PhoneVerificationConfig phone =
        const PhoneVerificationConfig(enabled: true),
    Map<String, Map<String, String>>? texts,
    String? servedName}) async {
  adapter.queue('/contact/send', first);
  final container = ProviderContainer(overrides: [
    verificationConfigProvider.overrideWithValue(VerificationConfig(
      apiKey: 'pk_test_x',
      country: 'NG',
      consentStep: false,
      phoneVerification: phone,
      texts: texts,
    )),
    verificationApiServiceProvider.overrideWithValue(EngineApi(adapter)),
    // A served organisation name lets the step show the WhatsApp choice.
    preloadedServerConfigProvider.overrideWithValue(ServerSdkConfig(
      status: ServerConfigStatus.ready,
      branding: servedName == null
          ? null
          : SdkConfigBranding(companyName: servedName),
    )),
    kYCNotifierProvider.overrideWith(VerificationNotifier.new),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: const Scaffold(
        body: SingleChildScrollView(
            child: ContactVerificationScreen(channel: 'phone')),
      ),
    ),
  ));
  await tester.pump();
  await tester.enterText(find.byType(TextField), '8031234567');
  await tester.pump();
  // WhatsApp is the default whenever Core serves it: the main button then
  // reads "Send code on WhatsApp" (its press is the opt-in), else "Send code".
  final whatsapp = find.text('Send code on WhatsApp');
  await tester.tap(
      whatsapp.evaluate().isNotEmpty ? whatsapp : find.text('Send code'));
  await settle(tester);
}

/// Lets the answer land: Dio schedules on zero-length timers, which only a
/// pump WITH a duration fires under the test's fake clock.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 1));
  }
}

/// The code field (the only text field once a code is out).
TextField codeField(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField));
