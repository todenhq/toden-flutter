import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/multi_id.dart';
import 'package:toden_flutter/src/providers/session_progress.dart';
import 'package:toden_flutter/src/providers/session_restore.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';

// A multi-ID run resumed after the app closed keeps its committed IDs
// (2026-12-01): the progress never saved them, so a run resumed at the selfie
// submitted an empty ID type and Core refused it. The web SDK already saved
// and restored them; this mirrors it.
void main() {
  test('the committed IDs and the check survive a resume', () {
    const walked = VerificationState(
      selectedCountry: 'NG',
      multiIdSlotIndex: 2,
      multiIdSlots: [
        MultiIdSlot(idType: 'passport', documentFront: 'med_front'),
        MultiIdSlot(idType: 'bvn', idNumber: '22222222222'),
      ],
    );
    final saved = jsonDecode(jsonEncode(progressFromState(walked))) as Map<String, dynamic>;
    final resumed = restoredState(const VerificationState(), {...saved, 'step': 'liveness'});

    expect(resumed.multiIdSlots.map((s) => s.idType), ['passport', 'bvn']);
    expect(resumed.multiIdSlots.first.documentFront, 'med_front');
    expect(resumed.multiIdSlots.last.idNumber, '22222222222');
    expect(resumed.multiIdSlotIndex, 2);
  });

  test('saved slots that no longer read as slots are dropped', () {
    final resumed = restoredState(const VerificationState(), {
      'step': 'liveness',
      'data': {
        'multiIdSlots': [
          {'nope': 1},
          'x',
        ],
        'multiIdSlotIndex': 2,
      },
    });
    expect(resumed.multiIdSlots, isEmpty);
    expect(resumed.multiIdSlotIndex, 0);
  });
}
