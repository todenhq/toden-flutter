import 'package:flutter/foundation.dart';

import '../config/test_contacts.dart';
import '../config/test_ids.dart' show testIdsOffered;
import '../services/api_service.dart';

// ─── Contact verification: the tester's test contacts ────────────────────────
//
// The rows behind the "Test data" control on the phone and email steps
// (config/test_contacts.dart). Asked only where the server simulates sends
// (Sandbox, Development); a phone list is the dial-code country's, so it is
// asked again when the field's country changes, and an answer for a country
// the field has since left is dropped.

class ContactTestData extends ChangeNotifier {
  ContactTestData({required this.channel});

  final TestContactChannel channel;

  List<TestContact> _rows = const [];
  String? _wanted;
  bool _disposed = false;

  /// The rows for the field as it stands; empty until the server answers,
  /// and wherever it lists none.
  List<TestContact> get rows => _rows;

  /// Asks for the list ([country]: the phone field's dial-code country).
  /// Nothing is asked outside Sandbox and Development.
  void load(VerificationApiService api, {required String? environment, String? country}) {
    if (!testIdsOffered(environment)) return;
    final isPhone = channel == TestContactChannel.phone;
    if (isPhone && (country ?? '').isEmpty) return;
    final wanted = isPhone ? country! : channel.wire;
    if (wanted == _wanted) return;
    _wanted = wanted;
    loadTestContacts(api, channel, country: isPhone ? country : null).then((rows) {
      if (_disposed || wanted != _wanted) return;
      _rows = rows;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
