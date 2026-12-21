import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/services/fingerprint_payload.dart';

// A session declined before it submits still has a device report: the session
// start carries the quick fingerprint (kyc-core session-decline/report.ts).
void main() {
  final base = <String, dynamic>{
    'deviceId': 'idfv_1',
    'components': {'timezone': 'Africa/Accra', 'model': 'Pixel 8'},
  };

  test('carries the base alone, never an integrity claim or an attestation', () async {
    final fingerprint = await sessionStartFingerprint(deviceIntelligence: true, base: () async => base);
    expect(fingerprint, base);
    expect(fingerprint!.containsKey('attestation'), isFalse);
    expect(fingerprint.containsKey('integrity'), isFalse);
  });

  test('carries nothing when Device Intelligence is off', () async {
    var asked = false;
    final fingerprint = await sessionStartFingerprint(
      deviceIntelligence: false,
      base: () async {
        asked = true;
        return base;
      },
    );
    expect(fingerprint, isNull);
    expect(asked, isFalse);
  });

  test('never fails the session start when the base cannot be read', () async {
    final fingerprint = await sessionStartFingerprint(deviceIntelligence: true, base: () async => throw Exception('no device info'));
    expect(fingerprint, isNull);
  });
}
