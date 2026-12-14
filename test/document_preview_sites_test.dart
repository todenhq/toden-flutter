import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/screens/business_document_slot.dart';
import 'package:toden_flutter/src/config/business_application.dart';
import 'package:toden_flutter/src/screens/business_document_thumb.dart';
import 'package:toden_flutter/src/screens/business_document_upload_card.dart';
import 'package:toden_flutter/src/screens/proof_of_address_uploaded_row.dart';
import 'package:toden_flutter/src/screens/supporting_document_card.dart';
import 'package:toden_flutter/src/widgets/document_card.dart';
import 'package:toden_flutter/src/widgets/document_fitted_card.dart';
import 'package:toden_flutter/src/widgets/document_viewer.dart';
import 'package:toden_flutter/src/widgets/uploaded_document_page.dart';

// ─── Every document preview is the card, and opens the viewer ────────────────
//
// The ID review is pinned in document_review_test.dart. These are the other
// places a captured or picked document is shown back: the front between the
// two sides, the proof of address, and the business and supporting documents'
// rows. A PDF keeps its own page: there is no picture to zoom.

/// A 1×1 PNG. Nothing here inspects the pixels.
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

Widget _host(Widget child) => MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(body: SizedBox(width: 390, height: 700, child: child)),
    );

Future<void> _opens(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(find.byType(DocumentViewer), findsOneWidget);
}

