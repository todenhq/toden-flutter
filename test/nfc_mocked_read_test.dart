// ignore_for_file: invalid_use_of_protected_member
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/multi_id.dart';
import 'package:toden_flutter/src/config/test_result.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/i18n/translate.dart' show TextFn;
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/screens/nfc_mocked_screen.dart';
import 'package:toden_flutter/src/screens/nfc_screen.dart';
import 'package:toden_flutter/src/screens/nfc_screen_parts.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/services/mrz_parser.dart';
import 'package:toden_flutter/src/services/nfc_reader.dart';
import 'package:toden_flutter/src/nfc/emrtd_active_auth.dart';
import 'package:toden_flutter/src/widgets/nfc_read_ring.dart';

// ─── The mocked chip read ────────────────────────────────────────────────────
//
// Sandbox always, and Development with a test result picked, mock the chip
// step (user, 2026-12-12): Continue on the intro never touches the reader and
// moves on as a successful read, and the submission carries
// `chip: {simulated: true}`. Development with Real result and Production read
// the real chip. Mirrors the React Native SDK's mocked chip read.

class _Reader implements NfcChipReader {
  int availabilityChecks = 0;
  int reads = 0;

  @override
  Future<bool> isAvailable() async {
    availabilityChecks++;
    return true;
  }

  @override
  Future<NfcChipData> read(
    NfcMrzKey key, {
    String iosAlertMessage = '',
    ChipDocument document = ChipDocument.passport,
    TextFn? text,
    void Function(NfcReadStage stage)? onStage,
    AaChallenge? aaChallenge,
  }) async {
    reads++;
    return const NfcChipData(dg1Base64: 'ZGcx', sodBase64: 'c29k');
  }
}

class _Api extends VerificationApiService {
  _Api() : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

  VerifyRequest? submitted;
  int challenges = 0;

  @override
  Future<VerifyResponse> verify(VerifyRequest request) async {
    submitted = request;
    return const VerifyResponse(verificationId: 'ver_1', status: 'pending');
  }

  @override
  Future<AaChallenge> nfcChallenge() async {
    challenges++;
    throw StateError('no challenge in tests');
  }

  @override
  Future<void> saveProgress(String sessionId, Map<String, dynamic> progress) async {}
}

ServerSdkConfig _server(String environment, {bool picker = true}) => ServerSdkConfig(
      status: ServerConfigStatus.ready,
      environment: environment,
      testResultPicker: picker,
    );

IdTypeConfig get _passport => kCuratedIdTypes['NG']!.firstWhere((t) => t.key == 'passport');

final _scan = MrzScan(
  format: 'TD3',
  documentNumber: 'A00000001',
  dateOfBirth: DateTime(1990, 1, 1),
  dateOfExpiry: DateTime(2030, 1, 1),
);

(ProviderContainer, _Api) _container(ServerSdkConfig server, {MultiIdConfig? multiId}) {
  final api = _Api();
  final c = ProviderContainer(overrides: [
    verificationConfigProvider.overrideWithValue(VerificationConfig(
      apiKey: 'pk_test_stub',
      country: 'NG',
      consentStep: false,
      nfc: const NfcConfig(enabled: true),
      multiId: multiId,
    )),
    verificationApiServiceProvider.overrideWithValue(api),
    preloadedServerConfigProvider.overrideWithValue(server),
  ]);
  return (c, api);
}

/// The flow standing on the chip step with a passport, the pick made.
VerificationNotifier _atChipStep(ProviderContainer c, String? pick, {MrzScan? scan}) {
  final notifier = c.read(kYCNotifierProvider.notifier)..setTestOutcome(pick);
  notifier.setIdType(_passport);
  if (scan != null) notifier.setMrzScan(scan);
  notifier.state = notifier.state.copyWith(currentStep: VerificationStep.nfc);
  return notifier;
}

