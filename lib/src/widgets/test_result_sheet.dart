import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/test_result.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../providers/verification_provider.dart';
import 'icons/icons.dart';
import 'sandbox_banner.dart';
import 'sheet_parts.dart';
import 'themed_sheet.dart';
import 'ui_button.dart';
import 'sheet_bar.dart';

// ─── The tester's "Test result" sheet (Sandbox and Development only) ────────
//
// Continue on the flow's opening step opens it while Core offers the picker
// and no pick was made this session (config/test_result.dart): the notifier
// holds the move (testResultAsking) and [TestResultSheetHost] opens the house
// sheet. Its Continue saves the pick and makes the move; closing it (drag,
// close, back) makes no pick and leaves the tester on the step.
//
// The flask in its rings, the title with the environment strip's amber "For
// testers" tag beside it so it reads as a tool for whoever is testing, then
// the results as a grouped radio list and Continue. Which results, and the one
// selected when it opens, is the environment's ([testResultChoices]: Sandbox
// has no Real result and opens on Approved). Mirrors the web and React Native
// SDKs' TestResultSheet.

/// The sheet's answer: the pick (null is Real result). Null itself when the
/// sheet was closed without Continue.
typedef TestResultAnswer = ({String? pick});

/// Wraps the step on screen and opens the sheet whenever the notifier holds
/// the opening step's Continue for it. Draws nothing of its own.
class TestResultSheetHost extends ConsumerStatefulWidget {
  const TestResultSheetHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<TestResultSheetHost> createState() => _TestResultSheetHostState();
}

class _TestResultSheetHostState extends ConsumerState<TestResultSheetHost> {
  /// Opens the sheet: for the opening step's Continue, or in change mode with
  /// the current pick selected. Either way its Continue goes through
  /// confirmTestResult (which makes a held move, if any) and closing it
  /// through dismissTestResult (which changes nothing).
  Future<void> _ask({required bool changing}) async {
    final notifier = ref.read(kYCNotifierProvider.notifier);
    final flow = ref.read(kYCNotifierProvider);
    final answer = await showTestResultSheet(
      context,
      choices: testResultChoices(flow.serverConfig.environment),
      current: changing ? flow.testOutcome : null,
      changing: changing,
    );
    if (!mounted) return;
    if (answer == null) {
      notifier.dismissTestResult();
    } else {
      notifier.confirmTestResult(answer.pick);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(kYCNotifierProvider.select((s) => s.testResultAsking), (was, asking) {
      if (asking && was != true) _ask(changing: false);
    });
    ref.listen<bool>(kYCNotifierProvider.select((s) => s.testResultChanging), (was, changing) {
      if (changing && was != true) _ask(changing: true);
    });
    return widget.child;
  }
}

/// Opens the sheet over [context] with [choices]: [current] selected in change
/// mode ([changing]), else the first.
Future<TestResultAnswer?> showTestResultSheet(
  BuildContext context, {
  required List<String?> choices,
  String? current,
  bool changing = false,
}) {
  final t = context.verificationText;
  return showUiSheet<TestResultAnswer>(
    context,
    title: t('testResult.title'),
    description: t('testResult.body'),
    heroIcon: UiIcons.flaskConical,
    titleTrailing: const _TesterTag(),
    isScrollControlled: true,
    builder: (_) => TestResultSheetBody(
      choices: choices,
      initial: changing && choices.contains(current) ? current : (choices.isEmpty ? null : choices.first),
    ),
  );
}

/// The radio list and Continue, under the house header.
class TestResultSheetBody extends StatefulWidget {
  const TestResultSheetBody({super.key, required this.choices, this.initial});

  final List<String?> choices;

  /// The pick selected when it opens (null is Real result).
  final String? initial;