void main() {
  testWidgets('the front between two sides is the card, and opens',
      (tester) async {
    await tester.pumpWidget(
        _host(DocumentFittedCard(bytes: _png, aspect: 1.586, label: 'Front')));
    expect(find.byType(DocumentCard), findsOneWidget);
    await _opens(tester, find.bySemanticsLabel('View the front larger'));
  });

  testWidgets('a proof of address photo opens with Replace to hand',
      (tester) async {
    var replaced = 0;
    await tester.pumpWidget(_host(Center(
      child: UploadedDocumentPage(
        bytes: _png,
        isPdf: false,
        label: 'Utility bill',
        onReplace: () => replaced++,
        replaceLabel: 'Replace',
      ),
    )));
    expect(find.byType(DocumentCard), findsOneWidget);
    await _opens(tester, find.byType(DocumentCard));
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();
    expect(replaced, 1);
    expect(find.byType(DocumentViewer), findsNothing);
  });

  testWidgets('a proof of address PDF keeps its page', (tester) async {
    await tester.pumpWidget(_host(const Center(
      child: UploadedDocumentPage(isPdf: true, label: 'Bank statement'),
    )));
    expect(find.byType(DocumentCard), findsNothing);
    expect(find.text('PDF'), findsOneWidget);
  });

  testWidgets('a business document thumbnail opens, a PDF does not',
      (tester) async {
    await tester.pumpWidget(_host(const Center(
      child: BusinessDocumentThumb(
          uploading: false, bytes: null, path: null, isPdf: true),
    )));
    expect(find.byType(DocumentCard), findsNothing);

    await tester.pumpWidget(_host(Center(
      child: BusinessDocumentThumb(
        uploading: false,
        bytes: _png,
        path: null,
        isPdf: false,
        label: 'Certificate of incorporation',
      ),
    )));
    await _opens(tester,
        find.bySemanticsLabel('View the certificate of incorporation larger'));
  });

  testWidgets('a picked document row: the picture opens, the row re-picks',
      (tester) async {
    var picks = 0;
    await tester.pumpWidget(_host(BusinessDocumentSlot(
      label: 'Proof of funds',
      required: true,
      fileName: 'funds.jpg',
      uploading: false,
      previewBytes: _png,
      onTap: () => picks++,
    )));
    await tester.tap(find.text('funds.jpg'));
    await tester.pumpAndSettle();
    expect(picks, 1, reason: 'the row keeps its own action');
    expect(find.byType(DocumentViewer), findsNothing);

    await _opens(tester, find.byType(DocumentCard));
    expect(picks, 1);
  });

  // ─── One uploaded page everywhere (user, 2026-12-11) ───────────────────────
  //
  // Proof of address, the business slot, the upload card and the supporting
  // document all show their file as the same ticked 88 × 114 page, on every
  // SDK, and the row still fits a 320-wide phone.

  Widget narrow(Widget child, {double width = 320}) => MaterialApp(
        theme: ThemeData(extensions: const [UiColorScheme.light]),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SizedBox(width: width - 32, child: child),
          ),
        ),
      );

  void isThePage(WidgetTester tester, {required String where}) {
    final page = find.byType(UploadedDocumentPage);
    expect(page, findsOneWidget, reason: where);
    expect(tester.getSize(page), const Size(88, 114), reason: where);
    expect(UploadedDocumentPage.width, 88);
    expect(UploadedDocumentPage.height, 114);
    expect(
        find.descendant(
            of: page,
            matching:
                find.byKey(const ValueKey('kyc.uploadedDocumentPage.tick'))),
        findsOneWidget,
        reason: '$where: ticked');
    expect(tester.takeException(), isNull, reason: '$where: no overflow');
  }

  for (final (kind, bytes, pdf) in [
    ('photo', _png, false),
    ('PDF', null, true),
  ]) {
    testWidgets('proof of address shows a $kind as the page', (tester) async {
      await tester.pumpWidget(narrow(PoaUploadedCard(
        fileName: 'bill.jpg',
        typeLabel: 'Utility bill',
        previewBytes: bytes,
        isPdf: pdf,
        onReplace: () {},
        onRemove: () {},
      )));
      isThePage(tester, where: 'proof of address');
      expect(find.byType(DocumentCard), pdf ? findsNothing : findsOneWidget);
    });

    testWidgets('a business document slot shows a $kind as the page',
        (tester) async {
      await tester.pumpWidget(narrow(BusinessDocumentSlot(
        label: 'Certificate of incorporation',
        required: true,
        fileName: 'a-rather-long-certificate-file-name.pdf',
        uploading: false,
        previewBytes: bytes,
        isPdf: pdf,
        onTap: () {},
        onRemove: () {},
      )));
      isThePage(tester, where: 'business slot');
      expect(find.text('Replace'), findsOneWidget);
      expect(find.byTooltip('Remove Certificate of incorporation'),
          findsOneWidget);
    });

    testWidgets('the upload card shows a picked $kind as the page',
        (tester) async {
      await tester.pumpWidget(narrow(BusinessDocumentUploadCard(
        title: 'Proof of registration',
        uploaded: BusinessDocumentUpload(
          type: 'certificate_of_incorporation',
          mediaId: 'm1',
          fileName: 'registration-certificate-scan.jpg',
          size: 240 * 1024,
          isPdf: pdf,
        ),
        uploading: false,
        error: null,
        previewBytes: bytes,
        isPdf: pdf,
        onChoose: () {},
        onRemove: () {},
      )));
      isThePage(tester, where: 'upload card');
    });

    testWidgets(
        'a supporting document shows a $kind as the page, in a 320-wide card',
        (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(narrow(SupportingDocumentCard(
        position: 1,
        total: 2,
        label: 'Bank statement',
        description: 'From the last three months.',
        required: true,
        reads: const ['Account name'],
        fileName: 'statement-november-2026-final.jpg',
        uploading: false,
        previewBytes: bytes,
        isPdf: pdf,
        onTap: () {},
        onRemove: () {},
      )));
      isThePage(tester, where: 'supporting document');
      expect(find.text('Replace'), findsOneWidget);
    });
  }

  testWidgets('a file still uploading keeps the spinner, not the ticked page',
      (tester) async {
    await tester.pumpWidget(_host(const Center(
      child: BusinessDocumentThumb(
          uploading: true, bytes: null, path: null, isPdf: false),
    )));
    expect(find.byType(UploadedDocumentPage), findsNothing);
  });

  testWidgets('a page with no file left is the tilted page, still ticked',
      (tester) async {
    await tester.pumpWidget(
        _host(const Center(child: UploadedDocumentPage(label: 'Lease'))));
    expect(find.byType(DocumentCard), findsNothing);
    expect(
        find.descendant(
            of: find.byType(UploadedDocumentPage),
            matching: find.byWidgetPredicate((w) =>
                w is Transform &&
                w.transform.getRotation().entry(1, 0).abs() > 0.01)),
        findsOneWidget);
    expect(find.byKey(const ValueKey('kyc.uploadedDocumentPage.tick')),
        findsOneWidget);
  });
}
