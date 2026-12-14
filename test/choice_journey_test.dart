import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/id_types.dart';
import 'package:toden_flutter/src/config/verification_config.dart';
import 'package:toden_flutter/src/providers/session_restore.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/utils/step_log.dart';

// ─── The applicant choosing and changing their ID's country and ID type ─────
//
// On the journey (user request 2026-12-01), in the shape shared with kyc-core
// and the web and React Native SDKs: `country_selected` CC, `country_changed`
// AA>BB, `id_type_selected` CC:idType, `id_type_changed` AA:from>BB:to.

const _features = SdkIdTypeFeatures(documentVerification: true, livenessCheck: true, govDbCheck: false);

SdkConfigIdType _row(String country, String idType) => SdkConfigIdType(
      country: country,
      idType: idType,
      features: _features,
      label: idType,
      requiresDocumentCapture: true,
    );

String _read(String rel) => File('lib/src/$rel').readAsStringSync();

void main() {
  final t0 = DateTime.utc(2026, 12, 1, 9);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

  List<List<Object?>> events() => ((StepLog.snapshot()?['events'] as List?) ?? const [])
      .cast<Map<String, dynamic>>()
      .map((e) => [e['code'], e['detail']])
      .toList();

  setUp(StepLog.reset);

  group('the language choice', () {
    test('is recorded from the language shown to the one picked, and not for the same one', () {
      StepLog.recordLanguageChange('en', 'fr', now: at(0));
      StepLog.recordLanguageChange('fr', 'fr', now: at(1));
      StepLog.recordLanguageChange('fr', 'pt-BR', now: at(2));
      expect(events(), [
        ['language_changed', 'en>fr'],
        ['language_changed', 'fr>pt-BR'],
      ]);
    });

    test('is recorded where the language is picked', () {
      final picker = File('lib/src/widgets/language_picker.dart').readAsStringSync();
      expect(picker, contains('StepLog.recordLanguageChange(current.code, picked);'));
    });
  });

  group('the country choice', () {
    test('is selected when none was in place, and changed (from>to) when it replaces one', () {
      StepLog.record(VerificationStep.countrySelect);
      StepLog.recordCountryChoice(null, 'NG', now: at(0));
      StepLog.recordCountryChoice('NG', 'ke', now: at(1));
      expect(events(), [
        ['country_selected', 'NG'],
        ['country_changed', 'NG>KE'],
      ]);
      expect((StepLog.snapshot()!['events'] as List).first['step'], 'country-select');
    });

    test('records nothing for the same country again', () {
      StepLog.recordCountryChoice('NG', 'NG', now: at(0));
      StepLog.recordCountryChoice('ng', 'NG', now: at(1));
      expect(events(), isEmpty);
    });

    test('keeps only a detail of the fixed shape, so nothing but a country code can ride on it', () {
      StepLog.recordEvent('country_selected', detail: 'Nigeria', now: at(0));
      StepLog.recordEvent('country_changed', detail: 'NG>Kenya', now: at(1));
      StepLog.recordEvent('id_type_selected', detail: 'NG:Passport 123', now: at(2));
      StepLog.recordEvent('id_type_changed', detail: 'NG:nin', now: at(3));
      StepLog.recordEvent('country_selected', now: at(4));
      expect(events(), isEmpty);
    });
  });

  group('the ID choice', () {
    test('is selected for the first pick, changed for another, and nothing for the same again', () {
      StepLog.record(VerificationStep.idType);
      StepLog.recordIdTypeChoice(0, 'NG', 'nin', now: at(0));
      StepLog.recordIdTypeChoice(0, 'NG', 'drivers-license', currentIdType: 'nin', now: at(1));
      StepLog.recordIdTypeChoice(0, 'NG', 'drivers-license', currentIdType: 'drivers-license', now: at(2));
      expect(events(), [
        ['id_type_selected', 'NG:nin'],
        ['id_type_changed', 'NG:nin>NG:drivers-license'],
      ]);
    });

    test('counts the pick made before a country change as the "from", though the change cleared it', () {
      StepLog.recordIdTypeChoice(0, 'NG', 'passport', now: at(0));
      StepLog.recordCountryChoice('NG', 'KE', now: at(1));
      StepLog.recordIdTypeChoice(0, 'KE', 'national-id', now: at(2));
      expect(events(), [
        ['id_type_selected', 'NG:passport'],
        ['country_changed', 'NG>KE'],
        ['id_type_changed', 'NG:passport>KE:national-id'],
      ]);
    });

    test('is a change from the restored selection on a resumed run', () {
      final restored = restoredState(const VerificationState(), {
        'step': 'id-type',
        'data': {'selectedCountry': 'GH', 'selectedIdType': 'ghana-card'},
      });
      expect(events(), isEmpty);
      StepLog.recordIdTypeChoice(0, 'GH', 'passport', currentIdType: restored.selectedIdType?.key, now: at(0));
      expect(events(), [
        ['id_type_changed', 'GH:ghana-card>GH:passport'],
      ]);
    });

    test('keeps the ID as is across "Switch to {country}": picking it again there is no change', () {
      StepLog.recordIdTypeChoice(0, 'NG', 'passport', now: at(0));
      StepLog.recordCountryChoice('NG', 'GH', now: at(1));
      StepLog.recordIdTypeChoice(0, 'GH', 'passport', currentIdType: 'passport', now: at(2));
      expect(events(), [
        ['id_type_selected', 'NG:passport'],
        ['country_changed', 'NG>GH'],
      ]);
    });

    test('gives each multi-ID check its own pick, never a change between checks', () {
      StepLog.record(VerificationStep.idType);
      StepLog.recordIdTypeChoice(0, 'NG', 'nin', now: at(0));
      StepLog.record(VerificationStep.idType, slot: 2);
      StepLog.recordIdTypeChoice(1, 'NG', 'bvn', now: at(1));
      StepLog.recordIdTypeChoice(1, 'NG', 'passport', currentIdType: 'bvn', now: at(2));
      StepLog.recordIdTypeChoice(0, 'NG', 'vnin', currentIdType: 'nin', now: at(3));
      expect(events(), [
        ['id_type_selected', 'NG:nin'],
        ['id_type_selected', 'NG:bvn'],
        ['id_type_changed', 'NG:bvn>NG:passport'],
        ['id_type_changed', 'NG:nin>NG:vnin'],
      ]);
    });

    test('forgets the picks with the rest of the journey when a session starts', () {
      StepLog.recordIdTypeChoice(0, 'NG', 'nin', now: at(0));
      StepLog.reset();
      StepLog.recordIdTypeChoice(0, 'NG', 'bvn', now: at(5000));
      expect(events(), [
        ['id_type_selected', 'NG:bvn'],
      ]);
    });
  });

  group('what is not the applicant choosing', () {
    test('records nothing from the notifier: a guessed country, a set ID or a switch', () {
      final c = ProviderContainer(overrides: [
        verificationConfigProvider.overrideWithValue(const VerificationConfig(
          apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          country: 'ZA',
          consentStep: false,
          countries: [WorkflowCountryOption(country: 'ZA'), WorkflowCountryOption(country: 'NG')],
          idSelectionLayout: IdSelectionLayout.separate,
        )),
        preloadedServerConfigProvider.overrideWithValue(ServerSdkConfig(
          status: ServerConfigStatus.ready,
          idTypes: [_row('ZA', 'passport'), _row('NG', 'passport')],
        )),
      ]);
      addTearDown(c.dispose);
      final n = c.read(kYCNotifierProvider.notifier);
      StepLog.reset();
      n.setCountryAuto('NG');
      n.setCountry('ZA');
      n.setIdType(resolveIdTypeDefinition('ZA', 'passport'));
      n.switchDocumentCountry('NG', resolveIdTypeDefinition('NG', 'passport'));
      expect(c.read(kYCNotifierProvider).selectedCountry, 'NG');
      expect(events(), isEmpty);
    });

    test('records the ID only from a tap on the picker', () {
      final screen = _read('screens/id_type_screen.dart');
      expect(RegExp(r'recordIdTypeChoice\(').allMatches(screen), hasLength(1));
      expect(screen, matches(RegExp(r"logChoice\('idType'\);\s*recordIdTypeChoice\(plan\?\.index \?\? 0, country, idTypeConfig\.key")));
    });

    test('records the country field only on a pick, never for the country it opens on', () {
      // It opens on the person's own country when the app or their phone
      // names it (user decision 2026-12-08): not their pick, so not recorded.
      final field = _read('screens/id_country_field.dart');
      final opening = field.substring(field.indexOf('final preselect ='), field.indexOf('return CountrySummarySelect('));
      expect(opening, contains('setCountryAuto(preselect)'));
      expect(opening, isNot(contains('recordCountryChoice')));
      expect(field, matches(RegExp(r'void pickIdCountry[\s\S]*?recordCountryChoice\(current, code\);\s*ref\.read\(kYCNotifierProvider\.notifier\)\.setCountry\(code\)')));
      expect(field, contains('onPick: (code) => pickIdCountry(ref, code)'));
    });

    test('records the country step pick, the document-country hint path included', () {
      final screen = _read('screens/country_select_screen.dart');
      expect(screen, matches(RegExp(r'recordCountryChoice\(ref\.read\(kYCNotifierProvider\)\.selectedCountry, code\);\s*notifier\.setCountry\(code\)')));
    });

    test('records "Switch to {country}" as a country change, once the switch took', () {
      final screen = _read('screens/document_capture_screen.dart');
      expect(
        screen,
        matches(RegExp(r'switchDocumentCountry\(country, idType\);[\s\S]{0,200}selectedCountry ==\s*country\.toUpperCase\(\)\) \{\s*recordCountryChoice\(from, country\)')),
      );
    });
  });
}
