import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

// ─── Phone code engine: the focus hand-off ───────────────────────────────────
//
// When the resend control empties while a screen reader is on it (a cooldown
// ending under "Send a new code", or resend hidden with no note), focus goes
// to the code field when it takes typing, else to the primary button, so it
// does not fall back to the top of the sheet (design 5.4, M5R2-05; web
// lib/focus-handoff.ts). The two targets are marked by [Focus] wrappers that
// never take focus themselves, so OtpInput and UiButton are untouched: the
// wrapper's first focusable descendant gets input focus, and the target gets
// a semantics focus event, which moves TalkBack's and VoiceOver's focus.

class ContactEngineFocus {
  /// Wraps the code field.
  final FocusNode codeField = FocusNode(
      debugLabel: 'contact code field',
      canRequestFocus: false,
      skipTraversal: true);

  /// Wraps the primary button.
  final FocusNode primary = FocusNode(
      debugLabel: 'contact primary',
      canRequestFocus: false,
      skipTraversal: true);

  /// A resend 404 `feature_unavailable` fell back to a send: focus follows
  /// that send's answer too (A11Y-05).
  bool afterFallbackSend = false;

  /// Moves focus to the code field when [fieldEnabled], else to the primary.
  void handOff({required bool fieldEnabled}) {
    final target = fieldEnabled ? codeField : primary;
    FocusNode? inner;
    for (final node in target.descendants) {
      if (node.canRequestFocus) {
        inner = node;
        break;
      }
    }
    inner?.requestFocus();
    (inner ?? target)
        .context
        ?.findRenderObject()
        ?.sendSemanticsEvent(const FocusSemanticEvent());
  }

  void dispose() {
    codeField.dispose();
    primary.dispose();
  }
}
