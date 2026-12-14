part of 'api_service.dart';

// ─── Sandbox test contacts ────────────────────────────────────────────────────
//
// The published test numbers and test emails, for the tester's "Test data"
// picker on the phone and email steps (config/test_contacts.dart). A `part`
// so it can reach the library-private Dio client and error mapper.

extension VerificationApiTestContacts on VerificationApiService {
  /// `GET /sandbox/test-contacts`. Sandbox and Development only: the server
  /// answers 404 anywhere else. A phone list is built for [country], the
  /// phone field's dial-code country.
  Future<List<TestContact>> sandboxTestContacts(TestContactChannel channel, {String? country}) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/v1/sandbox/test-contacts',
        queryParameters: {
          'channel': channel.wire,
          if (channel == TestContactChannel.phone && (country ?? '').isNotEmpty) 'country': country,
        },
      );
      return testContactsFrom(response.data, channel);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }
}

// One list per API client, channel and country: the catalogue changes only
// with a server deploy, and going back and forth through the step asks again.
final Expando<Map<String, Future<List<TestContact>>>> _testContactLists = Expando('sandboxTestContacts');

/// The server's test contacts for [channel] (for a phone, built for
/// [country]); empty when the server answers none or refuses (a 404 outside
/// Sandbox and Development), and then asked again next time.
Future<List<TestContact>> loadTestContacts(VerificationApiService api, TestContactChannel channel, {String? country}) {
  final lists = _testContactLists[api] ??= {};
  final key = channel == TestContactChannel.phone ? '${channel.wire}/${country ?? ''}' : channel.wire;
  return lists[key] ??= api.sandboxTestContacts(channel, country: country).catchError((Object _) {
    lists.remove(key);
    return const <TestContact>[];
  });
}
