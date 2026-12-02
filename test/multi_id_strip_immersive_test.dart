import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// The multi-ID strip ("NIN — ID 2") showed over the full-screen document
// camera, under the status bar (user, 2026-12-02). Any full-screen camera, the
// document's as well as the selfie's, now takes the screen without it; the
// keyed subtree keeps the camera running across the move.
void main() {
  test('no full-screen camera is drawn under the multi-ID strip', () {
    final shell = File('lib/src/widgets/verification_widget.dart').readAsStringSync();
    expect(shell, contains('if (ref.read(kYCNotifierProvider).immersiveCapture) {\n      return screen;\n    }'));
    expect(shell, isNot(contains('step == VerificationStep.liveness &&\n        ref.read(kYCNotifierProvider).immersiveCapture')));
  });
}
