import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/business.dart';
import 'package:toden_flutter/src/config/business_details_validity.dart';
import 'package:toden_flutter/src/config/business_register_gap.dart';
import 'package:toden_flutter/src/config/registration_hint.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/screens/business_company_date_field.dart';
import 'package:toden_flutter/src/screens/business_company_info_fields.dart';
import 'package:toden_flutter/src/screens/business_details_parts.dart';
import 'package:toden_flutter/src/screens/business_number_fields.dart';
import 'package:toden_flutter/src/widgets/icons/icons.dart';
import 'package:toden_flutter/src/widgets/ui_field.dart';

// ─── The full details form: labels, the field look, the note and the date ───
//
// One label convention on the whole business details step (user decision
// 2026-12-10): no asterisk anywhere; a required field has a plain label, an
// optional one an "Optional" pill beside it. Each field is the bordered box
// with no decorative icon (widgets/ui_field.dart), and a format error waits until
// the person leaves the field, unless the value was there already. The
// "checked against the registry record" line
// is hidden when nothing came from a register, and a date of incorporation
// after today cannot be picked and holds Continue. The same
// cases run in the web (lib/business-details-form.test.tsx) and RN
// (__tests__/businessDetailsForm.test.ts) SDKs.

const _note = 'We verify these details against the official registry record.';

Future<void> _pump(WidgetTester tester, Widget child) =>
    tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: ThemeData(extensions: const [UiColorScheme.light]),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ));

Widget _numberFields(bool requireName) => BusinessNumberFields(
      productDef: businessProduct('company'),
      regHint: const RegistrationHint(placeholder: ''),
      numberValid: true,
      formatOk: true,
      showName: true,
      requireName: requireName,
      regCtrl: TextEditingController(text: '123456'),
      nameCtrl: TextEditingController(),
      onChanged: (_, __) {},
    );

final Map<CompanyInfoField, CompanyInfoMode> _onlyAddress = {
  for (final f in CompanyInfoField.values)
    f: f == CompanyInfoField.address
        ? CompanyInfoMode.required
        : CompanyInfoMode.off,
};

Widget _companyInfo({bool showRegisterNote = true}) =>
    BusinessCompanyInfoFields(
      modes: _onlyAddress,
      controllers: {
        for (final f in CompanyInfoField.values) f: TextEditingController(),
      },
      country: 'SC',
      phoneValue: '',
      showRegisterNote: showRegisterNote,
      onChanged: (_, __) {},
    );

Finder _label(String text) => find.text(text, findRichText: true);

/// The "Optional" pill beside a label.
Finder _pill(String text) => find.descendant(
    of: find.byType(UiOptionalTag), matching: find.text(text));

/// The border colour of the field's box around [of].
Color _boxEdge(WidgetTester tester, Finder of) => (tester
        .widgetList<Container>(find.descendant(
            of: find.ancestor(of: of, matching: find.byType(UiField)).first,
            matching: find.byType(Container)))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .firstWhere((d) => d.border != null)
        .border! as Border)
    .top
    .color;

/// The company email field, rebuilt on every edit as the details screen does.
Widget _emailField(TextEditingController ctrl) => StatefulBuilder(
      builder: (context, setState) => BusinessCompanyInfoFields(
        modes: {
          for (final f in CompanyInfoField.values)
            f: f == CompanyInfoField.email
                ? CompanyInfoMode.required
                : CompanyInfoMode.off,
        },
        controllers: {
          for (final f in CompanyInfoField.values)
            f: f == CompanyInfoField.email ? ctrl : TextEditingController(),
        },
        country: 'SC',
        phoneValue: '',
        onChanged: (_, __) => setState(() {}),
      ),
    );

const _invalidEmail = 'Enter a valid email address.';