  @override
  State<TestResultSheetBody> createState() => _TestResultSheetBodyState();
}

class _TestResultSheetBodyState extends State<TestResultSheetBody> {
  late String? _pick = widget.initial;

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: SheetBodyPadding(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The flask, the title and its line scroll with the list, under
              // the pinned bar (2026-12-12).
              const UiSheetLargeTitle(),
              SheetCard(
                semanticsLabel: t('testResult.title'),
                children: [
                  for (var i = 0; i < widget.choices.length; i++)
                    SheetRow(
                      first: i == 0,
                      leading: _ResultTile(outcome: widget.choices[i]),
                      title: t(testOutcomeLabelKey(widget.choices[i])),
                      selected: widget.choices[i] == _pick,
                      radio: true,
                      trailing: SheetRadio(on: widget.choices[i] == _pick),
                      onTap: () => setState(() => _pick = widget.choices[i]),
                    ),
                ],
              ),
              const SizedBox(height: UiSpacing.lg),
              UiButton(
                label: t('common.continue'),
                onPressed: () => Navigator.of(context).pop<TestResultAnswer>((pick: _pick)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A result's round tile: its icon in its own tint, never colour alone.
class _ResultTile extends StatelessWidget {
  const _ResultTile({required this.outcome});

  final String? outcome;

  @override
  Widget build(BuildContext context) {
    final tint = testResultTint(context, outcome);
    final icon = switch (outcome) {
      'approved' => UiIcons.circleCheck,
      'review' => UiIcons.timer,
      'declined' => UiIcons.circleX,
      _ => UiIcons.circleDashed,
    };
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: tint.withValues(alpha: SheetTint.tile), shape: BoxShape.circle),
      alignment: Alignment.center,
      child: UiIcon(icon, size: 20, color: tint),
    );
  }
}

/// A result's tint ([testResultTone]): on the rows' tiles and on the header
/// control's dot. Green, amber, red, or neutral for Real result.
Color testResultTint(BuildContext context, String? outcome) {
  final dark = context.myazaColors.background.computeLuminance() < 0.5;
  return switch (testResultTone(outcome)) {
    TestResultTone.success => UiColors.success,
    TestResultTone.warning => dark ? const Color(0xFFFBBF24) : SandboxBanner.ink,
    TestResultTone.error => UiColors.error,
    TestResultTone.neutral => context.myazaColors.textSecondary,
  };
}

/// The header's tester control (2026-12-12): the flask, as on the sheet's
/// hero, with a dot at its corner in the pick's tint. It opens the sheet in
/// change mode. Shown only while the picker is offered, after a pick, before
/// the submission ([testResultControlShown]); the header, and it, is gone over
/// a full-screen camera. The same size and pressed state as its neighbours.
class TestResultControl extends ConsumerWidget {
  const TestResultControl({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outcome = ref.watch(kYCNotifierProvider.select((s) => s.testOutcome));
    final t = context.verificationText;
    final colors = context.myazaColors;
    void open() => ref.read(kYCNotifierProvider.notifier).changeTestResult();
    return Semantics(
      key: kTestResultControlKey,
      button: true,
      label: t('testResult.change', vars: {'result': t(testOutcomeLabelKey(outcome))}),
      onTap: open,
      excludeSemantics: true,
      child: InkResponse(
        onTap: open,
        radius: 22,
        child: SizedBox(
          width: 36,
          height: 32,
          child: Stack(
            alignment: Alignment.center,
            children: [
              UiIcon(UiIcons.flaskConical, size: 20, color: colors.textDark.withValues(alpha: 0.8)),
              Positioned(
                top: 5,
                right: 7,
                child: Container(
                  key: kTestResultDotKey,
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: testResultTint(context, outcome),
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.background, width: 1.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The header's tester control and its dot, so a test can find them.
const Key kTestResultControlKey = Key('test-result-control');
const Key kTestResultDotKey = Key('test-result-dot');

/// The environment strip's amber "For testers" tag, beside the title.
class _TesterTag extends StatelessWidget {
  const _TesterTag();

  @override
  Widget build(BuildContext context) {
    final dark = context.myazaColors.background.computeLuminance() < 0.5;
    // Amber 400 on a dark sheet: the strip's ink is too dark to read there.
    final ink = dark ? const Color(0xFFFBBF24) : SandboxBanner.ink;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: UiSpacing.sm, vertical: 2),
      decoration: BoxDecoration(color: SandboxBanner.tint, borderRadius: BorderRadius.circular(UiRadius.full)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          UiIcon(UiIcons.flaskConical, size: 12, color: ink),
          const SizedBox(width: UiSpacing.xs),
          Text(
            context.verificationText('testResult.tag').toUpperCase(),
            style: context.myazaText.bodySmall.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: ink,
            ),
          ),
        ],
      ),
    );
  }
}
