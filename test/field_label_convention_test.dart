import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/business_document_groups.dart';
import 'package:toden_flutter/src/config/key_people_sections.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/i18n/english_texts.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/screens/business_document_group_panel.dart';
import 'package:toden_flutter/src/screens/key_person_form.dart';
import 'package:toden_flutter/src/screens/questionnaire_screen.dart';
import 'package:toden_flutter/src/screens/supporting_document_card.dart';
import 'package:toden_flutter/src/widgets/ui_field.dart';

// ─── One label convention on every input ─────────────────────────────────────
//
// User decision 2026-12-11, after the business details form: a required field
// has a plain label (no asterisk, no "(required)"), "Required" is only spoken;
// an optional field carries the "Optional" pill (UiOptionalTag), 10px above
// its field. Never "(optional)" in the label's words. The business details
// form itself is pinned by business_details_form_test.dart and the address
// fields by address_detail_fields_test.dart.

Future<void> _pump(WidgetTester tester, Widget child,
    {QuestionnaireConfig? questionnaire}) async {
  final container = ProviderContainer(overrides: [
    verificationConfigProvider.overrideWithValue(VerificationConfig(
      apiKey: 'pk_test_stub',
      country: 'NG',
      consentStep: false,
      questionnaire: questionnaire,
    )),
    kYCNotifierProvider.overrideWith(VerificationNotifier.new),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  ));
  await tester.pump();
}

Widget _keyPersonForm(KeyPersonEntry entry,
    {required KeyPeopleSection section,
    Set<KeyPersonRole> emailRequiredFor = const {}}) {
  TextEditingController c(String text) => TextEditingController(text: text);
  return KeyPersonForm(
    entry: entry,
    section: section,
    nameCtrl: c(entry.name),
    titleCtrl: c(entry.title),
    emailCtrl: c(entry.email),
    pctCtrl: c(entry.ownershipPct),
    registrationCtrl: c(entry.registrationNumber),
    emailRequiredFor: emailRequiredFor,
    onChange: (_) {},
  );
}

/// The pill beside the label that starts with [label] (a label may carry a
/// quieter aside after it).
Finder _pillBeside(String label) => find.descendant(
      of: find.ancestor(
          of: find.textContaining(RegExp('^${RegExp.escape(label)}'),
              findRichText: true),
          matching: find.byType(UiFieldLabel)),
      matching: find.byType(UiOptionalTag),
    );

void _expectNoMarks() {
  expect(find.textContaining('*', findRichText: true), findsNothing);
  expect(find.textContaining('(optional', findRichText: true), findsNothing);
  expect(find.textContaining('(required', findRichText: true), findsNothing);
}

