import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/services/api_service.dart';

// ─── A submission tries the session once more ────────────────────────────────
//
// The session starts at mount and the flow carries on if that fails. A
// business application that verifies its applicant was then refused at the
// very last step (user report 2026-11-28). The submit now tries once more, and
// where the flow cannot go on without one it says so before anything is sent.

class _Api extends VerificationApiService {
  _Api({required this.failingStarts}) : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

  /// How many /session/start calls fail before one answers.
  int failingStarts;
  int starts = 0;
  VerifyRequest? submitted;

  @override
  Future<SessionStartResponse> startSession({
    String? externalUserId,
    String? workflowId,
    String? deviceRef,
    Map<String, dynamic>? device,
  }) async {
    starts += 1;
    if (starts <= failingStarts) {
      throw const VerificationApiException(statusCode: 500, error: 'internal_error');
    }
    return const SessionStartResponse(sessionId: 'hs_retry', resumed: false);
  }

  @override
  Future<VerifyResponse> verify(VerifyRequest request) async {
    submitted = request;
    return const VerifyResponse(verificationId: 'ver_1', status: 'pending');
  }

  @override
  Future<void> saveProgress(String sessionId, Map<String, dynamic> progress) async {}
}

List<Override> _overrides(_Api api, VerificationConfig config) => [
      verificationConfigProvider.overrideWithValue(config),
      verificationApiServiceProvider.overrideWithValue(api),
      preloadedServerConfigProvider.overrideWithValue(const ServerSdkConfig(status: ServerConfigStatus.ready)),
      kYCNotifierProvider.overrideWith(VerificationNotifier.new),
    ];

void main() {
  test('a session that failed at mount is started before the submission names it', () async {
    final api = _Api(failingStarts: 1);
    final c = ProviderContainer(overrides: _overrides(api, const VerificationConfig(
      apiKey: 'pk_test_stub',
      country: 'NG',
      scope: 'address',
      consentStep: false,
      addressCollection: AddressCollectionConfig(enabled: true),
    )));
    addTearDown(c.dispose);
    final notifier = c.read(kYCNotifierProvider.notifier);
    // Let the mount's start fail.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(c.read(kYCNotifierProvider).sessionId, isNull);

    notifier.setAddress(const AddressState(lat: 4.95, lng: 8.32));
    await notifier.submitAsync();
    expect(api.submitted!.sessionId, 'hs_retry');
  });

  test('a business application that verifies its applicant says so plainly when no session will start', () async {
    final api = _Api(failingStarts: 99);
    final c = ProviderContainer(overrides: _overrides(api, VerificationConfig(
      apiKey: 'pk_test_stub',
      country: 'NG',
      consentStep: false,
      subjectType: 'business',
      business: WorkflowBusinessConfig.fromJson({'country': 'NG', 'applicant': {'verification': true}}),
    )));
    addTearDown(c.dispose);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await expectLater(
      c.read(kYCNotifierProvider.notifier).submitAsync(),
      throwsA(isA<VerificationApiException>().having((e) => e.error, 'error', 'session_unavailable')),
    );
    expect(api.submitted, isNull);
  });
}
