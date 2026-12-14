import 'dart:async' show Timer, unawaited;
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/theme.dart';
import '../widgets/nfc_read_ring.dart';
import '../widgets/nfc_read_sheet.dart';
import '../widgets/nfc_scan_illustration.dart';
import '../providers/verification_provider.dart';
import '../services/mrz_parser.dart';
import '../nfc/emrtd_active_auth.dart';
import '../services/nfc_reader.dart';
import '../services/nfc_reader_emrtd.dart';
import '../widgets/ui_button.dart';
import 'mrz_scan_view.dart';
import '../widgets/nfc_scanned_summary.dart';
import 'nfc_screen_parts.dart';
import 'nfc_intro_view.dart';
import 'nfc_mocked_screen.dart';
import '../config/test_result.dart' show chipReadMockedFor;
import '../config/nfc_intro.dart';
import '../i18n/text_scope.dart';
import '../widgets/ui_spinner.dart';
import '../utils/journey_client.dart' show recordJourneyEvent, nfcFailureDetail;
import '../widgets/document_info_pill.dart' show shortDocumentLabel;
import '../widgets/ready_primer_content.dart' show inSentence;

// ─── NFC chip step ────────────────────────────────────────────────────────────
//
// Reads the document's eMRTD chip.
//
// ICAO 9303 Basic Access Control derives the chip's session key from three MRZ
// fields (document number, date of birth, expiry) — the chip refuses to open
// without them, so they are not optional. Rather than making the user type
// them, we SCAN the printed MRZ off the photo page: camera → on-device text
// recognition → check-digit-validated parse → BAC key. No keyboard in the step.
//
// A misread can't slip through: nothing is accepted until every 7-3-1 check
// digit validates, so a bad frame is discarded and the next one tried.
//
// The MRZ normally comes from the DOCUMENT CAPTURE step, which already
// photographed the page it's printed on — this step only falls back to its own
// scanner when that produced nothing (gallery photo cropped past the MRZ, blurry
// capture). Scanning the same document twice is a step users shouldn't take.
//
// On a device with no NFC radio the step auto-skips. `allowSkip` adds a manual
// skip affordance — ATTEMPT-FIRST: it is revealed by the first failed read or
// by time on the step, never shown on arrival. An ambient skip invites
// "don't feel like it" exits from users whose chip would have read fine, while
// no skip at all traps the ones whose chip never will; earning it keeps chip
// coverage high without dead ends. The chip read is a SOFT sub-result —
// skipping never fails the verification.

class NfcScreen extends ConsumerWidget {
  const NfcScreen({super.key});

  /// Sandbox, or Development with a test result picked, mocks the read
  /// (config/test_result.dart `chipReadMocked`): no reader is created, so no
  /// NFC check, permission or challenge happens. Otherwise the real read.
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(kYCNotifierProvider.select(chipReadMockedFor))
          ? const NfcMockedScreen()
          : const _ChipReadScreen();
}

class _ChipReadScreen extends ConsumerStatefulWidget {
  const _ChipReadScreen();

  @override
  ConsumerState<_ChipReadScreen> createState() => _NfcScreenState();
}

enum _Phase { checking, intro, scanning, reading, success, failed }

class _NfcScreenState extends ConsumerState<_ChipReadScreen> {
  final _reader = createNfcChipReader();

  _Phase _phase = _Phase.checking;
  MrzScan? _scan;
  String? _error;

  /// How far the chip read has got. iOS narrates this in its system sheet;
  /// Android has no system NFC UI, so the SDK draws it — as a modal sheet
  /// (showNfcReadSheet) plus the same step list inline behind it.
  NfcReadStage _stage = NfcReadStage.waiting;

  /// Drives the sheet, which is a route of its own and so does not rebuild with
  /// this widget's setState.
  final _stageNotifier = ValueNotifier<NfcReadStage>(NfcReadStage.waiting);

  /// True while our sheet is on screen, so it is closed exactly once.
  bool _sheetOpen = false;

  /// Attempt-first skip: false until the user has earned the escape hatch — a
  /// failed read reveals it immediately, and the timer covers everyone else
  /// (an MRZ hunt that never locks on, a chip that is never detected). Once
  /// revealed it stays.
  bool _skipRevealed = false;
  Timer? _skipRevealTimer;
  static const _skipRevealDelay = Duration(seconds: 15);

  @override
  void dispose() {
    _skipRevealTimer?.cancel();
    _stageNotifier.dispose();
    super.dispose();
  }

  void _setStage(NfcReadStage stage) {
    _stageNotifier.value = stage;
    if (mounted) setState(() => _stage = stage);
  }

  /// Android only: iOS already shows the system NFC sheet, and two sheets would
  /// fight over the screen.
  void _openSheet() {
    if (!Platform.isAndroid || _sheetOpen) return;
    _sheetOpen = true;
    showNfcReadSheet(context, stage: _stageNotifier)
        .whenComplete(() => _sheetOpen = false);
  }

