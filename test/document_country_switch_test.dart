import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/document_capture_check.dart';
import 'package:toden_flutter/src/config/document_capture_preview.dart';
import 'package:toden_flutter/src/config/document_country_switch.dart';
import 'package:toden_flutter/src/config/id_types.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/config/verification_config.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/wrong_country_sheet.dart';
import 'package:toden_flutter/src/widgets/ui_button.dart';

// ─── "Switch to {country}" on a document from another country ────────────────
//
// Core names the country a wrong-country document is from (2026-12-01). When
// the flow offers that country and the same ID there, one tap switches and
// the photos are kept: nothing is captured, uploaded or read again. Pinned
// here: when the switch is offered, that switching keeps every capture, that
// "Choose another country" then picking that country keeps them too, and the
// card's words.

const _features = SdkIdTypeFeatures(
  documentVerification: true,
  livenessCheck: true,
  govDbCheck: false,
);

SdkConfigIdType _row(String country, String idType) => SdkConfigIdType(
      country: country,
      idType: idType,
      features: _features,
      label: idType == 'passport' ? 'Passport' : 'National ID',
      requiresDocumentCapture: true,
    );

const _jpeg = [0xFF, 0xD8, 0xFF, 0xD9];

VerificationConfig _config({
  List<String> countries = const ['ZA', 'NG'],
  Map<String, List<String>> pinned = const {},
}) =>
    VerificationConfig(
      apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      country: 'ZA',
      consentStep: false,
      countries: [
        for (final c in countries)
          WorkflowCountryOption(country: c, idTypes: pinned[c]),
      ],
      idSelectionLayout: IdSelectionLayout.separate,
    );

VerificationState _state({
  List<SdkConfigIdType>? rows,
  String idType = 'passport',
}) =>
    VerificationState(
      selectedCountry: 'ZA',
      selectedIdType: resolveIdTypeDefinition('ZA', idType),
      serverConfig: ServerSdkConfig(
        status: ServerConfigStatus.ready,
        idTypes: rows ??
            [_row('ZA', 'passport'), _row('NG', 'passport'), _row('NG', 'nin')],
      ),
    );

Widget _host(Widget child) => MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    );

