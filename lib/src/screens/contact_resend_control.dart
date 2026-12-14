import 'package:flutter/material.dart';

import '../config/contact_engine_view.dart';
import '../config/resend_countdown.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'contact_code_extras.dart';
import 'contact_delivery_status.dart';

// ─── Phone code engine: the resend control ───────────────────────────────────
//
// Replaces 4.5.0's always-enabled Resend link in engine mode, as the small
// bordered pill under the code cells (contact_code_extras.dart). Ready:
// "Resend code" in the primary colour. Waiting (Core's cooldown, a local wait, or a
// request in flight): "Resend code in 0:25", muted and not tappable, in
// tabular figures so the width holds. Hidden: a note when no more codes can
// be sent and the field still takes the last one, else nothing.
//
// The countdown is never announced. ONE label, as the org words it, leads
// both the visible text ("{label} in 0:25") and the static waiting name
// (`{label}, not available yet`), so the name holds the visible label, not
// the ticking time (kept out on purpose: it would be read out thirty times;
// an accepted deviation from a strict WCAG 2.5.3 reading, so full conformance
// is not claimed, A11Y-02, M5R4-A11Y-F3). When the wait ends, the ready text
// for the control on screen is announced once (A11Y-01), and a limit or paused
// note once when it appears (A11Y-03), never as an alert. Every state is one
// semantics node, so the screen reader's focus survives a tap; when the
// control empties under it, [onEmptied] hands focus on (design 5.4).

/// A waiting control's accessible name: its resolved visible [label], then
/// the suffix. Never the ticking time.
String waitingName(String Function(String) t, String label) =>
    '$label, ${t('contact.a11y.notAvailableYet')}';

class ContactResendControl extends StatefulWidget {
  final EngineView view;

  /// Another request of the step is in flight.
  final bool busy;
  final VoidCallback onResend;

  /// The control emptied while the screen reader was on it.
  final VoidCallback? onEmptied;

  const ContactResendControl({
    super.key,
    required this.view,
    required this.busy,
    required this.onResend,
    this.onEmptied,
  });

  @override
  State<ContactResendControl> createState() => _ContactResendControlState();
}

class _ContactResendControlState extends State<ContactResendControl> {
  /// The screen reader is on this control.
  bool _a11yFocus = false;

  ResendState _shown(ContactResendControl w) =>
      w.busy && w.view.resend == ResendState.ready
          ? ResendState.busy
          : w.view.resend;

  /// Renders nothing: ready under a "Send a new code" primary (the same
  /// action), hidden with no note, or no engine resend at all.
  bool _empty(ContactResendControl w) => switch (_shown(w)) {
        ResendState.ready => w.view.primary == PrimaryAction.resendNew,
        ResendState.hidden => w.view.resendNoteKey == null,
        ResendState.none || ResendState.legacy => true,
        _ => false,
      };

  @override
  void didUpdateWidget(ContactResendControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    final handOff = widget.onEmptied;
    if (_a11yFocus && !_empty(oldWidget) && _empty(widget)) {
      _a11yFocus = false;
      // After the frame, so the target is built in its new state.
      if (handOff != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => handOff());
      }
    }
    final was = _shown(oldWidget);
    if ((was == ResendState.countdown || was == ResendState.retryWait) &&
        _shown(widget) == ResendState.ready) {
      _announce(widget.view.primary == PrimaryAction.resendNew
          ? 'contact.delivery.sendNewReady'
          : 'contact.delivery.resendReady');
    }
    final note = widget.view.resendNoteKey;
    if (note != null && note != oldWidget.view.resendNoteKey) _announce(note);
  }

  void _announce(String key) =>
      announceToScreenReader(context, context.verificationText(key));

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    final text = context.myazaText;
    final colors = context.myazaColors;
    final hint = text.bodySmall.copyWith(color: colors.textSecondary);
    final shown = _shown(widget);
    final ready = shown == ResendState.ready;
    String? name;
    var button = false;
    Widget child = const SizedBox.shrink();

    switch (shown) {
      // A used-up code's primary button is this same action.
      case ResendState.ready
          when widget.view.primary == PrimaryAction.resendNew:
        break;
      case ResendState.ready:
      case ResendState.countdown:
      case ResendState.retryWait:
      case ResendState.busy:
        final label = t('contact.code.resend');
        final time =
            ready ? null : countdownLabel(widget.view.resendSeconds ?? 0);
        final words = time == null
            ? label
            : t('contact.delivery.resendIn',
                vars: {'label': label, 'time': time});
        button = true;
        name = ready ? label : waitingName(t, label);
        // The small bordered pill under the code cells (user, 2026-12-13,
        // as React Native). Waiting: secondary, not muted (muted grey is
        // under 4.5:1 on white), in tabular figures so the width holds.
        child = ContactCodePill(
          key: const Key('contact-resend-pill'),
          label: words,
          bold: time,
          onTap: ready ? widget.onResend : null,
          tabular: !ready,
          semantics: false,
        );
      case ResendState.hidden:
        final note = widget.view.resendNoteKey;
        if (note == null) break;
        name = t(note);
        child = Padding(
          padding: const EdgeInsets.symmetric(vertical: UiSpacing.sm),
          child: Text(name, style: hint),
        );
      case ResendState.none:
      case ResendState.legacy:
        break;
    }

    // ONE semantics node for every state: a tap that turns the control into
    // a wait, or a refusal that turns it into a note, changes the node's name
    // and actions but never replaces it, so a screen reader stays on it.
    return Semantics(
      container: true,
      button: button ? true : null,
      enabled: button ? ready : null,
      label: name,
      onTap: button && ready ? widget.onResend : null,
      // Only a control with something to say can hold the screen reader.
      onDidGainAccessibilityFocus:
          name == null ? null : () => _a11yFocus = true,
      onDidLoseAccessibilityFocus:
          name == null ? null : () => _a11yFocus = false,
      excludeSemantics: true,
      child: child,
    );
  }
}
