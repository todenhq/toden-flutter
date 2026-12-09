import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/document_capture_check.dart';
import 'package:toden_flutter/src/config/document_capture_preview.dart';
import 'package:toden_flutter/src/config/document_country_switch.dart';
import 'package:toden_flutter/src/config/id_types.dart';
import 'package:toden_flutter/src/config/verification_config.dart';
import 'package:toden_flutter/src/providers/step_order.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/services/api_service.dart';

// ─── The holder's nationality from the capture check ─────────────────────────
//
// Core's capture check names the holder's nationality only where the document
// names one other than its own country, such as a residence card held by a
// foreign national (kyc-core docs/VOICE_GUIDANCE.md, "Who speaks",
// 2026-12-08). The liveness voice is then matched to it rather than to the
// issuer. Mirrors the React Native SDK's block of the same name
// (src/__tests__/documentCaptureCheck.test.ts). Pinned here: only a real
// ISO-2 code is kept, it is what the voice is matched to, and it goes with the
// document (a new country, a new ID, a reset).

DocumentCaptureCheckResult _answer(Map<String, dynamic> json) =>
    DocumentCaptureCheckResult.fromJson(json);

VerificationConfig _config({String? country = 'CI'}) => VerificationConfig(
      apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      country: country,
      consentStep: false,
      countries: const [
        WorkflowCountryOption(country: 'CI'),
        WorkflowCountryOption(country: 'GH'),
      ],
      idSelectionLayout: IdSelectionLayout.separate,
    );

void main() {
  group("the holder's nationality from the capture check", () {
    test('keeps a real ISO-2 code from any side, upper case', () {
      final results = [
        _answer({'side': 'front', 'face': null, 'barcode': null}),
        null, // a side the server did not answer
        _answer({
          'side': 'back',
          'face': null,
          'barcode': null,
          'country': true,
          'nationality': 'ng',
        }),
      ];
      expect(holderNationality(results), 'NG');
      // Re-attributed to another side, the answer keeps it.
      expect(results.last!.forSide('front').nationality, 'NG');
    });

    test('keeps nothing from an older server, or from an answer that is not a country code', () {
      expect(holderNationality([_answer({'side': 'back', 'face': null, 'barcode': null})]), isNull);
      for (final bad in ['Nigerian', 'NGA', '', 'N1', 3, null]) {
        expect(
          holderNationality([
            _answer({'side': 'back', 'face': null, 'barcode': null, 'nationality': bad}),
          ]),
          isNull,
          reason: '$bad',
        );
      }
      expect(holderNationality(const []), isNull);
    });

    test('is what the liveness voice is matched to, before the country of the document', () {
      final config = _config();
      expect(
        livenessVoiceCountry(
            config, const VerificationState(selectedCountry: 'CI', holderNationality: 'NG')),
        'NG',
      );
      // No nationality named: the picked country, then the app's.
      expect(livenessVoiceCountry(config, const VerificationState(selectedCountry: 'GH')), 'GH');
      expect(livenessVoiceCountry(config, const VerificationState()), 'CI');
      expect(livenessVoiceCountry(_config(country: null), const VerificationState()), isNull);
    });
  });

  group('kept in the flow state with the document', () {
    (ProviderContainer, VerificationNotifier) container() {
      final c = ProviderContainer(overrides: [
        verificationConfigProvider.overrideWithValue(_config()),
      ]);
      final n = c.read(kYCNotifierProvider.notifier);
      n.setCountry('CI');
      n.setIdType(resolveIdTypeDefinition('CI', 'national-id'));
      n.setHolderNationality('NG');
      return (c, n);
    }

    String? nationality(ProviderContainer c) => c.read(kYCNotifierProvider).holderNationality;

    test('set after each check, even to none', () {
      final (c, n) = container();
      addTearDown(c.dispose);
      expect(nationality(c), 'NG');
      n.setHolderNationality(null);
      expect(nationality(c), isNull);
    });

    test('dropped with a new country', () {
      final (c, n) = container();
      addTearDown(c.dispose);
      n.setCountry('GH');
      expect(nationality(c), isNull);
    });

    test('kept when the country picked is the one the same document names', () {
      final (c, n) = container();
      addTearDown(c.dispose);
      n.offerDocumentCountry(DocumentCountryHint(
        country: 'GH',
        idType: resolveIdTypeDefinition('GH', 'national-id'),
        preview: DocumentCapturePreview(
            idType: 'national-id', front: Uint8List.fromList(const [0xFF, 0xD8, 0xFF, 0xD9])),
      ));
      n.setCountry('GH');
      expect(nationality(c), 'NG');
    });

    test('dropped with a new ID type, kept with the same one picked again', () {
      final (c, n) = container();
      addTearDown(c.dispose);
      n.setIdType(resolveIdTypeDefinition('CI', 'national-id'));
      expect(nationality(c), 'NG');
      n.setIdType(resolveIdTypeDefinition('CI', 'passport'));
      expect(nationality(c), isNull);
    });

    test('dropped by a reset', () {
      final (c, n) = container();
      addTearDown(c.dispose);
      n.reset();
      expect(nationality(c), isNull);
    });
  });
}
