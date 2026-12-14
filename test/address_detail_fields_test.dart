import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/address_field_modes.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/screens/address/address_area_fields.dart';
import 'package:toden_flutter/src/screens/address/address_detail_fields.dart';
import 'package:toden_flutter/src/widgets/ui_field.dart';

// ─── The edit-details fields honour their workflow modes ─────────────────────
//
// A required field has a plain label (never an asterisk) and an optional one
// the "Optional" pill, an off field is not rendered, and the area section
// disappears whole when nothing in it is offered. The rule
// itself is pinned by address_field_modes_test.dart (shared vectors); this
// is the widget half.

Widget _host(Widget child) => MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

TextEditingController _controller(WidgetTester tester) {
  final c = TextEditingController();
  addTearDown(c.dispose);
  return c;
}

Map<String, AddressFieldMode> _modes(Map<String, AddressFieldMode> over) => {
      for (final key in kAddressFieldKeys) key: over[key] ?? AddressFieldMode.optional,
    };

void main() {
  group('AddressEditField', () {
    testWidgets('a required field has a plain label and says Required',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(AddressEditField(
        label: 'City',
        maxLength: 80,
        required: true,
        controller: _controller(tester),
        onChanged: (_) {},
      )));
      expect(find.text('City'), findsOneWidget);
      expect(find.textContaining('*', findRichText: true), findsNothing);
      expect(find.byType(UiOptionalTag), findsNothing);
      expect(find.bySemanticsLabel(RegExp(r'^City, Required')), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('an optional field carries the Optional pill', (tester) async {
      await tester.pumpWidget(_host(AddressEditField(
        label: 'City',
        maxLength: 80,
        controller: _controller(tester),
        onChanged: (_) {},
      )));
      expect(find.text('City'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(UiOptionalTag), matching: find.text('Optional')),
          findsOneWidget);
      expect(find.textContaining('*', findRichText: true), findsNothing);
    });
  });

  group('AddressAreaFields', () {
    testWidgets('renders nothing when every area field is off', (tester) async {
      await tester.pumpWidget(_host(AddressAreaFields(
        modes: _modes({
          'neighbourhood': AddressFieldMode.off,
          'city': AddressFieldMode.off,
          'state': AddressFieldMode.off,
          'postcode': AddressFieldMode.off,
        }),
        neighbourhood: _controller(tester),
        city: _controller(tester),
        state: _controller(tester),
        postcode: _controller(tester),
        country: 'NG',
        onChanged: (_) {},
      )));
      expect(find.byType(AddressEditField), findsNothing);
      expect(find.text('Area and region'), findsNothing);
      expect(find.text('Country'), findsNothing);
    });

    testWidgets('hides only the fields that are off; only the optional ones '
        'carry the pill',
        (tester) async {
      await tester.pumpWidget(_host(AddressAreaFields(
        modes: _modes({
          'city': AddressFieldMode.required,
          'state': AddressFieldMode.off,
        }),
        neighbourhood: _controller(tester),
        city: _controller(tester),
        state: _controller(tester),
        postcode: _controller(tester),
        country: 'NG',
        onChanged: (_) {},
      )));
      expect(find.text('Area and region'), findsOneWidget);
      expect(find.text('Neighbourhood'), findsOneWidget);
      expect(find.text('City'), findsOneWidget);
      expect(find.text('State'), findsNothing);
      expect(find.text('Area code'), findsOneWidget);
      expect(find.text('Country'), findsOneWidget);
      // Neighbourhood and area code are optional; the required city is plain.
      expect(find.byType(UiOptionalTag), findsNWidgets(2));
      expect(find.textContaining('*', findRichText: true), findsNothing);
    });
  });
}
