import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// The "Required: {document}" pill above the ready primer, the front preview,
// the upload-only side and the review was removed (2026-12-01). It repeated the
// step's heading, which already names the document and, on a two-sided ID, the
// side ("Scan Back Side"), and for a generic ID it read "Required:
// Document".

void main() {
  test('the document step draws no required-document pill', () {
    final source =
        File('lib/src/screens/document_capture_screen.dart').readAsStringSync();
    expect(source, isNot(contains('_RequiredPill')));
    expect(source, isNot(contains('Required:')));
    expect(source, isNot(contains('Step 1 of 2')));
  });

  test('the upload-only side has no slot above its card', () {
    final source =
        File('lib/src/widgets/document_upload_only_view.dart').readAsStringSync();
    expect(source, isNot(contains('header')));
  });
}
