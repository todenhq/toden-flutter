import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/test_ids.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/i18n/translate.dart' show defaultText;
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/test_ids_picker.dart';

// ─── The tester's "Test data" picker (mirrors the web SDK's lib/test-ids) ────
//
// Beside a number-only ID field, in Sandbox and Development only, when the
// server lists test IDs for the ID type. Its sheet lists the server's rows,
// and a pick fills the field, closes the sheet and gives the field focus.

const _rows = [
  SandboxTestId(number: '00000000001', outcome: 'verified', label: 'Verified', tone: TestIdTone.success),
  SandboxTestId(number: '00000000002', outcome: 'not_found', label: 'Not found', tone: TestIdTone.warning),
  SandboxTestId(number: 'A00000007', outcome: 'document_expired', label: 'Document expired', tone: TestIdTone.danger),
];

class _Server implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final body = {
      'testIds': [
        {'number': '00000000001', 'outcome': 'verified', 'label': 'Verified', 'tone': 'success'},
        {'number': 7, 'outcome': 'bad'},
      ],
    };
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Widget _host(TextEditingController controller, FocusNode focus) => MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(
        body: Column(
          children: [
            TestIdsControl(testIds: _rows, onFill: (v) => controller.text = v, focusNode: focus),
            TextField(controller: controller, focusNode: focus),
          ],
        ),
      ),
    );

void main() {
  test('offered only where the server simulates test IDs', () {
    expect(testIdsOffered('SANDBOX'), isTrue);
    expect(testIdsOffered('DEVELOPMENT'), isTrue);
    for (final environment in ['PRODUCTION', null]) {
      expect(testIdsOffered(environment), isFalse);
    }
  });

  test('the control shows only for a number-only ID with rows, never in Production', () {
    expect(testIdsControlShown(environment: 'SANDBOX', numberOnly: true, testIds: _rows), isTrue);
    expect(testIdsControlShown(environment: 'DEVELOPMENT', numberOnly: true, testIds: _rows), isTrue);
    expect(testIdsControlShown(environment: 'PRODUCTION', numberOnly: true, testIds: _rows), isFalse);
    expect(testIdsControlShown(environment: null, numberOnly: true, testIds: _rows), isFalse);
    expect(testIdsControlShown(environment: 'SANDBOX', numberOnly: false, testIds: _rows), isFalse);
    expect(testIdsControlShown(environment: 'SANDBOX', numberOnly: true, testIds: const []), isFalse);
  });

  test('a row is labelled through its outcome text, else the server label', () {
    expect(testIdLabel(_rows[1], defaultText), 'Not found');
    expect(testIdLabel(_rows[2], defaultText), 'Document expired');
    for (final key in kTestIdOutcomeKeys.values) {
      expect(defaultText(key), isNot(key));
    }
  });

  test('a pick fills, closes, then returns focus', () {
    final calls = <String>[];
    pickTestId(_rows[0],
        fill: (v) => calls.add('fill $v'), close: () => calls.add('close'), refocus: () => calls.add('refocus'));
    expect(calls, ['fill 00000000001', 'close', 'refocus']);
  });

  test('the server list is asked for the ID type and country, bad rows dropped', () async {
    final server = _Server();
    final api = VerificationApiService(baseUrl: 'http://localhost:3001', apiKey: 'pk_test_x', httpClientAdapter: server);
    final rows = await api.sandboxTestIds('NG', 'nin');
    expect(rows.map((r) => r.number), ['00000000001']);
    expect(server.requests.single.path, '/api/v1/sandbox/test-ids');
    expect(server.requests.single.queryParameters, {'country': 'NG', 'idType': 'nin'});
  });

  testWidgets('the sheet lists the server rows; a pick fills the field, closes and focuses it', (tester) async {
    tester.view.physicalSize = const Size(1500, 3000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final controller = TextEditingController();
    final focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(_host(controller, focus));

    expect(find.text('Test data'), findsOneWidget);
    expect(tester.getSize(find.byKey(kTestIdsControlKey)).height, greaterThanOrEqualTo(44));

    await tester.tap(find.byKey(kTestIdsControlKey));
    await tester.pumpAndSettle();
    expect(find.text('Test IDs'), findsOneWidget);
    expect(find.text('Pick the outcome to simulate'), findsOneWidget);
    for (final label in ['Verified', 'Not found', 'Document expired']) {
      expect(find.text(label), findsOneWidget);
    }
    for (final row in _rows) {
      expect(find.text(row.number), findsOneWidget);
    }
    expect(find.bySemanticsLabel('Not found, 00000000002'), findsOneWidget);

    await tester.tap(find.text('Not found'));
    await tester.pumpAndSettle();
    expect(controller.text, '00000000002');
    expect(find.text('Test IDs'), findsNothing);
    expect(focus.hasFocus, isTrue);
  });

  testWidgets('closing the sheet leaves the field as it was', (tester) async {
    final controller = TextEditingController(text: '123');
    final focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(_host(controller, focus));
    await tester.tap(find.byKey(kTestIdsControlKey));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.text('Test IDs'))).pop();
    await tester.pumpAndSettle();
    expect(controller.text, '123');
  });

  testWidgets('beside the label it takes no height and leaves the label its width', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final focus = FocusNode();
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(
        body: Column(children: [
          LabelWithAccessory(
            label: const Text('BVN', key: Key('label')),
            accessory: TestIdsControl(testIds: _rows, onFill: (_) {}, focusNode: focus),
          ),
        ]),
      ),
    ));
    final row = tester.getSize(find.byType(LabelWithAccessory));
    final label = tester.getSize(find.byKey(const Key('label')));
    // The row is no taller than one label line, and the label keeps the row's width less the control.
    expect(row.height, lessThan(30));
    expect(label.height, lessThan(30));
    expect(tester.getSize(find.byType(TestIdsControl)).width, lessThan(200));
    expect(tester.getTopLeft(find.byType(TestIdsControl)).dx, greaterThan(150));
  });

  test('the ID in the field is the selected row, whatever its spacing', () {
    expect(testIdSelected(_rows[1], '00000000002'), isTrue);
    expect(testIdSelected(_rows[1], '000 000 000 02'), isTrue);
    expect(testIdSelected(_rows[2], 'a0000-0007'), isTrue);
    expect(testIdSelected(_rows[1], '00000000001'), isFalse);
    expect(testIdSelected(_rows[1], ''), isFalse);
    expect(testIdSelected(_rows[1], null), isFalse);
  });

  testWidgets('the control takes the outcome\'s icon and tint for the test ID in the field', (tester) async {
    final focus = FocusNode();
    Widget host(String value) => MaterialApp(
          theme: ThemeData(extensions: const [UiColorScheme.light]),
          home: Scaffold(body: Center(child: TestIdsControl(testIds: _rows, onFill: (_) {}, focusNode: focus, value: value))),
        );
    await tester.pumpWidget(host(''));
    expect(find.text('Test data'), findsOneWidget);
    expect(find.byKey(const Key('test-id-mark')), findsNothing);
    await tester.pumpWidget(host('000 000 000 02'));
    // Still the flask and Test data, then the outcome's icon; the outcome is spoken.
    expect(find.text('Test data'), findsOneWidget);
    expect(find.text('Not found'), findsNothing);
    expect(find.byKey(const Key('test-id-mark')), findsOneWidget);
    expect(selectedTestId(_rows, '12345'), isNull);
  });
}
