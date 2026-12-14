import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../i18n/text_scope.dart';
import 'captured_tick.dart';

/// The tick a passed check turns into (config/check_passed_hold.dart): the
/// very badge the selfie shows the moment its photo is taken
/// (captured_tick.dart), a 72pt solid success circle with a white tick that
/// pops in, so a passed document and a taken selfie say "done" the same way
/// (user, 2026-12-11). Under reduced motion it fades in instead. "Done" is
/// announced to a screen reader. The waiting screen holds it in the loader's
/// box, so the screen keeps still. Mirrors the web and React Native
/// CheckPassedMark.
class CheckPassedMark extends StatefulWidget {
  const CheckPassedMark({super.key});

  @override
  State<CheckPassedMark> createState() => _CheckPassedMarkState();
}

class _CheckPassedMarkState extends State<CheckPassedMark> with SingleTickerProviderStateMixin {
  late final AnimationController _shown = AnimationController(vsync: this);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    popCapturedTick(_shown, still: MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    final done = context.verificationText('common.done');
    final view = View.of(context);
    final direction = Directionality.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SemanticsService.sendAnnouncement(view, done, direction);
    });
  }

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Semantics(
      key: const Key('check-passed'),
      label: context.verificationText('common.done'),
      child: AnimatedBuilder(
        animation: _shown,
        builder: (context, _) => CapturedTickBadge(shown: _shown.value, still: still),
      ),
    );
  }
}
