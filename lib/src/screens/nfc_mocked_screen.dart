import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/nfc_intro.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../providers/verification_provider.dart';
import '../services/nfc_reader.dart';
import '../widgets/document_info_pill.dart' show shortDocumentLabel;
import '../widgets/nfc_read_ring.dart';
import '../widgets/ready_primer_content.dart' show inSentence;
import 'nfc_intro_view.dart';
import 'nfc_screen_parts.dart';

// ─── The chip step, mocked ────────────────────────────────────────────────────
//
// In Sandbox, and in Development when the tester picked a test result
// (config/test_result.dart `chipReadMocked`), a tester needs no real passport
// (user, 2026-12-12: "after scanning passport, it shows the next screen with
// scan the photo page already ticked, and then clicking continue just works
// without a passport"). The intro shows as usual with the photo page ticked;
// Continue plays the read's success (the ring closed with its tick, the haptic)
// and then the usual success panel, whose Continue moves on as after a real
// read. No reader is created, so nothing asks for NFC, its permission or the
// anti-clone challenge, and a phone without NFC (or with it off) works the
// same. The submission sends `chip: {simulated: true}`; Core writes the
// Sandbox chip read and marks it simulated.

enum _Phase { intro, done, success }

class NfcMockedScreen extends ConsumerStatefulWidget {
  const NfcMockedScreen({super.key});

  @override
  ConsumerState<NfcMockedScreen> createState() => _NfcMockedScreenState();
}

class _NfcMockedScreenState extends ConsumerState<NfcMockedScreen> {
  _Phase _phase = _Phase.intro;

  Future<void> _play() async {
    setState(() => _phase = _Phase.done);
    HapticFeedback.mediumImpact();
    await Future<void>.delayed(kNfcTickHold);
    if (!mounted) return;
    ref.read(kYCNotifierProvider.notifier).setNfcChipSimulated();
    setState(() => _phase = _Phase.success);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.read(kYCNotifierProvider);
    return switch (_phase) {
      // The photo page counts as scanned: the mocked read needs no code.
      _Phase.intro => NfcIntroView(
          passport: isPassportId(state.selectedIdType?.key),
          needsCode: false,
          onContinue: _play,
        ),
      _Phase.done => const Padding(
          padding: EdgeInsets.only(top: UiSpacing.lg),
          child: NfcReadRing(stage: NfcReadStage.done),
        ),
      _Phase.success => NfcSuccessPanel(
          documentWord: inSentence(shortDocumentLabel(
              state.selectedIdType,
              context.verificationText('uploadDocument.documentFallback'),
              context.verificationText)),
          scan: state.mrzScan,
          onContinue: () => ref.read(kYCNotifierProvider.notifier).nextStep(),
        ),
    };
  }
}