  void _closeSheet() {
    if (!_sheetOpen) return;
    _sheetOpen = false;
    // The sheet may already be gone if the user swiped it away.
    Navigator.of(context, rootNavigator: true).maybePop();
  }

  bool get _allowSkip =>
      ref.read(verificationConfigProvider).nfc?.allowSkip ?? false;

  @override
  void initState() {
    super.initState();
    _checkAvailability();
  }

  Future<void> _checkAvailability() async {
    final available = await _reader.isAvailable();
    if (!mounted) return;
    if (!available) {
      // No NFC radio (or disabled) — skip the step entirely.
      ref.read(kYCNotifierProvider.notifier).nextStep();
      return;
    }

    // The explanation first: nothing is read, and no camera opens, until the
    // person has seen how to hold the document and pressed Continue. The read
    // used to start here, which only worked for people who already knew a
    // passport's chip is in its cover.
    setState(() => _phase = _Phase.intro);
  }

  /// Continue on the intro: the skip timer starts now, then the read (or the
  /// photo-page scan, when capture did not read the code).
  Future<void> _begin() async {
    _skipRevealTimer = Timer(_skipRevealDelay, () {
      if (mounted) setState(() => _skipRevealed = true);
    });
    // Document capture already read the MRZ off the photo page, so go straight
    // to the chip — no second scan of the same document.
    final known = ref.read(kYCNotifierProvider).mrzScan;
    if (known != null) {
      await _onScanned(known);
      return;
    }
    setState(() => _phase = _Phase.scanning);
  }

  Future<void> _onScanned(MrzScan scan) async {
    if (!mounted) return;
    setState(() {
      _scan = scan;
      _phase = _Phase.reading;
      _error = null;
      _stage = NfcReadStage.waiting;
    });
    _stageNotifier.value = NfcReadStage.waiting;
    _openSheet();
    try {
      // The anti-clone challenge, asked for BEFORE the read so the whole thing
      // happens in one session on the document. Best-effort by design: the
      // server may not answer, and a chip read without a challenge is exactly
      // the read this SDK did before Active Authentication existed. It must
      // never be the reason a passport cannot be scanned.
      AaChallenge? aaChallenge;
      try {
        aaChallenge =
            await ref.read(kYCNotifierProvider.notifier).api.nfcChallenge();
      } catch (_) {
        aaChallenge = null;
      }
      if (!mounted) return;

      final data = await _reader.read(
        NfcMrzKey(
          documentNumber: scan.documentNumber,
          dateOfBirth: scan.dateOfBirth,
          dateOfExpiry: scan.dateOfExpiry,
        ),
        // The iOS sheet names the document in hand (2026-12-02).
        document:
            isPassportId(ref.read(kYCNotifierProvider).selectedIdType?.key)
                ? ChipDocument.passport
                : ChipDocument.card,
        text: ref.read(verificationTextProvider),
        onStage: _setStage,
        aaChallenge: aaChallenge,
      );
      if (!mounted) return;
      ref.read(kYCNotifierProvider.notifier).setNfcChipData(data);
      // The ring closes and the tick shows for a moment (nfc_read_ring.dart)
      // before the success panel, as a captured document side does
      // (2026-12-02). A chip read has no shutter, no sound, nothing physical:
      // the haptic is what makes it land, with the tick. Hardware without one
      // does nothing.
      _setStage(NfcReadStage.done);
      HapticFeedback.mediumImpact();
      await Future<void>.delayed(kNfcTickHold);
      if (!mounted) return;
      _closeSheet();
      // Confirm before moving on: the chip read is invisible (no shutter, no
      // preview), so without this the step just vanishes and the user can't
      // tell whether it worked.
      setState(() => _phase = _Phase.success);
    } on NfcReadException catch (e) {
      final detail = nfcFailureDetail(e.code, e.message);
      if (detail != null) recordJourneyEvent('nfc_failed', detail: detail);
      if (!mounted) return;
      _closeSheet();
      setState(() {
        _phase = _Phase.failed;
        _error = _messageFor(e);
        // A real attempt just failed — the skip is earned now, no need to
        // make the user wait out the timer on top of a failure.
        _skipRevealed = true;
      });
    }
  }

  String _messageFor(NfcReadException e) => switch (e.code) {
        // The MRZ is check-digit validated, so a BAC failure here means the
        // chip didn't match the printed page — not a typo.
        'auth_failed' =>
          context.verificationText('nfc.screen.error.authFailed'),
        'tag_lost' => context.verificationText('nfc.screen.error.tagLost'),
        _ => context.verificationText('nfc.screen.error.generic'),
      };

  void _skip() => ref.read(kYCNotifierProvider.notifier).nextStep();

  void _rescan() => setState(() {
        _phase = _Phase.scanning;
        _scan = null;
        _error = null;
      });

