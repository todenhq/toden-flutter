import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/company_types.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show ServerConfigStatus, ServerSdkConfig;
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/toden_flutter.dart' show VerificationConfig;
import 'package:toden_flutter/src/screens/business_company_type_field.dart';
import 'package:toden_flutter/src/widgets/ui_field_input.dart';
import 'package:toden_flutter/src/widgets/ui_select.dart';

// ─── The company type picker, on screen ──────────────────────────────────────
//
// The field the rules in company_types_test.dart drive: the text box without a
// list, else a select of the country's types plus "Other" with a text box.

/// Answers the catalogue for Canada and nothing else, and records who asked.
class _Api extends VerificationApiService {
  _Api() : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

  final asked = <String>[];

  @override
  Future<SessionStartResponse> startSession({
    String? externalUserId,
    String? workflowId,
    String? deviceRef,
    Map<String, dynamic>? device,
  }) async =>
      const SessionStartResponse(sessionId: 'hs_test', resumed: false);

  @override
  Future<List<String>> businessCompanyTypes(String country) async {
    asked.add(country);
    return country == 'CA' ? _canada : const [];
  }
}

const _canada = [
  'Incorporated / Incorporée (Inc.)',
  'Limited (Ltd.)',
  'Limitée (Ltée)',
  'Corporation (Corp.)',
];

class _Host extends StatefulWidget {
  const _Host({required this.types, required this.initial});
  final List<String> types;
  final String initial;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late final controller = TextEditingController(text: widget.initial);
  String? last;

  @override
  Widget build(BuildContext context) => BusinessCompanyTypeField(
        country: 'CA',
        controller: controller,
        types: widget.types,
        onChanged: (v) => setState(() => last = v),
      );
}

Future<_HostState> _pump(WidgetTester tester, List<String> types,
    {String initial = ''}) async {
  await tester.pumpWidget(ProviderScope(
    child: MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(body: _Host(types: types, initial: initial)),
    ),
  ));
  return tester.state<_HostState>(find.byType(_Host));
}

/// Opens the select and picks [label].
Future<void> _choose(WidgetTester tester, String label) async {
  await tester.tap(find.byType(UiSelect<String>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  group('the field', () {
    testWidgets('is the text box without a list', (tester) async {
      await _pump(tester, const [], initial: 'Partnership');
      expect(find.byType(UiSelect<String>), findsNothing);
      expect(find.byType(UiFieldInput), findsOneWidget);
    });

    testWidgets('a chosen type is stored as its exact label', (tester) async {
      final host = await _pump(tester, _canada);
      expect(find.byType(UiFieldInput), findsNothing);
      await _choose(tester, 'Limitée (Ltée)');
      expect(host.controller.text, 'Limitée (Ltée)');
      expect(host.last, 'Limitée (Ltée)');
      expect(find.byType(UiFieldInput), findsNothing);
    });

    testWidgets(
        'Other opens a text box whose text is the value, and a type replaces it',
        (tester) async {
      final host = await _pump(tester, _canada);
      await _choose(tester, 'Limited (Ltd.)');
      await _choose(tester, 'Other type');
      expect(host.controller.text, '');
      expect(find.byType(UiFieldInput), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Cooperative');
      await tester.pump();
      expect(host.last, 'Cooperative');
      await _choose(tester, 'Corporation (Corp.)');
      expect(host.controller.text, 'Corporation (Corp.)');
      expect(find.byType(UiFieldInput), findsNothing);
    });

    testWidgets('an unlisted value reads as Other type with its text',
        (tester) async {
      await _pump(tester, _canada,
          initial: 'PRIVATE COMPANY LIMITED BY SHARES');
      expect(find.text('Other type'), findsOneWidget);
      expect(find.byType(UiFieldInput), findsOneWidget);
      expect(find.text('PRIVATE COMPANY LIMITED BY SHARES'), findsOneWidget);
    });

    testWidgets('a listed value, in any case, is selected', (tester) async {
      await _pump(tester, _canada, initial: 'limited (ltd.)');
      expect(
          tester.widget<UiSelect<String>>(find.byType(UiSelect<String>)).value,
          'Limited (Ltd.)');
      expect(find.byType(UiFieldInput), findsNothing);
    });
  });

  testWidgets('reads the register country\'s types through the API',
      (tester) async {
    clearCompanyTypesCache();
    final api = _Api();
    final controller = TextEditingController();
    Widget field(String country) => ProviderScope(
          overrides: [
            verificationConfigProvider
                .overrideWithValue(const VerificationConfig(
              apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
              country: 'CA',
              subjectType: 'business',
            )),
            verificationApiServiceProvider.overrideWithValue(api),
            preloadedServerConfigProvider.overrideWithValue(
              const ServerSdkConfig(status: ServerConfigStatus.ready),
            ),
          ],
          child: MaterialApp(
            theme: ThemeData(extensions: const [UiColorScheme.light]),
            home: Scaffold(
              body: BusinessCompanyTypeField(
                country: country,
                controller: controller,
                onChanged: (_) {},
              ),
            ),
          ),
        );
    await tester.pumpWidget(field('SC'));
    await tester.pumpAndSettle();
    expect(find.byType(UiSelect<String>), findsNothing);
    expect(find.byType(UiFieldInput), findsOneWidget);

    await tester.pumpWidget(field('CA'));
    await tester.pumpAndSettle();
    expect(find.byType(UiSelect<String>), findsOneWidget);
    expect(api.asked, ['SC', 'CA']);
  });
}
