import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/supporting_documents.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/screens/proof_of_address_parts.dart';
import 'package:toden_flutter/src/screens/supporting_document_card.dart';

// ─── "Take a photo" and "Upload", side by side ───────────────────────────────
//
// The open supporting document's single upload tile is now proof of address's
// two tiles (user, 2026-12-12: "divide this into 2, one side should say take a
// photo, the other one should say upload"). The web SDK's
// supporting-document-tiles.test.tsx and RN's supportingDocumentTiles.test.ts
// pin the same.

Future<List<String>> _pump(
    WidgetTester tester, SupportingDocumentCapture capture,
    {double width = 360, Widget? sampleAction}) async {
  final opened = <String>[];
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 900);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    child: MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SupportingDocumentCard(
            position: 1,
            total: 2,
            label: 'Identity slip',
            description: null,
            required: true,
            reads: const [],
            fileName: null,
            uploading: false,
            capture: capture,
            onTap: () => opened.add('sheet'),
            onTakePhoto: () => opened.add('camera'),
            onUpload: () => opened.add('upload'),
            onSign: (_) => opened.add('signed'),
            sampleAction: sampleAction,
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
  return opened;
}

void main() {
  test('which tiles a document gets', () {
    expect(supportingTileCapture(SupportingDocumentCapture.upload),
        PoaCapture.both);
    expect(supportingTileCapture(SupportingDocumentCapture.drawOrUpload),
        PoaCapture.both);
    expect(supportingTileCapture(SupportingDocumentCapture.camera),
        PoaCapture.camera);
    expect(supportingTileCapture(SupportingDocumentCapture.file),
        PoaCapture.file);
  });

  testWidgets(
      'both tiles, side by side on a narrow phone, each opening its own way in',
      (tester) async {
    final opened = await _pump(tester, SupportingDocumentCapture.upload);
    expect(find.byType(PoaUploadActions), findsOneWidget);
    final photo = find.text('Take a photo');
    final upload = find.text('Upload a file');
    expect(photo, findsOneWidget);
    expect(upload, findsOneWidget);
    // Side by side: one row, the photo first.
    expect(tester.getCenter(photo).dy, closeTo(tester.getCenter(upload).dy, 1));
    expect(tester.getCenter(photo).dx, lessThan(tester.getCenter(upload).dx));
    // Room to tap: each tile at least 44pt each way.
    for (final tile in [photo, upload]) {
      final box = tester.getRect(find
          .ancestor(of: tile, matching: find.byType(GestureDetector))
          .first);
      expect(box.width, greaterThanOrEqualTo(44));
      expect(box.height, greaterThanOrEqualTo(44));
    }
    // What the upload takes, once, under both.
    expect(find.textContaining('PDF'), findsWidgets);

    await tester.tap(photo);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(upload);
    await tester.pump(const Duration(milliseconds: 300));
    expect(opened, ['camera', 'upload']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a file-only document shows Upload alone, full width',
      (tester) async {
    final opened = await _pump(tester, SupportingDocumentCapture.file);
    expect(find.text('Take a photo'), findsNothing);
    expect(find.text('Upload a file'), findsOneWidget);
    await tester.tap(find.text('Upload a file'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(opened, ['upload']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a camera document shows Take a photo alone', (tester) async {
    final opened = await _pump(tester, SupportingDocumentCapture.camera);
    expect(find.text('Take a photo'), findsOneWidget);
    expect(find.text('Upload a file'), findsNothing);
    await tester.tap(find.text('Take a photo'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(opened, ['camera']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a signature keeps its pad: no tiles', (tester) async {
    await _pump(tester, SupportingDocumentCapture.draw);
    expect(find.byType(PoaUploadActions), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a signature offers the sample signature while its pad is open',
      (tester) async {
    for (final capture in [
      SupportingDocumentCapture.draw,
      SupportingDocumentCapture.drawOrUpload,
    ]) {
      await _pump(tester, capture,
          sampleAction: const Text('Use a sample document', key: Key('sample')));
      expect(find.byKey(const Key('sample')), findsOneWidget, reason: '$capture');
      await tester.pumpWidget(const SizedBox());
    }
  });
}