void main() {
  group('the key person form', () {
    testWidgets(
        'a person: plain labels on the required name and email, the pill on '
        'the optional title, stake and country', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        _keyPersonForm(
          const KeyPersonEntry(role: KeyPersonRole.director),
          section: KeyPeopleSection.ubos,
          emailRequiredFor: const {KeyPersonRole.director},
        ),
      );
      _expectNoMarks();
      expect(find.byType(UiOptionalTag), findsNWidgets(3));
      expect(_pillBeside('Position or title'), findsOneWidget);
      expect(_pillBeside('Ownership %'), findsOneWidget);
      expect(_pillBeside('Country'), findsOneWidget);
      expect(_pillBeside('Full name'), findsNothing);
      expect(_pillBeside('Email'), findsNothing);
      // Required is spoken, not drawn.
      expect(find.bySemanticsLabel(RegExp(r'^Full name, Required')),
          findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Email, Required')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Position or title, Optional')),
          findsOneWidget);
      semantics.dispose();
    });

    testWidgets('an optional email carries the pill and keeps why it is asked',
        (tester) async {
      await _pump(
        tester,
        _keyPersonForm(
          const KeyPersonEntry(role: KeyPersonRole.director),
          section: KeyPeopleSection.ubos,
        ),
      );
      _expectNoMarks();
      expect(_pillBeside('Email'), findsOneWidget);
      expect(find.text('Used to send their verification link.'), findsOneWidget);
    });

    testWidgets('a company: the pill on every optional field and the owners',
        (tester) async {
      await _pump(
        tester,
        _keyPersonForm(
          const KeyPersonEntry(
              role: KeyPersonRole.shareholder,
              isCorporate: true,
              name: 'Acme Holdings Ltd'),
          section: KeyPeopleSection.shareholders,
        ),
      );
      _expectNoMarks();
      expect(_pillBeside('Company name'), findsNothing);
      expect(_pillBeside('Ownership %'), findsOneWidget);
      expect(_pillBeside('Registration number'), findsOneWidget);
      expect(_pillBeside('Country'), findsOneWidget);
      expect(_pillBeside('Who owns Acme Holdings Ltd?'), findsOneWidget);
      expect(_pillBeside('Email'), findsOneWidget);
    });

    testWidgets('an optional label sits 10px above its field', (tester) async {
      await _pump(
        tester,
        _keyPersonForm(
          const KeyPersonEntry(role: KeyPersonRole.director),
          section: KeyPeopleSection.ubos,
        ),
      );
      final label = find.ancestor(
          of: find.text('Position or title'),
          matching: find.byType(UiFieldLabel));
      final field = find.descendant(
          of: find.ancestor(of: label, matching: find.byType(UiInput)),
          matching: find.byType(TextField));
      expect(tester.getTopLeft(field).dy - tester.getBottomLeft(label).dy,
          kFieldLabelGap);
    });
  });

  testWidgets('the questionnaire: plain when required, the pill when not',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      const QuestionnaireScreen(),
      questionnaire: const QuestionnaireConfig(fields: [
        QuestionnaireField(
          key: 'occupation',
          label: 'What is your occupation?',
          type: QuestionnaireFieldType.text,
          required: true,
        ),
        QuestionnaireField(
          key: 'referral',
          label: 'How did you hear about us?',
          type: QuestionnaireFieldType.text,
        ),
      ]),
    );
    _expectNoMarks();
    expect(find.byType(UiOptionalTag), findsOneWidget);
    expect(_pillBeside('How did you hear about us?'), findsOneWidget);
    expect(_pillBeside('What is your occupation?'), findsNothing);
    expect(
        find.bySemanticsLabel(RegExp(r'^What is your occupation\?, Required')),
        findsOneWidget);
    semantics.dispose();
    // Lets the flow's server-config request (a zero timer) finish.
    await tester.pumpAndSettle();
  });

  group('the document cards (as on web and RN)', () {
    Widget card(bool required) => SupportingDocumentCard(
          position: 1,
          total: 2,
          label: 'Board resolution',
          description: null,
          required: required,
          reads: const [],
          fileName: null,
          uploading: false,
        );

    testWidgets('a required supporting document shows no badge',
        (tester) async {
      await _pump(tester, card(true));
      expect(find.byType(UiOptionalTag), findsNothing);
      expect(find.text('Required'), findsNothing);
      expect(find.textContaining('*', findRichText: true), findsNothing);
    });

    testWidgets('an optional supporting document carries the pill',
        (tester) async {
      await _pump(tester, card(false));
      expect(
          find.descendant(
              of: find.byType(UiOptionalTag), matching: find.text('Optional')),
          findsOneWidget);
    });

    Widget panel(bool required) => BusinessDocumentGroupPanel(
          group: BusinessDocumentGroup(
            key: 'tax',
            title: 'Tax registration',
            types: const [
              BusinessDocumentGroupType(key: 'tin', label: 'Tax certificate'),
            ],
            required: required,
          ),
          index: 0,
          total: 2,
          uploaded: null,
          uploading: false,
          error: null,
          previewBytes: null,
          isPdf: false,
          onChoose: () {},
          onRemove: () {},
        );

    testWidgets('a KYB document group: plain when required, the pill when not',
        (tester) async {
      await _pump(tester, panel(true));
      expect(find.byType(UiOptionalTag), findsNothing);
      expect(find.text('Required'), findsNothing);

      await _pump(tester, panel(false));
      expect(
          find.descendant(
              of: find.byType(UiOptionalTag), matching: find.text('Optional')),
          findsOneWidget);
    });
  });

  test('no English text marks a field with an asterisk or "(optional)"', () {
    for (final e in kEnglishTexts.entries) {
      expect(e.value, isNot(contains('*')), reason: e.key);
      expect(e.value.toLowerCase(), isNot(contains('(optional')),
          reason: e.key);
    }
  });
}
