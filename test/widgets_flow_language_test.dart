import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'helpers/language_packs.dart';
import 'package:toden_flutter/src/i18n/text_scope.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/widgets/country_option_tile.dart';
import 'package:toden_flutter/src/widgets/country_region_picker.dart';
import 'package:toden_flutter/src/widgets/key_people_await_row.dart';
import 'package:toden_flutter/src/widgets/otp_input.dart';

// The shared widgets in another language: country names in the flow's
// language (found by their English name too), the code boxes kept left to
// right in a right-to-left flow, and the English unchanged without one.

Widget _inFlow(String? language, Widget child) => ProviderScope(
      overrides: [
        verificationConfigProvider.overrideWithValue(VerificationConfig(
          apiKey: 'pk_test_stub',
          country: 'NG',
          language: language,
        )),
      ],
      child: Consumer(
        builder: (context, ref, _) => MaterialApp(
          home: inFlowDirection(
            ref.read(verificationConfigProvider),
            Scaffold(body: SizedBox(height: 600, child: child)),
          ),
        ),
      ),
    );

void main() {
  const codes = ['NG', 'GH', 'FR'];

  testWidgets('an Arabic flow names the countries in Arabic, right to left',
      (tester) async {
    holdTestPack('ar', regions: const {'NG': 'نيجيريا'});
    await tester.pumpWidget(_inFlow(
      'ar',
      CountryRegionPicker(codes: codes, selected: null, onSelect: (_) {}),
    ));
    await tester.pump();

    const nigeria = 'نيجيريا';
    expect(find.text(nigeria), findsOneWidget);
    expect(find.text('Nigeria'), findsNothing);
    expect(
      Directionality.of(tester.element(find.byType(CountryRegionPicker))),
      TextDirection.rtl,
    );

    // Typed in English, the country is still found.
    await tester.enterText(find.byType(TextField), 'Nigeria');
    await tester.pump();
    expect(find.byType(CountryOptionTile), findsOneWidget);
    expect(find.text(nigeria), findsOneWidget);
  });

  testWidgets('an English flow keeps the English names', (tester) async {
    await tester.pumpWidget(_inFlow(
      null,
      CountryRegionPicker(codes: codes, selected: null, onSelect: (_) {}),
    ));
    await tester.pump();

    expect(find.text('Nigeria'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.byType(CountryRegionPicker))),
      TextDirection.ltr,
    );
  });

  testWidgets('the code boxes read left to right in a right-to-left flow',
      (tester) async {
    await tester.pumpWidget(_inFlow(
      'ar',
      OtpInput(
        length: 6,
        style: OtpInputStyle.segmented,
        onCompleted: (_) {},
      ),
    ));
    await tester.pump();

    final boxes = find.descendant(
      of: find.byType(OtpInput),
      matching: find.byType(Row),
    );
    expect(
      Directionality.of(tester.element(boxes.first)),
      TextDirection.ltr,
    );
  });

  test('status pills and roles read from the catalogue, English by default',
      () {
    expect(pillLabel('failed', false), 'CHECK FAILED');
    expect(pillLabel('pending', true), 'KYB PENDING');
    expect(roleLabel('authorized_representative'), 'Authorised representative');
    expect(roleLabel('someone_else'), 'Key person');
  });
}