Future<void> _pump(WidgetTester tester, ProviderContainer c) async {
  tester.view.physicalSize = const Size(1500, 6000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: const Scaffold(body: SingleChildScrollView(child: NfcScreen())),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _tapContinue(WidgetTester tester) async {
  await tester.tap(find.text('Continue').last);
  await tester.pump();
}

void main() {
  late _Reader reader;
  setUp(() {
    reader = _Reader();
    nfcChipReaderOverride = reader;
  });
  tearDown(() => nfcChipReaderOverride = null);

  group('chipReadMocked', () {
    test('Sandbox mocks the read, whatever the pick', () {
      for (final pick in [null, 'approved', 'review', 'declined']) {
        for (final shown in [true, false]) {
          expect(chipReadMocked(environment: 'SANDBOX', pickerShown: shown, pick: pick), isTrue);
        }
      }
    });

    test('Development mocks it only for a picked result the picker offers', () {
      for (final pick in ['approved', 'review', 'declined']) {
        expect(chipReadMocked(environment: 'DEVELOPMENT', pickerShown: true, pick: pick), isTrue);
        expect(chipReadMocked(environment: 'DEVELOPMENT', pickerShown: false, pick: pick), isFalse);
      }
      expect(chipReadMocked(environment: 'DEVELOPMENT', pickerShown: true, pick: null), isFalse);
      expect(chipReadMocked(environment: 'DEVELOPMENT', pickerShown: true, pick: 'verified'), isFalse);
    });

    test('Production, or no environment yet, reads the real chip', () {
      for (final env in ['PRODUCTION', null]) {
        expect(chipReadMocked(environment: env, pickerShown: true, pick: 'approved'), isFalse);
      }
    });
  });

  group('the chip step', () {
    testWidgets('Sandbox: the photo page is ticked and Continue never touches the reader', (tester) async {
      final (c, api) = _container(_server('SANDBOX'));
      addTearDown(c.dispose);
      _atChipStep(c, 'approved');
      await _pump(tester, c);

      expect(find.byType(NfcMockedScreen), findsOneWidget);
      // No code was scanned, yet the photo page reads as done.
      expect(find.text('Photo page scanned'), findsOneWidget);

      await _tapContinue(tester);
      expect(find.byType(NfcReadRing), findsOneWidget);
      await tester.pump(kNfcTickHold);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(NfcSuccessPanel), findsOneWidget);
      expect(c.read(kYCNotifierProvider).nfcChipSimulated, isTrue);

      await _tapContinue(tester);
      expect(c.read(kYCNotifierProvider).currentStep, isNot(VerificationStep.nfc));
      expect(reader.availabilityChecks, 0);
      expect(reader.reads, 0);
      expect(api.challenges, 0);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Development with a picked result is mocked too', (tester) async {
      final (c, _) = _container(_server('DEVELOPMENT'));
      addTearDown(c.dispose);
      _atChipStep(c, 'declined', scan: _scan);
      await _pump(tester, c);
      await _tapContinue(tester);
      await tester.pump(kNfcTickHold);
      await tester.pump(const Duration(milliseconds: 600));
      expect(c.read(kYCNotifierProvider).nfcChipSimulated, isTrue);
      expect(reader.availabilityChecks + reader.reads, 0);
      await tester.pumpWidget(const SizedBox());
    });

    for (final (label, server, pick) in [
      ('Development with Real result', _server('DEVELOPMENT'), null),
      ('Development with the picker off', _server('DEVELOPMENT', picker: false), 'approved'),
      ('Production', _server('PRODUCTION', picker: false), null),
    ]) {
      testWidgets('$label reads the real chip', (tester) async {
        final (c, _) = _container(server);
        addTearDown(c.dispose);
        _atChipStep(c, pick, scan: _scan);
        await _pump(tester, c);
        expect(find.byType(NfcMockedScreen), findsNothing);
        expect(reader.availabilityChecks, 1);

        await _tapContinue(tester);
        await tester.pump(const Duration(milliseconds: 50));
        expect(reader.reads, 1);
        await tester.pump(kNfcTickHold);
        await tester.pump(const Duration(milliseconds: 600));
        final s = c.read(kYCNotifierProvider);
        expect(s.nfcChipData, isNotNull);
        expect(s.nfcChipSimulated, isFalse);
        await tester.pumpWidget(const SizedBox());
      });
    }
  });

  group('the submission', () {
    Future<Map<String, dynamic>> submitted(ServerSdkConfig server, String? pick,
        {NfcChipData? chip, bool simulated = true}) async {
      final (c, api) = _container(server);
      addTearDown(c.dispose);
      final notifier = _atChipStep(c, pick);
      if (simulated) notifier.setNfcChipSimulated();
      if (chip != null) notifier.setNfcChipData(chip);
      await notifier.submitAsync();
      return api.submitted!.toJson();
    }

    test('a mocked read sends chip: {simulated: true} and no nfc block', () async {
      final sandbox = await submitted(_server('SANDBOX'), 'approved');
      expect(sandbox['chip'], {'simulated': true});
      expect(sandbox.containsKey('nfc'), isFalse);
      final development = await submitted(_server('DEVELOPMENT'), 'review');
      expect(development['chip'], {'simulated': true});
    });

    test('never without a mocked read, nor where the read is real', () async {
      expect((await submitted(_server('SANDBOX'), 'approved', simulated: false)).containsKey('chip'), isFalse);
      expect((await submitted(_server('DEVELOPMENT'), null)).containsKey('chip'), isFalse);
      expect((await submitted(_server('PRODUCTION', picker: false), null)).containsKey('chip'), isFalse);
    });

    test('a real chip read wins over a mocked one', () async {
      final body = await submitted(_server('SANDBOX'), 'approved', chip: const NfcChipData(dg1Base64: 'ZGcx'));
      expect(body.containsKey('chip'), isFalse);
      expect(body['nfc'], isNotNull);
    });

    test('a new ID clears the mocked read', () {
      final (c, _) = _container(_server('SANDBOX'));
      addTearDown(c.dispose);
      final notifier = _atChipStep(c, 'approved')..setNfcChipSimulated();
      notifier.setIdType(kCuratedIdTypes['NG']!.firstWhere((t) => t.key != 'passport'));
      expect(c.read(kYCNotifierProvider).nfcChipSimulated, isFalse);
    });

    test('never beside several IDs', () async {
      final (c, api) = _container(_server('SANDBOX'), multiId: const MultiIdConfig(count: 2, minPassed: 2));
      addTearDown(c.dispose);
      final notifier = _atChipStep(c, 'approved')..setNfcChipSimulated();
      notifier.state = notifier.state.copyWith(multiIdSlots: const [
        MultiIdSlot(idType: 'passport', documentFront: 'med_passport'),
        MultiIdSlot(idType: 'bvn', idNumber: '22222222222'),
      ]);
      await notifier.submitAsync();
      final body = api.submitted!.toJson();
      expect(body['idChecks'], isNotNull);
      expect(body.containsKey('chip'), isFalse);
    });
  });
}