void main() {
  final DetailsRequirements base = (
    modes: {for (final f in CompanyInfoField.values) f: CompanyInfoMode.off},
    nameRequired: false,
  );

  group('the field labels', () {
    testWidgets(
        'are plain when required, on the typed-in path and a register gap',
        (tester) async {
      for (final status in ['manual', 'register_gap']) {
        final req = detailsRequirementsForCheck(base,
            status: status,
            registerGapRequiredFields: status == 'register_gap'
                ? ['registrationName', 'address']
                : null);
        await _pump(tester, _numberFields(req.nameRequired));
        expect(_label('Registration number'), findsOneWidget);
        expect(_label('Registered business name'), findsOneWidget);
        expect(find.textContaining('*', findRichText: true), findsNothing);
      }
    });

    testWidgets('give the name the "Optional" pill when it is not required',
        (tester) async {
      final req = detailsRequirementsForCheck(base,
          status: 'found', registerGapRequiredFields: null);
      await _pump(tester, _numberFields(req.nameRequired));
      expect(_label('Registered business name'), findsOneWidget);
      expect(_pill('Optional'), findsOneWidget);
      expect(find.textContaining('(optional)'), findsNothing);
      expect(_label('Registration number'), findsOneWidget);
    });

    testWidgets(
        'are plain for a required company field, with the pill for an '
        'optional one, never an asterisk', (tester) async {
      await _pump(
        tester,
        BusinessCompanyInfoFields(
          modes: {
            ..._onlyAddress,
            CompanyInfoField.taxId: CompanyInfoMode.optional
          },
          controllers: {
            for (final f in CompanyInfoField.values) f: TextEditingController(),
          },
          country: 'SC',
          phoneValue: '',
          onChanged: (_, __) {},
        ),
      );
      expect(_label('Registered address'), findsOneWidget);
      expect(_label('Tax ID'), findsOneWidget);
      // One pill, on the optional field only.
      expect(_pill('Optional'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('company-taxId')),
              matching: find.byType(UiOptionalTag)),
          findsOneWidget);
      expect(find.textContaining('*', findRichText: true), findsNothing);
    });

    // Since 2026-12-11 the convention covers every input in the SDK, and
    // `required` on a label only speaks "Required" (it once drew the
    // asterisk), so the sweep is of every source file for the mark itself.
    test('leave no asterisk mark on any label in the SDK', () {
      final files = Directory('lib/src')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));
      expect(files, isNotEmpty);
      for (final file in files) {
        final source = file.readAsStringSync();
        expect(source, isNot(contains("' *'")), reason: file.path);
        expect(source, isNot(contains("' * '")), reason: file.path);
      }
    });
  });

  group('the "checked against the registry record" line', () {
    test('is hidden on the typed-in path and a register gap only', () {
      expect(registerRecordNoteShown('manual'), isFalse);
      expect(registerRecordNoteShown('register_gap'), isFalse);
      for (final status in [
        'found',
        'skipped',
        'unavailable',
        'limit_reached',
        'idle'
      ]) {
        expect(registerRecordNoteShown(status), isTrue, reason: status);
      }
    });

    testWidgets('shows on found, and not on manual or register_gap',
        (tester) async {
      await _pump(tester,
          _companyInfo(showRegisterNote: registerRecordNoteShown('found')));
      expect(find.text(_note), findsOneWidget);
      for (final status in ['manual', 'register_gap']) {
        await _pump(tester,
            _companyInfo(showRegisterNote: registerRecordNoteShown(status)));
        expect(find.text(_note), findsNothing, reason: status);
      }
    });

    test('follows the check on the details screen', () {
      final screen = File('lib/src/screens/business_details_screen.dart')
          .readAsStringSync();
      expect(
          screen,
          contains(
              'showRegisterNote: registerRecordNoteShown(s.businessCheck.status)'));
    });
  });

  group('a date of incorporation after today', () {
    final today = DateTime(2026, 12, 10, 23, 59);
    final modes = {
      for (final f in CompanyInfoField.values)
        f: f == CompanyInfoField.dateOfIncorporation
            ? CompanyInfoMode.required
            : CompanyInfoMode.off,
    };
    bool valid(String date) => businessDetailsValid(
          phase: 'details',
          values: {'registrationNumber': '123456', 'dateOfIncorporation': date},
          modes: modes,
          product: 'company',
          numberValid: true,
          nameRequired: false,
          showContactEmail: false,
          today: today,
        );

    test('is in the future only when it is a real day after today', () {
      expect(isFutureIsoDate('2026-12-17', today: today), isTrue);
      expect(isFutureIsoDate('2026-12-10', today: today), isFalse);
      expect(isFutureIsoDate('2020-01-01', today: today), isFalse);
      expect(isFutureIsoDate('', today: today), isFalse);
      expect(isFutureIsoDate('2026-02-31', today: today), isFalse);
      expect(isFutureIsoDate('not a date', today: today), isFalse);
    });

    test('holds Continue, while today and earlier do not', () {
      expect(valid('2026-12-17'), isFalse);
      expect(valid('2026-12-10'), isTrue);
      expect(valid('2001-05-04'), isTrue);
    });

    test('cannot be picked: the picker ends today', () {
      final field = File('lib/src/screens/business_company_date_field.dart')
          .readAsStringSync();
      expect(field, contains('lastDate: now,'));
    });

    testWidgets('shows in the error colour if already held', (tester) async {
      for (final date in ['2999-01-01', '2001-05-04']) {
        await _pump(
          tester,
          BusinessCompanyInfoFields(
            modes: modes,
            controllers: {
              for (final f in CompanyInfoField.values)
                f: TextEditingController(
                    text: f == CompanyInfoField.dateOfIncorporation ? date : ''),
            },
            country: 'SC',
            phoneValue: '',
            onChanged: (_, __) {},
          ),
        );
        expect(_boxEdge(tester, find.text(date)),
            date == '2999-01-01' ? UiColors.error : isNot(UiColors.error));
      }
      // The field draws it from the held value.
      final fields = File('lib/src/screens/business_company_info_fields.dart')
          .readAsStringSync();
      expect(fields, contains('isFutureIsoDate(ctrl.text),'));
    });
  });

  group('the field look', () {
    testWidgets(
        'has no decorative icon at the start of any box, while the date keeps '
        'its calendar', (tester) async {
      // The icon only repeated the label, and other forms have none (user
      // decision 2026-12-11). Glyphs that show what a control does stay.
      await _pump(
        tester,
        Column(children: [
          _numberFields(false),
          BusinessContactEmailField(
            controller: TextEditingController(),
            valid: true,
            onChanged: (_) {},
          ),
          BusinessCompanyInfoFields(
            // The company type asks the API for the country's types, so it
            // is left out here; it has no icon to pass (UiField takes none).
            modes: {
              for (final f in CompanyInfoField.values)
                f: f == CompanyInfoField.companyType
                    ? CompanyInfoMode.off
                    : CompanyInfoMode.optional,
            },
            controllers: {
              for (final f in CompanyInfoField.values)
                f: TextEditingController(),
            },
            country: 'SC',
            phoneValue: '',
            onChanged: (_, __) {},
          ),
        ]),
      );
      final fields = find.byType(UiField);
      expect(fields, findsNWidgets(2 + 1 + CompanyInfoField.values.length - 1));
      // The box has nowhere to put one.
      expect(File('lib/src/widgets/ui_field.dart').readAsStringSync(),
          isNot(contains('widget.icon')));
      final dateField = find
          .ancestor(
              of: find.byType(BusinessDateField), matching: find.byType(UiField))
          .first;
      final decorative = [
        UiIcons.stamp,
        UiIcons.building2,
        UiIcons.usersRound,
        UiIcons.mapPinned,
        UiIcons.mapPinHouse,
        UiIcons.mail,
        UiIcons.smartphone,
        UiIcons.globe,
        UiIcons.receiptText,
        UiIcons.fileText,
        UiIcons.landmark,
        UiIcons.penLine,
      ];
      for (final field in tester.elementList(fields)) {
        final glyphs = tester.widgetList<UiIcon>(find.descendant(
            of: find.byElementPredicate((e) => identical(e, field)),
            matching: find.byType(UiIcon)));
        for (final glyph in glyphs) {
          expect(decorative.any((d) => identical(d, glyph.icon)), isFalse);
          // Nothing in the brand colour at the box's start.
          expect(glyph.color, isNot(UiColorScheme.light.primary));
        }
      }
      // The date field's own calendar is drawn inside the box again.
      final calendar = tester.widget<UiIcon>(find.descendant(
          of: dateField,
          matching: find.byWidgetPredicate(
              (w) => w is UiIcon && identical(w.icon, UiIcons.calendar))));
      expect(calendar.size, 18);
      expect(calendar.color, UiColorScheme.light.textSecondary);
      // And only there: no other box carries a calendar.
      expect(
          find.byWidgetPredicate(
              (w) => w is UiIcon && identical(w.icon, UiIcons.calendar)),
          findsOneWidget);
    });

    testWidgets('the pill is small, on the soft surface, with a hairline edge',
        (tester) async {
      await _pump(tester, _numberFields(false));
      final pill = tester.widget<Container>(find.descendant(
          of: find.byType(UiOptionalTag), matching: find.byType(Container)));
      final box = pill.decoration! as BoxDecoration;
      expect(box.color, UiColorScheme.light.backgroundSecondary);
      expect((box.border! as Border).top.color, UiColorScheme.light.border);
      final text = tester.widget<Text>(_pill('Optional'));
      expect(text.style!.fontSize, 11);
      expect(text.style!.fontWeight, FontWeight.w500);
    });

    testWidgets('holds a format error until the person leaves the field',
        (tester) async {
      final ctrl = TextEditingController();
      await _pump(tester, _emailField(ctrl));
      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'admin@');
      await tester.pump();
      // Still typing: no error, and the box keeps its own edge.
      expect(find.text(_invalidEmail), findsNothing);
      expect(_boxEdge(tester, find.byType(TextField)), isNot(UiColors.error));

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      expect(find.text(_invalidEmail), findsOneWidget);
      expect(_boxEdge(tester, find.byType(TextField)), UiColors.error);
      // With the alert icon beside it, so it does not rest on colour alone.
      expect(
          find.byWidgetPredicate(
              (w) => w is UiIcon && identical(w.icon, UiIcons.circleAlert)),
          findsOneWidget);

      // From then on it follows every edit: a fix clears it at once.
      await tester.enterText(find.byType(TextField), 'admin@company.com');
      await tester.pump();
      expect(find.text(_invalidEmail), findsNothing);
    });

    testWidgets('judges a prefilled value at once', (tester) async {
      await _pump(
          tester, _emailField(TextEditingController(text: 'not-an-email')));
      expect(find.text(_invalidEmail), findsOneWidget);
    });

    testWidgets('names the control with its label and whether it is required',
        (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        BusinessContactEmailField(
          controller: TextEditingController(),
          valid: true,
          onChanged: (_) {},
        ),
      );
      expect(find.bySemanticsLabel(RegExp(r'^Contact email.*, Optional')),
          findsOneWidget);
      await _pump(tester, _numberFields(true));
      expect(find.bySemanticsLabel(RegExp(r'^Registration number, Required')),
          findsOneWidget);
      handle.dispose();
    });

    test('offers the keyboard\'s autofill for what it knows about the company',
        () {
      expect(companyInfoAutofill(CompanyInfoField.address),
          [AutofillHints.fullStreetAddress]);
      expect(companyInfoAutofill(CompanyInfoField.email), [AutofillHints.email]);
      expect(companyInfoAutofill(CompanyInfoField.website), [AutofillHints.url]);
      expect(companyInfoAutofill(CompanyInfoField.taxId), isNull);
      expect(
          File('lib/src/screens/business_number_fields.dart').readAsStringSync(),
          contains('AutofillHints.organizationName'));
    });

    test('the step\'s Optional text is the web SDK\'s key and words', () {
      expect(
          File('lib/src/i18n/defaults_screens.dart').readAsStringSync(),
          contains("'business.optional': 'Optional',"));
    });
  });
}