void main() {
  group('the answer', () {
    test('issuingCountry is read, upper-cased; anything else is null', () {
      expect(
          DocumentCaptureCheckResult.fromJson(
                  {'side': 'front', 'country': false, 'issuingCountry': 'ng'})
              .issuingCountry,
          'NG');
      for (final bad in [null, 'NGA', 3, '', 'N1']) {
        expect(
            DocumentCaptureCheckResult.fromJson(
                {'side': 'front', 'country': false, 'issuingCountry': bad})
                .issuingCountry,
            isNull,
            reason: '$bad');
      }
    });

    test('a side re-attributed keeps the country it names', () {
      const r = DocumentCaptureCheckResult(
          side: 'front', country: false, issuingCountry: 'NG');
      expect(r.forSide('back').issuingCountry, 'NG');
      expect(r.forSide('back').side, 'back');
    });

    test('the detected country comes from an answer that said "another one"',
        () {
      expect(
          detectedIssuingCountry(const [
            null,
            DocumentCaptureCheckResult(side: 'front', country: true),
            DocumentCaptureCheckResult(
                side: 'back', country: false, issuingCountry: 'NG'),
          ]),
          'NG');
      expect(
          detectedIssuingCountry(const [
            DocumentCaptureCheckResult(side: 'front', country: false),
          ]),
          isNull);
    });
  });

  group('when the switch is offered', () {
    test('the same ID in a country the flow offers', () {
      final target =
          documentCountrySwitchTarget(_config(), _state(), 'NG');
      expect(target?.key, 'passport');
    });

    test('not for a country the flow does not offer', () {
      expect(
          documentCountrySwitchTarget(
              _config(countries: ['ZA', 'KE']), _state(), 'NG'),
          isNull);
    });

    test('not when that country does not offer the same ID', () {
      expect(
          documentCountrySwitchTarget(
              _config(), _state(rows: [_row('ZA', 'passport'), _row('NG', 'nin')]), 'NG'),
          isNull);
      // The workflow pins the IDs it takes in Nigeria, and not passports.
      expect(
          documentCountrySwitchTarget(
              _config(pinned: {'NG': ['nin']}), _state(), 'NG'),
          isNull);
    });

    test('not when the country is locked, unknown or already picked', () {
      expect(
          documentCountrySwitchTarget(_config(countries: ['ZA']), _state(), 'NG'),
          isNull);
      expect(documentCountrySwitchTarget(_config(), _state(), null), isNull);
      expect(documentCountrySwitchTarget(_config(), _state(), 'ZA'), isNull);
    });
  });

  group('switching keeps the capture', () {
    (ProviderContainer, VerificationNotifier) container() {
      final c = ProviderContainer(overrides: [
        verificationConfigProvider.overrideWithValue(_config()),
        preloadedServerConfigProvider.overrideWithValue(_state().serverConfig),
      ]);
      final n = c.read(kYCNotifierProvider.notifier);
      n.setCountry('ZA');
      n.setIdType(resolveIdTypeDefinition('ZA', 'passport'));
      n.setDocumentMediaId('med_front', side: 'front');
      return (c, n);
    }

    test('Switch to Nigeria: the country changes, the photos stay', () {
      final (c, n) = container();
      addTearDown(c.dispose);
      n.switchDocumentCountry('ng', resolveIdTypeDefinition('NG', 'passport'));

      final s = c.read(kYCNotifierProvider);
      expect(s.selectedCountry, 'NG');
      expect(s.selectedIdType?.key, 'passport');
      expect(s.mediaIds.documentFront, 'med_front');
      expect(s.documentScanPhase, 'complete');
    });

    DocumentCountryHint hint() => DocumentCountryHint(
          country: 'NG',
          idType: resolveIdTypeDefinition('NG', 'passport'),
          preview: DocumentCapturePreview(
              idType: 'passport', front: Uint8List.fromList(_jpeg)),
        );

    test('Choose another country, then Nigeria: the review comes back', () {
      final (c, n) = container();
      addTearDown(c.dispose);
      n.offerDocumentCountry(hint());
      n.setCountry('NG');

      final s = c.read(kYCNotifierProvider);
      expect(s.selectedCountry, 'NG');
      expect(s.selectedIdType?.key, 'passport');
      expect(s.mediaIds.documentFront, 'med_front');
      expect(documentPreviewToRestore(s), isNotNull);
      expect(s.documentCountryHint, isNull);
    });

    test('Choose another country, then any other: a fresh capture', () {
      final (c, n) = container();
      addTearDown(c.dispose);
      n.offerDocumentCountry(hint());
      n.setCountry('KE');

      final s = c.read(kYCNotifierProvider);
      expect(s.selectedIdType, isNull);
      expect(documentPreviewToRestore(s), isNull);
      expect(s.documentCountryHint, isNull);
    });
  });

  group('the card', () {
    test('its words', () {
      expect(captureDocumentNoun('passport'), 'passport');
      expect(captureDocumentNoun('drivers-license'), "driver's licence");
      expect(captureDocumentNoun('national-id'), 'ID');
      expect(
          wrongCountryTitle(doc: 'passport', picked: 'South Africa', detected: 'Nigeria'),
          'This passport is from Nigeria');
      expect(wrongCountryTitle(doc: 'passport', picked: 'South Africa'),
          "This document isn't from South Africa");
      expect(wrongCountrySubtitle('South Africa'), 'You chose South Africa.');
      expect(
          wrongCountryBody(
              doc: 'passport',
              picked: 'South Africa',
              detected: 'Nigeria',
              canSwitch: true,
              canChangeCountry: true),
          'Switch to Nigeria to continue with this passport.');
      expect(
          wrongCountryBody(
              doc: 'passport',
              picked: 'South Africa',
              detected: 'Nigeria',
              canSwitch: false,
              canChangeCountry: true),
          "Nigeria isn't offered in this verification. Use a document issued "
          'in South Africa.');
      expect(
          wrongCountryBody(
              doc: 'ID',
              picked: 'South Africa',
              canSwitch: false,
              canChangeCountry: true),
          'Use a document issued in South Africa, or choose another country.');
      expect(captureSwitchCountryLabel('Nigeria'), 'Switch to Nigeria');
      expect(captureOtherDocumentLabel(uploadOnly: false),
          'Scan another document');
      expect(captureOtherDocumentLabel(uploadOnly: true),
          'Upload another document');
      expect(kCaptureCheckChooseCountry, 'Choose another country');
    });

    WrongCountryFacts facts({String? detected = 'NG', bool canSwitch = true, bool canChange = true}) =>
        WrongCountryFacts(
          picked: 'ZA',
          detected: detected,
          doc: 'passport',
          uploadOnly: false,
          canSwitch: canSwitch,
          canChangeCountry: canChange,
        );

    testWidgets('the sheet: the flag, the comparison, Switch first and the picker last',
        (tester) async {
      WrongCountryAction? chosen;
      await tester.pumpWidget(_host(Builder(
        builder: (context) => TextButton(
          onPressed: () async => chosen = await showWrongCountrySheet(context, facts()),
          child: const Text('open'),
        ),
      )));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('This passport is from Nigeria'), findsOneWidget);
      expect(find.text('Switch to Nigeria to continue with this passport.'), findsOneWidget);
      expect(find.text(kCaptureCheckYouChose), findsOneWidget);
      expect(find.text('Your passport'), findsOneWidget);
      expect(find.text('South Africa'), findsOneWidget);
      expect(find.text('Nigeria'), findsOneWidget);
      UiButton button(String label) =>
          tester.widget<UiButton>(find.widgetWithText(UiButton, label));
      expect(button('Switch to Nigeria').variant, UiButtonVariant.primary);
      expect(button('Scan another document').variant, UiButtonVariant.outline);
      expect(button(kCaptureCheckChooseCountry).variant, UiButtonVariant.ghost);

      await tester.tap(find.widgetWithText(UiButton, 'Switch to Nigeria'));
      await tester.pumpAndSettle();
      expect(chosen, WrongCountryAction.switchCountry);
    });

    testWidgets('no switch: another document leads, then the picker', (tester) async {
      await tester.pumpWidget(_host(WrongCountrySheet(facts: facts(canSwitch: false))));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(UiButton, 'Switch to Nigeria'), findsNothing);
      expect(
          find.text("Nigeria isn't offered in this verification. Use a "
              'document issued in South Africa.'),
          findsOneWidget);
      expect(
          tester.widget<UiButton>(find.widgetWithText(UiButton, 'Scan another document')).variant,
          UiButtonVariant.primary);
    });

    testWidgets('an unnamed country: no comparison, the picked one named instead', (tester) async {
      await tester.pumpWidget(_host(WrongCountrySheet(facts: facts(detected: null))));
      await tester.pumpAndSettle();

      expect(find.text("This document isn't from South Africa"), findsOneWidget);
      expect(find.text(kCaptureCheckYouChose), findsNothing);
    });

    testWidgets('put away, the reminder opens it again', (tester) async {
      var opened = 0;
      await tester.pumpWidget(_host(WrongCountryReminder(facts: facts(), onSeeOptions: () => opened++)));
      await tester.pumpAndSettle();

      expect(find.text('This passport is from Nigeria'), findsOneWidget);
      await tester.tap(find.widgetWithText(UiButton, kCaptureCheckSeeOptions));
      expect(opened, 1);
    });
  });
}
