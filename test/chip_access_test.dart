import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/document_capture_check.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show ServerConfigStatus, ServerSdkConfig;
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/services/mrz_parser.dart';

// ─── The chip's key from the server's capture check ──────────────────────────
//
// The chip step needs the document number and the dates of birth and expiry
// off the photo page. The device reads them from the captured photo, but on a
// hand-held photo that read often misses and the applicant scans the page
// again. Core's capture check reads the zone too (2026-12-01) and, for a
// chip-capable ID with the chip step on, sends the key back as `chipAccess`.
// It stands in for a missed device read, never replaces one, and goes with the
// photo on a retake. Synthetic values only.

const _key = {
  'documentNumber': 'X1234567',
  'dateOfBirth': '900115',
  'dateOfExpiry': '310620',
};

DocumentCaptureCheckResult _result(Object? chipAccess, {String side = 'front'}) =>
    DocumentCaptureCheckResult.fromJson({
      'side': side,
      'face': true,
      'barcode': null,
      'chipAccess': chipAccess,
    });

ProviderContainer _container() {
  final c = ProviderContainer(overrides: [
    verificationConfigProvider.overrideWithValue(const VerificationConfig(
      apiKey: 'pk_test_stub',
      country: 'NG',
      consentStep: false,
      enableSelfie: false,
      silentCapture: false,
    )),
    verificationApiServiceProvider.overrideWithValue(
      VerificationApiService(baseUrl: 'http://stub', apiKey: 'pk_test_stub'),
    ),
    preloadedServerConfigProvider.overrideWithValue(
      const ServerSdkConfig(status: ServerConfigStatus.ready),
    ),
  ]);
  addTearDown(c.dispose);
  return c;
}

IdTypeConfig _id(String key) =>
    kCuratedIdTypes['NG']!.firstWhere((t) => t.key == key);

MrzScan _deviceScan() => MrzScan(
      format: 'TD3',
      documentNumber: 'DEVICE01',
      dateOfBirth: DateTime(1985, 3, 2),
      dateOfExpiry: DateTime(2030, 4, 5),
    );

MrzScan _checkedScan() =>
    chipAccessScan([_result(_key)], passport: true, now: DateTime(2026, 12, 1))!;

