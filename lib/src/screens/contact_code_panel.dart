import 'package:flutter/material.dart';

import '../config/contact_code_screen.dart';
import '../config/contact_engine_view.dart';
import '../config/contact_verification.dart';
import '../config/theme.dart';
import '../config/whatsapp_optin.dart' show kSendCodeOnWhatsapp, kTextMeInsteadKey;
import '../i18n/text_scope.dart';
import '../widgets/background_ask_parts.dart';
import '../widgets/expiry_countdown.dart';
import '../widgets/icons/icons.dart';
import '../widgets/otp_input.dart';
import '../widgets/ui_button.dart';
import 'contact_code_extras.dart';
import 'contact_delivery_status.dart';
import 'contact_resend_control.dart';

// ─── Contact verification: the code panel ────────────────────────────────────
//
// The second half of the step, laid out as the chip introduction is
// (nfc_intro_view.dart) from the same parts (background_ask_parts.dart), a
// port of React Native's screens/ContactCodeStep.tsx (user, 2026-12-13):
// the channel's glyph in the hero beside "Enter the 6-digit code" and where to
// look (an organisation's own codeSent words win), the Sandbox and
// Development test-mode pill, the fixed code cells from the start edge with
// the delivery status (or the legacy expiry) under them, one row of small
// pills right under that (Resend, and the other channel beside it), the
// error card when there is one, then the grouped card: where the code went with Change, and keeping it private. The
// primary "Verify code" and the rates line follow (contact_verification_
// actions.dart). Without an [engine] view it is 4.5.0's panel; with one the
// status line, the server-timed resend and the lock come from the engine.

class ContactCodePanel extends StatelessWidget {
  final int codeLength;
  final OtpInputStyle style;
  final bool enabled;

  /// Letters as well as digits (config `alphanumericCode`).
  final bool alphanumeric;

  /// Remounts the OTP field (clearing typed digits) when the challenge changes.
  final String challengeId;

  /// Counts the codes sent, and remounts the field with each one too, so a
  /// new code always starts empty even if the challenge id were reused. A
  /// wrong code empties the field in place ([wrongCount]).
  final int sendCount;

  /// The current code is used up: read-only and dimmed until a new code.
  final bool codeUsedUp;

  /// When the code stops being valid (live countdown); null: static copy.
  final DateTime? expiresAt;

  final ValueChanged<String> onChanged;
  final ValueChanged<String> onCompleted;

  /// Resend the code: null reuses the current channel, a channel switches
  /// first (a code that never arrives is usually a channel problem).
  final void Function(String? switchTo)? onResend;

  /// The channel NOT in use, when the workflow offers a second one. Null hides
  /// the switch-channel action.
  final String? otherChannel;

  final EngineView? engine; // engine mode only; null is 4.5.0

  final VoidCallback? onEngineResend; // `POST /contact/resend`

  /// A request of the step is in flight (a resend included): the resend
  /// control is busy while the field stays as [enabled] says.
  final bool resendBusy;

  /// The engine's code epoch, so a resent code is announced (M5R2-03).
  final int codeEpoch;

  /// Marks the field for the focus hand-off, which runs when the resend
  /// control empties under the screen reader (M5R2-05).
  final FocusNode? codeFocus;
  final VoidCallback? onResendEmptied;

  /// Phone or email: the hint line's channel.
  final bool isPhone;

  /// The channel Core says carried the code (`sms` / `whatsapp`; email's
  /// is ignored).
  final String shown;

  /// Wrong codes entered so far: each empties the field and shakes the
  /// cells, keeping the field and its focus.
  final int wrongCount;

  /// The cells' tint after a check.
  final OtpTone tone;

  /// The server environment, for the test-mode pill.
  final String? environment;

  /// Where the code went (E.164 or the address), for the card.
  final String destination;

  /// Change: back to the number or address, still filled. Null hides it.
  final VoidCallback? onChangeDestination;

  /// The organisation's own codeSent words, shown under the title in place
  /// of where to look; null for the hint.
  final String? customSent;

  /// The organisation's name for the privacy row, when known.
  final String? company;

  /// The step's error card while a code is out, drawn right under the pills
  /// and above the card, as React Native draws it (ContactCodeStep).
  final Widget? alert;

