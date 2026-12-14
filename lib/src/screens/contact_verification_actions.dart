import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../widgets/ui_button.dart';
import '../widgets/icons/icons.dart';
import '../i18n/business_variants.dart';
import '../i18n/text_scope.dart';
import 'contact_error_card.dart';
import '../config/whatsapp_optin.dart' show kSendCodeOnWhatsapp;
import '../widgets/whatsapp_icon.dart';
import 'contact_resend_control.dart' show waitingName;

// ─── Contact verification — footer actions ────────────────────────────────────
//
// The error line, the primary submit button, and the optional skip. Lifted out
// of ContactVerificationScreen when the delivery-channel picker joined it, to
// keep that file inside the 200-line limit.

/// The step's one primary button (send, then verify), told apart from the
/// ghost Change buttons in the cards.
const Key kContactPrimaryKey = Key('contact-primary');

class ContactActions extends StatelessWidget {
  /// Null when there is nothing to report.
  final String? error;

  /// A send limit's countdown, shown in place of [error], which is what a
  /// screen reader hears (contact_error_card.dart).
  final String? liveError;

  /// Send-the-code vs verify-the-code: changes only the label and the handler
  /// (and [codeUsedUp] turns verify into "Send a new code").
  final bool hasChallenge;
  final bool isBusy;

  /// Null disables the button (invalid input, or a request in flight).
  final VoidCallback? onSubmit;

  /// Shown only for an optional step.
  final VoidCallback? onSkip;

  /// Drives the closing reassurance line, which differs per channel.
  final bool isPhone;

  /// The current code is used up: the primary action sends a new one.
  final bool codeUsedUp;

  /// A "Send a new code" waiting for the resend (phone code engine): it is
  /// named `{its label}, not available yet`, from the label it shows.
  final bool waiting;

  /// The phone code engine's panel is on screen (the error card's iOS path).
  final bool engine;

  /// Marks the primary button for the focus hand-off (contact_engine_focus).
  final FocusNode? primaryFocus;

  /// The channel chosen on the "Send the code by" row while WhatsApp is on
  /// offer and no code is out, or null. With WhatsApp the button reads
  /// [kSendCodeOnWhatsapp] (Core's words; its press is the opt-in), with SMS
  /// the ordinary "Send code"; a press sends by it ([onChoose], null
  /// disables the button).
  final String? choice;
  final ValueChanged<String>? onChoose;

  const ContactActions({
    super.key,
    required this.error,
    this.liveError,
    required this.hasChallenge,
    required this.isBusy,
    required this.onSubmit,
    required this.onSkip,
    required this.isPhone,
    this.codeUsedUp = false,
    this.waiting = false,
    this.engine = false,
    this.primaryFocus,
    this.choice,
    this.onChoose,
  });

  @override
  Widget build(BuildContext context) {
    final text = context.myazaText;
    final colors = context.myazaColors;
    final t = context.verificationText;
    // ONE label for the visible text and the waiting name. The waiting name
    // holds the visible label, not any ticking time, and the used-up primary
    // has no ticking time in its text: "{label}, not available yet" carries
    // the same label (accepted deviation from a strict WCAG 2.5.3 reading).
    final label = t(!hasChallenge
        ? 'contact.sendCode'
        : codeUsedUp
            ? 'contact.code.sendNew'
            : 'contact.verifyCode');
    final waitingLabel = waiting ? waitingName(t, label) : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null) ...[
          // A tinted error card rather than a line of small text: a wrong or
          // used-up code is the one thing the applicant must notice here.
          const SizedBox(height: UiSpacing.md),
          // A phone first-send refusal is spoken on iOS too (A11Y-09).
          ContactErrorCard(
              error: error!,
              live: liveError,
              engine: engine,
              announceOnIos: isPhone && !hasChallenge),
        ],
        // The chip intro's rhythm on both screens: a large gap above the
        // button (user, 2026-12-13, as React Native).
        const SizedBox(height: UiSpacing.lg),
        if (choice != null && !hasChallenge)
          _focusTarget(_ChoiceButton(
            channel: choice!,
            smsLabel: label,
            isBusy: isBusy,
            onChoose: onChoose,
          ))
        else
          _focusTarget(Semantics(
            button: waitingLabel != null ? true : null,
            enabled: waitingLabel != null ? false : null,
            label: waitingLabel,
            excludeSemantics: waitingLabel != null,
            child: UiButton(
              key: kContactPrimaryKey,
              label: label,
              isLoading: isBusy,
              onPressed: onSubmit,
            ),
          )),
        if (onSkip != null) ...[
          const SizedBox(height: UiSpacing.sm),
          Center(
            child: TextButton(
              onPressed: isBusy ? null : onSkip,
              child: Text(t('contact.skip'),
                  style: text.bodyMedium.copyWith(color: colors.textSecondary)),
            ),
          ),
        ],
        const SizedBox(height: UiSpacing.md),
        // Answers the question the step provokes: an email step is asked "what
        // will you do with my address", a phone step "will this cost me money".
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            UiIcon(
              isPhone ? UiIcons.smartphone : UiIcons.mail,
              size: 12,
              color: colors.textSecondary,
            ),
            const SizedBox(width: UiSpacing.xs),
            Flexible(
              child: Text(
                t(isPhone
                    ? 'contact.phone.footer'
                    : businessKey('contact.email.footer', context.scopedBusinessFlow)),
                style: text.bodySmall.copyWith(color: colors.textSecondary),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _focusTarget(Widget child) => primaryFocus == null
      ? child
      : Focus(focusNode: primaryFocus, child: child);
}

/// The main button while WhatsApp is on offer: what a press sends by. With
/// WhatsApp its label is Core's words, untranslated, and the mark leads it.
class _ChoiceButton extends StatelessWidget {
  final String channel;
  final String smsLabel;
  final bool isBusy;
  final ValueChanged<String>? onChoose;

  const _ChoiceButton({
    required this.channel,
    required this.smsLabel,
    required this.isBusy,
    required this.onChoose,
  });

  @override
  Widget build(BuildContext context) {
    final whatsapp = channel == 'whatsapp';
    final choose = onChoose;
    return MergeSemantics(
      key: const Key('contact-send-choice'),
      child: UiButton(
        key: kContactPrimaryKey,
        label: whatsapp ? kSendCodeOnWhatsapp : smsLabel,
        isLoading: isBusy,
        leadingIcon: whatsapp
            ? WhatsAppIcon(color: context.myazaColors.onPrimary, size: 16)
            : null,
        onPressed: choose == null ? null : () => choose(channel),
      ),
    );
  }
}
