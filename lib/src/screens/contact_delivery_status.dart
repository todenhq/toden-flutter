import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../config/contact_engine_answer.dart';
import '../config/contact_engine_view.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../widgets/icons/icons.dart';
import '../widgets/ui_spinner.dart';
import 'screen_reader_announce.dart';

export 'screen_reader_announce.dart' show announceToScreenReader;

// ─── Phone code engine: the delivery status line ─────────────────────────────
//
// One line under the code field saying where the code stands, in the
// server's words: sending, sent, not confirmed yet, or not sent. Icon plus
// word, never colour alone; the colour sits on the icon and the words keep
// the foreground token, so they meet 4.5:1 in both themes. 14 px words on a
// 20 px line, as on web and RN, held from the moment it mounts so nothing
// jumps. One announcement path per platform: a live region elsewhere; on iOS
// an announcement on mount and on each change (never on a rebuild), and no
// live region, whose iOS bridge speaks only in some update batches. A change
// is a new status OR a new code (M5R2-03): a resent code that still reads
// "Code sent" is announced again on iOS, and elsewhere the live region is
// emptied and refilled after [kStatusRegionSettle], so the same words count.

/// How long a live region stays empty before its words go back in.
const Duration kStatusRegionSettle = Duration(milliseconds: 150);

class ContactDeliveryStatus extends StatefulWidget {
  final EngineView view;

  /// The code the line speaks for (the engine state's `codeEpoch`).
  final int codeEpoch;
  const ContactDeliveryStatus(
      {super.key, required this.view, this.codeEpoch = 0});

  @override
  State<ContactDeliveryStatus> createState() => _ContactDeliveryStatusState();
}

class _ContactDeliveryStatusState extends State<ContactDeliveryStatus> {
  static bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

  /// The live region is empty for a moment after a new code.
  bool _blank = false;
  Timer? _refill;

  @override
  void initState() {
    super.initState();
    final key = widget.view.statusKey;
    if (!_ios || key == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // A change before the frame is announced by didUpdateWidget instead.
      if (mounted && widget.view.statusKey == key) _announce(key);
    });
  }

  @override
  void didUpdateWidget(ContactDeliveryStatus oldWidget) {
    super.didUpdateWidget(oldWidget);
    final key = widget.view.statusKey;
    final newCode = widget.codeEpoch != oldWidget.codeEpoch;
    if (key == null || !(newCode || key != oldWidget.view.statusKey)) return;
    if (_ios) return _announce(key);
    if (!newCode) return;
    _blank = true;
    _refill?.cancel();
    _refill = Timer(kStatusRegionSettle, () {
      if (mounted) setState(() => _blank = false);
    });
  }

  @override
  void dispose() {
    _refill?.cancel();
    super.dispose();
  }

  void _announce(String key) =>
      announceToScreenReader(context, context.verificationText(key));

  @override
  Widget build(BuildContext context) {
    final text = context.myazaText;
    final colors = context.myazaColors;
    final key = widget.view.statusKey;
    final style = text.bodyMedium.copyWith(color: colors.textDark);
    return Semantics(
      container: true,
      liveRegion: !_ios,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 20),
        child: key == null
            ? const SizedBox.shrink()
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      // News (texted instead, expired) wears the info icon.
                      child: _icon(
                          context,
                          _infoLines.contains(key)
                              ? null
                              : widget.view.delivery,
                          colors),
                    ),
                  ),
                  const SizedBox(width: UiSpacing.sm),
                  Expanded(
                    child: ExcludeSemantics(
                      excluding: _blank,
                      child: Text(context.verificationText(key), style: style),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  /// Lines that are news rather than a delivery state.
  static const _infoLines = {
    'contact.delivery.smsFallbackSent',
    'contact.delivery.expired',
  };

  Widget _icon(
      BuildContext context, DeliveryStatus? status, UiColorScheme colors) {
    switch (status) {
      case DeliveryStatus.pending:
        if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
          return UiIcon(UiIcons.timer, size: 16, color: colors.textMuted);
        }
        return Padding(
          padding: const EdgeInsets.all(1),
          child: UiSpinner(color: colors.textMuted),
        );
      case DeliveryStatus.accepted:
        return const UiIcon(UiIcons.circleCheck,
            size: 16, color: UiColors.success);
      case DeliveryStatus.failed:
        return const UiIcon(UiIcons.circleAlert,
            size: 16, color: UiColors.error);
      case DeliveryStatus.unknown:
      case null:
        return UiIcon(UiIcons.info, size: 16, color: colors.textMuted);
    }
  }
}