void main() {
  group('chipAccess on the capture check answer', () {
    test('a well-formed key is read', () {
      final access = _result(_key).chipAccess!;
      expect(access.documentNumber, 'X1234567');
      expect(access.dateOfBirth, '900115');
      expect(access.dateOfExpiry, '310620');
    });

    test('the number is upper-cased and trimmed, and may run past nine', () {
      final access = _result({..._key, 'documentNumber': ' ab12345678901 '}).chipAccess;
      expect(access?.documentNumber, 'AB12345678901');
    });

    test('anything malformed is no key at all', () {
      for (final bad in <Object?>[
        null,
        'X1234567',
        <String, dynamic>{},
        {..._key, 'documentNumber': ''},
        {..._key, 'documentNumber': 'X1234<<<'},
        {..._key, 'documentNumber': 'X12-4567'},
        {..._key, 'documentNumber': 1234567},
        {..._key, 'dateOfBirth': '90011'},
        {..._key, 'dateOfBirth': '1990-01-15'},
        {..._key, 'dateOfExpiry': '31062O'},
        {..._key, 'dateOfExpiry': 310620},
        {'documentNumber': 'X1234567', 'dateOfBirth': '900115'},
      ]) {
        expect(_result(bad).chipAccess, isNull, reason: '$bad');
      }
    });

    test('an older server without it is unchanged', () {
      final r = DocumentCaptureCheckResult.fromJson({'side': 'front', 'face': true, 'barcode': null});
      expect(r.chipAccess, isNull);
      expect(r.face, isTrue);
    });

    test('the key travels with the side it is attributed to', () {
      expect(_result(_key, side: '').forSide('front').chipAccess?.documentNumber, 'X1234567');
    });
  });

  group('chipAccessScan', () {
    final now = DateTime(2026, 12, 1);

    test('builds the scan the chip step reads, dates on the same YYMMDD', () {
      final scan = chipAccessScan([_result(_key)], passport: true, now: now)!;
      expect(scan.format, 'TD3');
      expect(scan.documentNumber, 'X1234567');
      expect(scan.dateOfBirth, DateTime(1990, 1, 15));
      expect(scan.dateOfExpiry, DateTime(2031, 6, 20));
      expect(scan.displayName, isEmpty, reason: 'the key carries no names');
    });

    test('an ID card reads as a TD1 zone', () {
      expect(chipAccessScan([_result(_key)], passport: false, now: now)?.format, 'TD1');
    });

    test('the first usable key wins, usually the front', () {
      final scan = chipAccessScan([
        null,
        _result(null),
        _result({..._key, 'dateOfBirth': '900231'}), // 31 February
        _result({..._key, 'documentNumber': 'BACK0001'}, side: 'back'),
        _result({..._key, 'documentNumber': 'LATER001'}, side: 'back'),
      ], passport: true, now: now);
      expect(scan?.documentNumber, 'BACK0001');
    });

    test('none carried means none', () {
      expect(chipAccessScan([null, _result(null)], passport: true, now: now), isNull);
      expect(chipAccessScan(const [], passport: true, now: now), isNull);
    });

    test('a month or day out of range is refused', () {
      for (final date in ['901315', '900100', '900132']) {
        expect(
          mrzScanFromAccessKey(
            format: 'TD3',
            documentNumber: 'X1234567',
            dateOfBirth: date,
            dateOfExpiry: '310620',
            now: now,
          ),
          isNull,
          reason: date,
        );
      }
    });
  });

  group('the scan state', () {
    test('a checked key fills an empty slot, so the chip step skips its scan', () {
      final c = _container();
      c.read(kYCNotifierProvider.notifier).adoptCheckedMrzScan(_checkedScan());
      expect(c.read(kYCNotifierProvider).mrzScan?.documentNumber, 'X1234567');
    });

    test("it never overrides the device's own read", () {
      final c = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setMrzScan(_deviceScan());
      notifier.adoptCheckedMrzScan(_checkedScan());
      expect(c.read(kYCNotifierProvider).mrzScan?.documentNumber, 'DEVICE01');
    });

    test('a retake clears it, and the next check fills it again', () {
      final c = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.adoptCheckedMrzScan(_checkedScan());
      notifier.clearMrzScan();
      expect(c.read(kYCNotifierProvider).mrzScan, isNull);
      notifier.adoptCheckedMrzScan(_checkedScan());
      expect(c.read(kYCNotifierProvider).mrzScan, isNotNull);
    });

    test('retaking the back keeps a code read off the front', () {
      final c = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setMrzScan(_deviceScan(), side: 'front');
      notifier.clearMrzScan(retakenSide: 'back');
      expect(c.read(kYCNotifierProvider).mrzScan?.documentNumber, 'DEVICE01');
      expect(c.read(kYCNotifierProvider).mrzScanSide, 'front');
    });

    test('retaking the front clears a code read off the front', () {
      final c = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setMrzScan(_deviceScan(), side: 'front');
      notifier.clearMrzScan(retakenSide: 'front');
      expect(c.read(kYCNotifierProvider).mrzScan, isNull);
      expect(c.read(kYCNotifierProvider).mrzScanSide, isNull);
    });

    test('retaking the back clears a code read off the back', () {
      final c = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.adoptCheckedMrzScan(_checkedScan(), side: 'back');
      expect(c.read(kYCNotifierProvider).mrzScanSide, 'back');
      notifier.clearMrzScan(retakenSide: 'back');
      expect(c.read(kYCNotifierProvider).mrzScan, isNull);
    });

    test('a code of unknown side goes on any retake', () {
      final c = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.adoptCheckedMrzScan(_checkedScan(), side: '');
      expect(c.read(kYCNotifierProvider).mrzScanSide, isNull);
      notifier.clearMrzScan(retakenSide: 'back');
      expect(c.read(kYCNotifierProvider).mrzScan, isNull);
    });

    test('a retake that drops both photos clears a code from either side', () {
      final c = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setMrzScan(_deviceScan(), side: 'back');
      notifier.clearMrzScan();
      expect(c.read(kYCNotifierProvider).mrzScan, isNull);
    });

    test('the checked key carries the side its answer was asked about', () {
      final read = chipAccessRead([
        _result(null),
        _result(_key, side: 'back'),
      ], passport: false, now: DateTime(2026, 12, 1));
      expect(read?.side, 'back');
      expect(read?.scan.documentNumber, 'X1234567');
    });

    test('another ID clears a front code too, and its side', () {
      final c = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setIdType(_id('passport'));
      notifier.setMrzScan(_deviceScan(), side: 'front');
      notifier.setIdType(_id('nin-slip'));
      expect(c.read(kYCNotifierProvider).mrzScan, isNull);
      expect(c.read(kYCNotifierProvider).mrzScanSide, isNull);
    });

    test('another ID clears it; the same ID picked again keeps it', () {
      final c = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setIdType(_id('passport'));
      notifier.adoptCheckedMrzScan(_checkedScan());
      notifier.setIdType(_id('passport'));
      expect(c.read(kYCNotifierProvider).mrzScan, isNotNull);
      notifier.setIdType(_id('nin-slip'));
      expect(c.read(kYCNotifierProvider).mrzScan, isNull);
    });

    test('another country clears it', () {
      final c = _container();
      final notifier = c.read(kYCNotifierProvider.notifier);
      notifier.setCountry('NG');
      notifier.setIdType(_id('passport'));
      notifier.adoptCheckedMrzScan(_checkedScan());
      notifier.setCountry('GH');
      expect(c.read(kYCNotifierProvider).mrzScan, isNull);
    });
  });

  group('the document step', () {
    // Pinned against the source: neither half fails loudly. A key never taken
    // just looks like "the chip step wants a scan"; one kept past a retake
    // fails at the chip with another document in hand.
    final source =
        File('lib/src/screens/document_capture_screen.dart').readAsStringSync();

    String body(String signature) {
      final start = source.indexOf(signature);
      expect(start, isNot(-1), reason: 'missing $signature');
      return source.substring(start, source.indexOf('\n  }\n', start));
    }

    test('takes the key once the checks answer', () {
      final continueBody = body('Future<void> _onContinue()');
      final adopt = continueBody.indexOf('_adoptChipAccess(notifier, results);');
      expect(adopt, isNot(-1));
      expect(adopt, greaterThan(continueBody.indexOf('await Future.wait(checks);')));
      final adoptBody = body('void _adoptChipAccess(');
      expect(adoptBody, contains('if (!_wantsMrz) return;'));
      expect(adoptBody, contains('notifier.adoptCheckedMrzScan(read.scan, side: read.side)'));
    });

    test('a front retake drops the key whatever side it came from; a back retake only its own', () {
      final front = body('void _retakeFront()');
      expect(front, contains('clearMrzScan()'));
      expect(front, contains("_supersedeMrzReads(const ['front', 'back'])"));
      final back = body('void _retakeBack()');
      expect(back, contains("clearMrzScan(retakenSide: 'back')"));
      expect(back, contains("_supersedeMrzReads(const ['back'])"));
    });

    test('a late on-device read for a retaken side is dropped, per side', () {
      final read = body('void _maybeReadMrz(');
      expect(read, contains('final generation = _mrzReadGeneration[side];'));
      expect(read, contains('if (generation != _mrzReadGeneration[side]) return;'));
      expect(source, contains("_maybeReadMrz([bytes, cropped], side: 'front')"));
      expect(source, contains("_maybeReadMrz([compressed], side: 'front')"));
    });
  });
}
