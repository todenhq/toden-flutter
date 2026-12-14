import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/supporting_documents.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/screens/business_document_upload_card.dart';
import 'package:toden_flutter/src/screens/proof_of_address_parts.dart';

// ─── Company documents: "Take a photo" and "Upload a file" ───────────────────
//
// The company document card's single tap area is now the two tiles proof of
// address and the supporting documents have (user, 2026-12-12). The web SDK's
// company-document-tiles.test.tsx and RN's companyDocumentTiles.test.ts pin
// the same.

Future<List<String>> _pump(WidgetTester tester,
    {BusinessDocumentUpload? uploaded}) async {
  final opened = <String>[];
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 900);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    child: MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: BusinessDocumentUploadCard(
            title: 'Certificate of incorporation',
            uploaded: uploaded,
            uploading: false,
            error: null,
            previewBytes: null,
            isPdf: true,
            onChoose: () => opened.add('sheet'),
            onTakePhoto: () => opened.add('camera'),
            onUpload: () => opened.add('upload'),
            onRemove: () => opened.add('remove'),
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
  return opened;
}

void main() {
  test('a document input with no capture setting gets both tiles', () {
    expect(documentTileCapture(null), PoaCapture.both);
    expect(documentTileCapture(SupportingDocumentCapture.file), PoaCapture.file);
  });

  testWidgets(
      'empty: both tiles side by side, each opening its own way in, the formats under both',
      (tester) async {
    final opened = await _pump(tester);
    expect(find.byType(PoaUploadActions), findsOneWidget);
    final photo = find.text('Take a photo');
    final upload = find.text('Upload a file');
    expect(photo, findsOneWidget);
    expect(upload, findsOneWidget);
    expect(tester.getCenter(photo).dy, closeTo(tester.getCenter(upload).dy, 1));
    expect(tester.getCenter(photo).dx, lessThan(tester.getCenter(upload).dx));
    for (final tile in [photo, upload]) {
      final box = tester.getRect(find
          .ancestor(of: tile, matching: find.byType(GestureDetector))
          .first);
      expect(box.width, greaterThanOrEqualTo(44));
      expect(box.height, greaterThanOrEqualTo(44));
    }
    expect(find.textContaining('PDF'), findsWidgets);

    await tester.tap(photo);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(upload);
    await tester.pump(const Duration(milliseconds: 300));
    expect(opened, ['camera', 'upload']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('holding a file: no tiles, the file as before', (tester) async {
    await _pump(tester,
        uploaded: const BusinessDocumentUpload(
          type: 'certificate_of_incorporation',
          mediaId: 'med_1',
          fileName: 'certificate.pdf',
        ));
    expect(find.byType(PoaUploadActions), findsNothing);
    expect(find.text('Take a photo'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
