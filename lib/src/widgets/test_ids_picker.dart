import 'package:flutter/material.dart';

import '../config/test_ids.dart';
import '../i18n/text_scope.dart';
import '../i18n/translate.dart' show TextFn;
import '../services/api_service.dart';
import 'test_data_picker.dart';

export 'test_data_picker.dart' show LabelWithAccessory;

// ─── The tester's "Test data" control and its "Test IDs" sheet ──────────────
//
// At the end of the ID number field's label row, for a number-only ID in
// Sandbox and Development when the server lists test IDs for it
// (config/test_ids.dart). The control and the sheet are the shared ones
// (widgets/test_data_picker.dart): the flask in its rings, "Test IDs" and its
// line, then one row per outcome with its tint, its label and the number.
// Picking a row fills the field, closes the sheet and puts focus back in the
// field; nothing is submitted. Mirrors the web and React Native SDKs'
// TestIdsPicker.

// One list per API client and ID type: the catalogue changes only with a
// server deploy, and going back and forth through the step asks again.
final Expando<Map<String, Future<List<SandboxTestId>>>> _lists = Expando('sandboxTestIds');

/// The server's test IDs for [idType] in [country]; empty when the server
/// answers none or refuses (a 404 outside Sandbox and Development), and then
/// asked again next time.
Future<List<SandboxTestId>> loadTestIds(VerificationApiService api, String country, String idType) {
  final byType = _lists[api] ??= {};
  final key = '$country/$idType';
  return byType[key] ??= api.sandboxTestIds(country, idType).catchError((Object _) {
    byType.remove(key);
    return const <SandboxTestId>[];
  });
}

/// The control, so a test can find it.
const Key kTestIdsControlKey = Key('test-ids-control');

/// The sheet's rows: the id is the number, shown as it goes into the field.
List<TestDataRow> _rowsOf(List<SandboxTestId> testIds, TextFn t) => [
      for (final row in testIds)
        TestDataRow(id: row.number, tone: row.tone, label: testIdLabel(row, t), value: row.number),
    ];

SandboxTestId? _rowFor(List<SandboxTestId> testIds, TestDataRow picked) {
  for (final row in testIds) {
    if (row.number == picked.id) return row;
  }
  return null;
}

class TestIdsControl extends StatelessWidget {
  const TestIdsControl({
    super.key = kTestIdsControlKey,
    required this.testIds,
    required this.onFill,
    required this.focusNode,
    this.value,
  });

  /// What the field holds now: its test ID's row shows selected.
  final String? value;

  /// The server's rows, already known to be offered ([testIdsControlShown]).
  final List<SandboxTestId> testIds;

  /// Puts the picked number in the field, as typing it would.
  final ValueChanged<String> onFill;

  /// The field's focus, given back once the sheet has closed.
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    // The flask and Test data as ever; with a test ID in the field, the picked
    // outcome's icon follows them in its tint, as on the sheet's row (user,
    // 2026-12-12). The outcome is spoken with the control's name.
    return TestDataControl(
      label: t('testIds.control'),
      title: t('testIds.title'),
      body: t('testIds.body'),
      rows: _rowsOf(testIds, t),
      selectedId: selectedTestId(testIds, value)?.number,
      pillKey: const Key('test-ids-control-pill'),
      markKey: const Key('test-id-mark'),
      onPick: (picked) {
        final row = _rowFor(testIds, picked);
        if (row == null) return;
        // The sheet has already closed itself with the pick.
        pickTestId(row, fill: onFill, close: () {}, refocus: focusNode.requestFocus);
      },
    );
  }
}

/// Opens the sheet over [context]; the picked row, or null when it was closed.
Future<SandboxTestId?> showTestIdsSheet(BuildContext context, List<SandboxTestId> testIds, {String? value}) async {
  final t = context.verificationText;
  final picked = await showTestDataSheet(
    context,
    title: t('testIds.title'),
    body: t('testIds.body'),
    rows: _rowsOf(testIds, t),
    selectedId: selectedTestId(testIds, value)?.number,
  );
  return picked == null ? null : _rowFor(testIds, picked);
}

/// One row per test ID, under the house header.
class TestIdsSheetBody extends StatelessWidget {
  const TestIdsSheetBody({super.key, required this.testIds, required this.onPick, this.value});

  final List<SandboxTestId> testIds;

  /// What the field holds now: that test ID's row is the selected one
  /// (user, 2026-12-12), tinted, ticked and read as a chosen radio.
  final String? value;
  final ValueChanged<SandboxTestId> onPick;

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    return TestDataSheetBody(
      title: t('testIds.title'),
      rows: _rowsOf(testIds, t),
      selectedId: selectedTestId(testIds, value)?.number,
      onPick: (picked) {
        final row = _rowFor(testIds, picked);
        if (row != null) onPick(row);
      },
    );
  }
}