  @override
  Widget build(BuildContext context) {
    final text = context.myazaText;

    // A photo uploaded on the document step has its MRZ read in the
    // background, and on Android that read can finish after this step has
    // mounted and opened its own scanner. Take the code the moment it lands
    // rather than asking for a second scan of a page we already have.
    ref.listen(kYCNotifierProvider.select((s) => s.mrzScan), (previous, next) {
      if (next != null && previous == null && _phase == _Phase.scanning) {
        _onScanned(next);
      }
    });

    if (_phase == _Phase.checking) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: UiSpacing.xl),
        child:
            Center(child: SizedBox.square(dimension: 24, child: UiSpinner())),
      );
    }

    if (_phase == _Phase.intro) {
      final state = ref.read(kYCNotifierProvider);
      // Watched: a photo's code is read in the background and can land after
      // this step opens, and the photo-page row then turns to done.
      final codeRead =
          ref.watch(kYCNotifierProvider.select((s) => s.mrzScan != null));
      return NfcIntroView(
        passport: isPassportId(state.selectedIdType?.key),
        needsCode: !codeRead,
        onContinue: () => unawaited(_begin()),
      );
    }

    final scan = _scan;

    if (_phase == _Phase.success) {
      return NfcSuccessPanel(
        documentWord: inSentence(shortDocumentLabel(
            ref.read(kYCNotifierProvider).selectedIdType,
            context.verificationText('uploadDocument.documentFallback'),
            context.verificationText)),
        scan: scan,
        dg1Base64: ref.read(kYCNotifierProvider).nfcChipData?.dg1Base64,
        dg2Base64: ref.read(kYCNotifierProvider).nfcChipData?.dg2Base64,
        missingSod:
            ref.read(kYCNotifierProvider).nfcChipData?.missingSod ?? false,
        onContinue: () => ref.read(kYCNotifierProvider.notifier).nextStep(),
        onRetry: _rescan,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_phase == _Phase.scanning) ...[
          Text(
            context.verificationText('nfc.screen.scanPrompt'),
            style: text.bodyMedium,
          ),
          const SizedBox(height: UiSpacing.md),
          MrzScanView(onScanned: _onScanned),
        ] else if (_phase == _Phase.reading && nfcRingShowing(_stage)) ...[
          // Once the chip is found, the ring takes the screen (redesign
          // 2026-12-02): the illustration has done its job of showing where
          // to hold the phone.
          const SizedBox(height: UiSpacing.lg),
          NfcReadRing(stage: _stage),
        ] else ...[
          const NfcScanIllustration(),
          const SizedBox(height: UiSpacing.lg),
          // The header already says where to hold the document, so the body
          // says only what is happening. The illustration's field is already
          // moving, so there is no spinner beside the words.
          if (_phase == _Phase.reading)
            Semantics(
              liveRegion: true,
              child: Text(
                switch (_stage) {
                  // Android took the tag before our reader started and will
                  // not hand it over again, so the ONLY thing that recovers
                  // is a physical lift and replace.
                  NfcReadStage.repositionNeeded => NfcReadStage.repositionNeeded
                      .detailIn(context.verificationText),
                  _ => context.verificationText('nfc.waiting'),
                },
                style: text.bodyMedium.copyWith(
                  color: context.myazaColors.textDark,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            )
          else ...[
            Text(
              context.verificationText('nfc.screen.chipClosed'),
              style: text.bodyMedium,
              textAlign: TextAlign.center,
            ),
            // Shown BEFORE a retry, so the wrong document is obvious now
            // rather than after an opaque unlock failure.
            if (scan != null) ...[
              const SizedBox(height: UiSpacing.md),
              NfcScannedSummary(scan: scan),
            ],
          ],
        ],
        if (_error != null) ...[
          const SizedBox(height: UiSpacing.sm),
          Text(_error!, style: text.bodySmall.copyWith(color: UiColors.error)),
        ],
        if (_phase == _Phase.failed) ...[
          const SizedBox(height: UiSpacing.lg),
          // One recovery action only. "Scan the document again" (a fresh MRZ
          // scan via _rescan) earned its keep never: the MRZ that unlocked
          // nothing is check-digit valid — rescanning the same page yields the
          // same key — and two escape routes on a failure screen just split
          // the user's attention. The success panel keeps its rescan for the
          // "wrong document" case.
          UiButton(
            label: context.verificationText('nfc.screen.retry'),
            onPressed: scan == null ? null : () => _onScanned(scan),
          ),
        ],
        // Attempt-first: hidden until a failed read (or the reveal timer) earns
        // it — see the header comment. Still hidden mid-read: the reader has no
        // cancel API, so leaving then would strand the session.
        if (_allowSkip && _skipRevealed && _phase != _Phase.reading) ...[
          const SizedBox(height: UiSpacing.sm),
          Center(
            child: TextButton(
              onPressed: _skip,
              child: Text(context.verificationText('nfc.skip')),
            ),
          ),
        ],
      ],
    );
  }
}