  const ContactCodePanel({
    super.key,
    required this.codeLength,
    required this.style,
    required this.enabled,
    this.alphanumeric = false,
    required this.challengeId,
    this.sendCount = 0,
    this.codeUsedUp = false,
    required this.onChanged,
    this.expiresAt,
    required this.onCompleted,
    this.onResend,
    this.otherChannel,
    this.engine,
    this.onEngineResend,
    this.resendBusy = false,
    this.codeEpoch = 0,
    this.codeFocus,
    this.onResendEmptied,
    this.isPhone = true,
    this.shown = 'sms',
    this.wrongCount = 0,
    this.tone = OtpTone.normal,
    this.environment,
    this.destination = '',
    this.onChangeDestination,
    this.customSent,
    this.company,
    this.alert,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    final text = context.myazaText;
    final colors = context.myazaColors;
    final hint = text.bodySmall.copyWith(color: colors.textSecondary);
    final view = engine;
    final locked =
        view == null ? codeUsedUp : view.codeField != CodeFieldState.enabled;
    final title = t(enterCodeKey(alphanumeric: alphanumeric),
        vars: {'codeLength': codeLength});
    final privacy = privateCaption(company);
    final pills = _pills(context);

    // Everything starts at the start edge (user, 2026-12-13).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: UiSpacing.md),
        // The channel's hero beside the title and where to look, on one row.
        Row(
          children: [
            AskHero(
              icon: isPhone ? UiIcons.messageSquare : UiIcons.mail,
              glyph: contactChannelGlyph(
                  isPhone: isPhone,
                  shown: shown,
                  color: colors.primary,
                  size: 26),
            ),
            const SizedBox(width: UiSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(title,
                        key: const Key('contact-code-title'),
                        style: text.heading2),
                  ),
                  const SizedBox(height: UiSpacing.xs),
                  Text(
                    customSent ?? t(codeHintKey(isPhone: isPhone, shown: shown)),
                    key: const Key('contact-code-hint'),
                    style: text.bodyMedium.copyWith(color: colors.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (testModeChipShown(environment)) ...[
          const SizedBox(height: UiSpacing.lg),
          ContactTestModePill(code: testModeCode(codeLength)),
        ],
        const SizedBox(height: UiSpacing.lg),
        Opacity(
          opacity: locked ? 0.5 : 1,
          child: _focusTarget(OtpInput(
            resetToken: '$challengeId/$sendCount',
            length: codeLength,
            style: style,
            enabled: enabled && !locked,
            alphanumeric: alphanumeric,
            tone: tone,
            wrongCount: wrongCount,
            semanticsLabel: title,
            onChanged: onChanged,
            onCompleted: onCompleted,
            // The line under the cells: the delivery status in engine mode,
            // the expiry before it.
            status: view != null
                ? ContactDeliveryStatus(view: view, codeEpoch: codeEpoch)
                : _expiry(context, hint),
          )),
        ),
        // Resend and the other channel as small pills right after the cells,
        // away from Verify code, so neither is pressed by mistake. Engine
        // mode: the row holds the resend control's height when it empties,
        // so nothing under it jumps.
        ConstrainedBox(
          constraints: BoxConstraints(
              minHeight: view == null ? 0 : kMinInteractiveDimension),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Wrap(
              key: const Key('contact-code-actions'),
              spacing: UiSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: pills,
            ),
          ),
        ),
        if (alert case final Widget card) ...[
          const SizedBox(height: UiSpacing.sm),
          KeyedSubtree(key: const Key('contact-code-alert'), child: card),
        ],
        SizedBox(height: alert == null ? UiSpacing.md : UiSpacing.lg),
        AskReasons(
          key: const Key('contact-code-card'),
          reasons: [
            AskReason(
              isPhone ? UiIcons.messageSquare : UiIcons.mail,
              sentDestination(destination, isPhone: isPhone),
              t(sentByKey(isPhone: isPhone, shown: shown)),
              glyph: contactChannelGlyph(
                  isPhone: isPhone, shown: shown, color: colors.primary),
              trailing: onChangeDestination == null
                  ? null
                  : Semantics(
                      label: t(changeNameKey(isPhone: isPhone)),
                      button: true,
                      excludeSemantics: true,
                      onTap: enabled ? onChangeDestination : null,
                      child: UiButton.ghost(
                        key: const Key('contact-code-change'),
                        label: t('contact.codeScreen.change'),
                        fullWidth: false,
                        onPressed: enabled ? onChangeDestination : null,
                      ),
                    ),
            ),
            AskReason(
              UiIcons.lock,
              t('contact.codeScreen.privateTitle'),
              t(privacy.key,
                  vars: privacy.company == null
                      ? null
                      : {'company': privacy.company}),
            ),
          ],
        ),
      ],
    );
  }

  /// The pills under the cells: Resend (the engine's control, or 4.5.0's
  /// resend, which a used-up code's primary already does) and the other
  /// channel.
  List<Widget> _pills(BuildContext context) {
    final t = context.verificationText;
    final view = engine;
    final resend = onResend;
    return [
      if (view != null)
        ContactResendControl(
          view: view,
          busy: !enabled || resendBusy,
          onResend: onEngineResend ?? () {},
          onEmptied: onResendEmptied,
        )
      else if (!codeUsedUp)
        ContactCodePill(
          key: const Key('contact-resend-pill'),
          label: t('contact.code.resend'),
          onTap: resend == null ? null : () => resend(null),
        ),
      if (otherChannel case final String other)
        ContactCodePill(
          key: const Key('contact-other-channel'),
          // WhatsApp: the opt-in's own words, which Core records as shown (QA H3).
          label: other == 'sms' ? t(kTextMeInsteadKey) : kSendCodeOnWhatsapp,
          glyph: other == 'sms' ? ContactPillGlyph.sms : ContactPillGlyph.whatsapp,
          onTap: resend == null ? null : () => resend(other),
        ),
    ];
  }

  Widget _focusTarget(Widget child) => codeFocus == null
      ? child
      : Focus(focusNode: codeFocus, child: child);

  /// The expiry at the start of the row under the cells (4.5.0's panel).
  /// Engine mode shows none: its status line stands there.
  Widget _expiry(BuildContext context, TextStyle hint) {
    // One timer only, the resend countdown: the status line says when the
    // code expires (owner, 2026-12-10).
    if (engine != null) return const SizedBox.shrink();
    if (expiresAt != null) {
      return ExpiryCountdown(expiresAt: expiresAt!, style: hint);
    }
    return Text(context.verificationText('contact.code.expiresSoon'),
        style: hint);
  }
}
