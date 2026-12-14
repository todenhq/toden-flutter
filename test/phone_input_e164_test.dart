import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/widgets/phone_number_input.dart';

// REL-01 at the field: what the person types, with or without the national
// trunk 0, is emitted as E.164 without it, and the field shows the grouping
// without it. The parser's national format gained the 0 in 9.1, and the field
// used to build its E.164 from the digits on screen.

Widget _host(Widget child) => MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(body: SizedBox(width: 390, child: child)),
    );

void main() {
  for (final (iso, typed, shown, e164) in const [
    ('NG', '8031234567', '803 123 4567', '+2348031234567'),
    ('NG', '08031234567', '803 123 4567', '+2348031234567'),
    ('GB', '7400123456', '7400 123456', '+447400123456'),
    ('GB', '07400123456', '7400 123456', '+447400123456'),
  ]) {
    testWidgets('$iso "$typed" is emitted as $e164', (tester) async {
      final emitted = <(String, bool)>[];
      await tester.pumpWidget(_host(PhoneNumberInput(
        defaultCountry: iso,
        autofocus: false,
        onChanged: (value, valid) => emitted.add((value, valid)),
      )));
      await tester.enterText(find.byType(TextField), typed);
      await tester.pump();
      expect(emitted.last, (e164, true));
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          shown);
    });
  }
}
