import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/document_card_geometry.dart';
import 'package:toden_flutter/src/config/supporting_documents.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/screens/supporting_document_card.dart';
import 'package:toden_flutter/src/widgets/document_card.dart';
import 'package:toden_flutter/src/widgets/uploaded_document_card.dart';
import 'package:toden_flutter/src/widgets/uploaded_document_page.dart';

// ─── The uploaded document, as proof of address and React Native show it ─────
//
// User, 2026-12-12: "the preview should look like the preview from POA" (one
// card, widgets/uploaded_document_card, for proof of address, the supporting
// and the company documents) and "RN has this document cut borders on it, add
// it to react and flutter" (the selfie's ring round the page's photo, at React
// Native's size for an 88 point tile). The ring numbers are read against React
// Native's own file so they cannot drift. The web SDK's
// lib/uploaded-page-ring.test.ts pins the same.

final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

Widget _host(Widget child) => ProviderScope(
      child: MaterialApp(
        theme: ThemeData(extensions: const [UiColorScheme.light]),
        home: Scaffold(
            body: SizedBox(width: 390, height: 800, child: Center(child: child))),
      ),
    );

/// React Native's document tile source. The public mirror (todenhq/toden-flutter) carries this package alone, so the
/// tests that compare against it skip there (cross_package_guard_test.dart).
final _rnTile = File('../sdk-react-native/src/lib/documentTile.ts');
final _rnPresent = _rnTile.existsSync();
const _needsMonorepo = 'needs the monorepo: the React Native SDK is not here';

/// React Native's ring constant [name], as written in its lib/documentTile.ts.
CardRingSpec _rnRing(String name) {
  final rn = _rnTile.readAsStringSync();
  final m = RegExp('export const $name: TileRing = \\{ line: ([\\d.]+), gap: ([\\d.]+), partGap: ([\\d.]+) \\};')
      .firstMatch(rn);
  expect(m, isNotNull, reason: '$name in React Native');
  return CardRingSpec(
      line: double.parse(m!.group(1)!),
      gap: double.parse(m.group(2)!),
      partGap: double.parse(m.group(3)!));
}

Finder _ringPaint() => find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is DocumentCardRingPainter);

void main() {
  test("the small and thumbnail rings are React Native's", () {
    for (final (name, ring) in [('SMALL_RING', kSmallRing), ('THUMB_RING', kThumbRing)]) {
      final rn = _rnRing(name);
      expect([ring.line, ring.gap, ring.partGap], [rn.line, rn.gap, rn.partGap],
          reason: name);
    }
    final tile = _rnRing('TILE_RING');
    expect([kTileRing.line, kTileRing.gap], [tile.line, tile.gap]);
  }, skip: _rnPresent ? false : _needsMonorepo);

  test("the ring is chosen by width at React Native's breakpoints", () {
    final rn = _rnTile.readAsStringSync();
    expect(rn, contains('if (width < 72) return THUMB_RING;'));
    expect(rn, contains('if (width < 160) return SMALL_RING;'));
    expect(cardRingFor(48), kThumbRing);
    expect(cardRingFor(71.9), kThumbRing);
    expect(cardRingFor(72), kSmallRing);
    expect(cardRingFor(88), kSmallRing);
    expect(cardRingFor(159.9), kSmallRing);
    expect(cardRingFor(160), kTileRing);
    expect(kSmallRing.reach, 5);
  }, skip: _rnPresent ? false : _needsMonorepo);

  testWidgets(
      "the page's photo has the small ring round it, the card inside its reach, the tick on its corner",
      (tester) async {
    await tester.pumpWidget(_host(UploadedDocumentPage(
      bytes: _png,
      label: 'Identity slip',
    )));
    await tester.pump();
    final paint = _ringPaint();
    expect(paint, findsOneWidget);
    final painter =
        tester.widget<CustomPaint>(paint).painter! as DocumentCardRingPainter;
    expect(painter.ring, kSmallRing);
    expect(painter.color.a, closeTo(0.25, 0.01), reason: 'the muted ink');
    final ring = tester.getRect(paint);
    expect(ring.width, 88);
    expect(ring.height, closeTo(78 * 114 / 88 + 10, 0.5));
    final page = tester.getRect(find.byKey(const ValueKey('kyc.uploadedDocumentPage')));
    expect(ring.top, page.top);
    expect(find.byKey(const ValueKey('kyc.uploadedDocumentPage.tick')),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a PDF is the tilted page, with no ring', (tester) async {
    await tester.pumpWidget(
        _host(const UploadedDocumentPage(isPdf: true, label: 'Bank statement')));
    expect(_ringPaint(), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      "a supporting document's uploaded state is proof of address's card",
      (tester) async {
    await tester.pumpWidget(_host(SizedBox(
      width: 360,
      child: SupportingDocumentCard(
        position: 1,
        total: 1,
        label: 'Identity slip',
        description: null,
        required: true,
        reads: const [],
        fileName: 'identity-slip.jpg',
        uploading: false,
        previewBytes: _png,
        capture: SupportingDocumentCapture.upload,
        onTap: () {},
        onRemove: () {},
      ),
    )));
    await tester.pump();
    expect(find.byType(UploadedDocumentCard), findsOneWidget);
    expect(find.text('Document uploaded'), findsOneWidget);
    expect(find.text('identity-slip.jpg'), findsOneWidget);
    expect(find.text('Replace'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);
    expect(_ringPaint(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
