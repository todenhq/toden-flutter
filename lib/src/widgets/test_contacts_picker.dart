import 'package:flutter/material.dart';

import '../config/test_contacts.dart';
import '../i18n/text_scope.dart';
import '../i18n/translate.dart' show TextFn;
import 'test_data_picker.dart';

// ─── The tester's "Test data" control on the phone and email steps ──────────
//
// At the end of the destination field's label row in Sandbox and Development
// when the server lists test contacts (config/test_contacts.dart). The shared
// control and sheet (widgets/test_data_picker.dart): "Test numbers" or "Test
// emails" and its line, then one row per outcome with its tint, its label and
// the value (a number at the row's end in tabular monospace, an address as
// the line under the label). Picking a row fills the field, closes the sheet
// and puts focus back in the field; nothing is sent. Mirrors the web and
// React Native SDKs' TestContactsPicker.

/// The control, so a test can find it.
const Key kTestContactsControlKey = Key('test-contacts-control');

String _titleKey(TestContactChannel channel) =>
    channel == TestContactChannel.phone ? 'testContacts.phone.title' : 'testContacts.email.title';

/// The sheet's rows: the id is the server's value, shown formatted.
List<TestDataRow> _rowsOf(List<TestContact> rows, TextFn t) => [
      for (final row in rows)
        TestDataRow(
          id: row.value,
          tone: row.tone,
          label: testContactLabel(row, t),
          value: testContactShownValue(row),
          valueAsCaption: row.channel == TestContactChannel.email,
        ),
    ];

TestContact? _rowFor(List<TestContact> rows, TestDataRow picked) {
  for (final row in rows) {
    if (row.value == picked.id) return row;
  }
  return null;
}

class TestContactsControl extends StatelessWidget {
  const TestContactsControl({
    super.key = kTestContactsControlKey,
    required this.channel,
    required this.testContacts,
    required this.onFill,
    required this.focusNode,
    this.value,
  });

  final TestContactChannel channel;

  /// The server's rows, already known to be offered ([testContactsControlShown]).
  final List<TestContact> testContacts;

  /// What the field holds now (the E.164 number or the address): its row
  /// shows selected.
  final String? value;

  /// Puts the picked contact in the field.
  final ValueChanged<TestContact> onFill;

  /// The field's focus, given back once the sheet has closed.
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    return TestDataControl(
      label: t('testContacts.control'),
      title: t(_titleKey(channel)),
      body: t('testContacts.body'),
      rows: _rowsOf(testContacts, t),
      selectedId: selectedTestContact(testContacts, value)?.value,
      pillKey: const Key('test-contacts-control-pill'),
      markKey: const Key('test-contact-mark'),
      onPick: (picked) {
        final row = _rowFor(testContacts, picked);
        if (row == null) return;
        // The sheet has already closed itself with the pick.
        pickTestContact(row, fill: onFill, close: () {}, refocus: focusNode.requestFocus);
      },
    );
  }
}
