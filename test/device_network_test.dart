import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/services/device_signals.dart';
import 'package:toden_flutter/src/services/fingerprint_payload.dart';

import 'device_intel_fakes.dart';

// The phone's own report of its network (2026-12-21): a VPN on an iPhone came
// out in Switzerland on an address no public VPN list held. A VPN hides the
// address, not whether a VPN is up, nor the SIM's country.

void main() {
  test('reads a VPN that is up, and the countries in upper case', () {
    expect(
      normaliseNetwork({'vpn': 'active', 'simCountry': 'ng', 'carrierCountry': 'NG'}),
      {'vpnActive': true, 'simCountry': 'NG', 'carrierCountry': 'NG'},
    );
  });

  test('says no VPN only when the phone could tell, and drops anything that is not a country', () {
    expect(normaliseNetwork({'vpn': 'inactive', 'simCountry': '', 'carrierCountry': 'xyz'}), {'vpnActive': false});
    expect(normaliseNetwork({'vpn': 'unknown', 'simCountry': '', 'carrierCountry': ''}), isNull);
    expect(normaliseNetwork(null), isNull);
  });

  test("reads the iPhone's Region setting, which iOS keeps apart from the language (2026-12-21)", () {
    expect(normaliseNetwork({'vpn': 'active', 'regionCountry': 'ng'}), {'vpnActive': true, 'regionCountry': 'NG'});
    expect(normaliseNetwork({'vpn': 'unknown', 'regionCountry': '001'}), isNull);
  });

  test('rides in the fingerprint beside the components, never inside them', () async {
    final native = FakeNative()..networkOut = {'vpn': 'active', 'simCountry': 'ng', 'carrierCountry': ''};
    final signals = DeviceSignals(native: native, platform: 'android');
    final fingerprint = await collectFingerprint(
      deviceIntelligence: true,
      base: () async => {'deviceId': 'd', 'components': {'model': 'x'}},
      extras: () => signals.collect(fetchChallenge: fetcher()),
    );
    expect(fingerprint!['network'], {'vpnActive': true, 'simCountry': 'NG'});
    expect(fingerprint['components'], {'model': 'x'});
  });

  test('is read afresh each time, since a VPN goes on and off', () async {
    final native = FakeNative()..networkOut = {'vpn': 'inactive'};
    final signals = DeviceSignals(native: native, platform: 'ios');
    expect((await signals.collect(fetchChallenge: fetcher()))['network'], {'vpnActive': false});
    native.networkOut = {'vpn': 'active'};
    expect((await signals.collect(fetchChallenge: fetcher()))['network'], {'vpnActive': true});
  });
}
