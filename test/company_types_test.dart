import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/business.dart';
import 'package:toden_flutter/src/config/business_details_validity.dart';
import 'package:toden_flutter/src/config/business_register_gap.dart';
import 'package:toden_flutter/src/config/company_types.dart';
import 'package:toden_flutter/src/i18n/defaults_config.dart';

// ─── The company type picker ─────────────────────────────────────────────────
//
// Where the register country has company types, the company type is a choice
// of them (exact labels, never translated) plus "Other" with a text box. The
// same cases run in the web (lib/company-types.test.ts) and React Native
// (__tests__/companyTypes.test.ts) SDKs.

const _canada = [
  'Incorporated / Incorporée (Inc.)',
  'Limited (Ltd.)',
  'Limitée (Ltée)',
  'Corporation (Corp.)',
];

void main() {
  group('parseCompanyTypes', () {
    test('keeps strings only, trimmed, non-empty, each once', () {
      expect(parseCompanyTypes({'companyTypes': _canada}), _canada);
      expect(
        parseCompanyTypes({
          'companyTypes': [
            ' Limited (Ltd.) ',
            'Limited (Ltd.)',
            '',
            '  ',
            7,
            null,
            {},
            'SARL'
          ],
        }),
        ['Limited (Ltd.)', 'SARL'],
      );
    });

    test('is empty for anything else', () {
      for (final body in [
        null,
        'x',
        [],
        {},
        {'companyTypes': null},
        {'companyTypes': 'SARL'}
      ]) {
        expect(parseCompanyTypes(body), isEmpty, reason: '$body');
      }
    });
  });

  test('asks about the ISO-2 country, never a region', () {
    expect(companyTypesCountry('CA'), 'CA');
    expect(companyTypesCountry('ca-bc'), 'CA');
    expect(companyTypesCountry(''), '');
    expect(companyTypesCountry(null), '');
    expect(companyTypesCountry('CAN'), '');
  });

  group('loadCompanyTypes', () {
    setUp(clearCompanyTypesCache);

    test('reads each country once', () async {
      final asked = <String>[];
      Future<List<String>> fetch(String c) async {
        asked.add(c);
        return _canada;
      }

      expect(await loadCompanyTypes(fetch, 'CA'), _canada);
      expect(await loadCompanyTypes(fetch, 'CA-BC'), _canada);
      expect(asked, ['CA']);
    });

    test('answers empty on an error, and asks again next time', () async {
      var calls = 0;
      Future<List<String>> fetch(String c) async {
        calls++;
        throw Exception('offline');
      }

      expect(await loadCompanyTypes(fetch, 'CI'), isEmpty);
      expect(await loadCompanyTypes(fetch, 'CI'), isEmpty);
      expect(calls, 2);
      expect(await loadCompanyTypes(fetch, ''), isEmpty);
      expect(calls, 2);
    });

    test('does not keep an empty answer, and asks again next time', () async {
      var calls = 0;
      Future<List<String>> fetch(String c) async {
        calls++;
        return const [];
      }

      expect(await loadCompanyTypes(fetch, 'CI'), isEmpty);
      expect(await loadCompanyTypes(fetch, 'CI'), isEmpty);
      expect(calls, 2);
    });

    test('keeps a non-empty answer once an empty one is forgotten', () async {
      var calls = 0;
      Future<List<String>> fetch(String c) async {
        calls++;
        return calls == 1 ? const [] : _canada;
      }

      expect(await loadCompanyTypes(fetch, 'CA'), isEmpty);
      expect(await loadCompanyTypes(fetch, 'CA'), _canada);
      expect(await loadCompanyTypes(fetch, 'CA'), _canada);
      expect(calls, 2);
    });

    test('shares a read still in flight, empty or not', () async {
      var calls = 0;
      Future<List<String>> fetch(String c) async {
        calls++;
        return const [];
      }

      final both = await Future.wait(
          [loadCompanyTypes(fetch, 'CI'), loadCompanyTypes(fetch, 'CI')]);
      expect(both, [isEmpty, isEmpty]);
      expect(calls, 1);
    });
  });

  group('the picker rules', () {
    test('selects the listed type a value names, without case', () {
      expect(companyTypeSelection('LIMITED (LTD.)', _canada, false),
          'Limited (Ltd.)');
      expect(listedCompanyType(' limitée (ltée) ', _canada), 'Limitée (Ltée)');
    });

    test('reads an unlisted value as Other, empty as nothing', () {
      expect(
          companyTypeSelection(
              'PRIVATE COMPANY LIMITED BY SHARES', _canada, false),
          companyTypeOther);
      expect(companyTypeSelection('', _canada, false), isNull);
      expect(companyTypeSelection('Limited (Ltd.)', _canada, true),
          companyTypeOther);
    });

    test('stores exact labels; Other opens empty after a listed type', () {
      expect(companyTypeAfterPick('Limited (Ltd.)', 'Mine', _canada),
          (value: 'Limited (Ltd.)', other: false));
      expect(companyTypeAfterPick(companyTypeOther, 'Limited (Ltd.)', _canada),
          (value: '', other: true));
      expect(companyTypeAfterPick(companyTypeOther, 'Partnership', _canada),
          (value: 'Partnership', other: true));
    });

    test('has an English "Other type"', () {
      expect(
          kConfigTexts['business.companyInfo.companyType.other'], 'Other type');
    });
  });

  group('required-ness', () {
    final modes = {
      for (final f in CompanyInfoField.values) f: CompanyInfoMode.off,
      CompanyInfoField.companyType: CompanyInfoMode.optional,
    };
    final gap = detailsRequirementsForCheck(
      (modes: modes, nameRequired: false),
      status: 'register_gap',
      registerGapRequiredFields: const ['companyType'],
    );

    test(
        'is the workflow or register gap rule, Other filling it only once typed',
        () {
      expect(modes[CompanyInfoField.companyType], CompanyInfoMode.optional);
      expect(gap.modes[CompanyInfoField.companyType], CompanyInfoMode.required);
      bool filled(String v) => businessDetailsValid(
            phase: 'details',
            values: {'registrationNumber': '123456', 'companyType': v},
            modes: gap.modes,
            product: 'company',
            numberValid: true,
            nameRequired: false,
            showContactEmail: false,
          );
      expect(filled(companyTypeAfterPick('Limited (Ltd.)', '', _canada).value),
          isTrue);
      expect(
          filled(
              companyTypeAfterPick(companyTypeOther, 'Limited (Ltd.)', _canada)
                  .value),
          isFalse);
      expect(filled('Partnership'), isTrue);
    });
  });
}
