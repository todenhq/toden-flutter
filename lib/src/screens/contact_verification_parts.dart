import 'package:flutter/material.dart';

import '../config/contact_verification.dart';
import '../config/theme.dart';
import '../widgets/expiry_countdown.dart';
import '../widgets/ui_input.dart';
import '../widgets/otp_input.dart';
import '../widgets/phone_number_input.dart';
import 'contact_verification_channel.dart';
import '../i18n/business_variants.dart';
import '../i18n/text_scope.dart';

// ─── Contact verification — presentational parts ──────────────────────────────
//
// The two panels the contact step swaps between: destination entry and code
// entry. Split out of contact_verification_screen.dart to keep both files
// inside the 200-line limit; the screen owns all state and API calls. The
// already-verified panel lives in contact_verification_verified.dart.

/// Destination entry — an email field or the E.164 phone input.
class ContactDestinationField extends StatelessWidget {
  final bool isPhone;
  final TextEditingController emailController;
  final String defaultCountry;

  /// The visitor's IP country, pinned to the top of the dial-code picker.
  final String? geoCountry;
  final bool enabled;
  final ValueChanged<String> onEmailChanged;
  final void Function(String e164, bool isValid) onPhoneChanged;

  /// The number the phone field opens on (E.164), e.g. the one the organisation passed.
  final String? phoneValue;

  const ContactDestinationField({
    super.key,
    required this.isPhone,
    required this.emailController,
    required this.defaultCountry,
    required this.enabled,
    required this.onEmailChanged,
    required this.onPhoneChanged,
    this.phoneValue,
    this.geoCountry,
    this.dialCountries = const [],
  });

  /// The dial-code countries the phone field offers (empty = every country).
  final List<String> dialCountries;

  @override
  Widget build(BuildContext context) {
    final text = context.myazaText;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
            context.verificationText(businessKey(
                isPhone ? 'contact.phone.label' : 'contact.email.label',
                context.scopedBusinessFlow)),
            style: text.label),
        const SizedBox(height: UiSpacing.xs),
        if (isPhone)
          PhoneNumberInput(
            value: phoneValue,
            defaultCountry: defaultCountry,
            geoCountry: geoCountry,
            countries: dialCountries,
            onChanged: onPhoneChanged,
          )
        else
          UiInput(
            controller: emailController,
            hint: context.verificationText('contact.email.placeholder'),
            keyboardType: TextInputType.emailAddress,
            autofocus: true,
            readOnly: !enabled,
            onChanged: onEmailChanged,
          ),
      ],
    );
  }
}

/// Code entry — the OTP field plus the expiry hint and resend action.
class ContactCodePanel extends StatelessWidget {
  final int codeLength;
  final OtpInputStyle style;
  final bool enabled;

  /// Letters as well as digits (config `alphanumericCode`).
  final bool alphanumeric;

  /// Remounts the OTP field (clearing typed digits) when the challenge changes,
  /// so a resend never leaves the previous code on screen.
  final String challengeId;

  /// Counts the codes sent, and remounts the field with each one too, so a
  /// new code always starts from an empty field even if the challenge id
  /// were reused.
  final int sendCount;

  /// The current code is used up: the field is read-only and dimmed until a
  /// new code is sent.
  final bool codeUsedUp;

  /// When the code stops being valid — drives the live countdown. Null falls
  /// back to static copy.
  final DateTime? expiresAt;

  final ValueChanged<String> onChanged;
  final ValueChanged<String> onCompleted;

  /// Resend the code. Called with null to reuse the current channel, or with a
  /// channel to switch first — a code that never arrives is usually a channel
  /// problem rather than a typo.
  final void Function(String? switchTo)? onResend;

  /// The channel NOT in use, when the workflow offers a second one. Null hides
  /// the switch-channel action.
  final String? otherChannel;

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
  });

  @override
  Widget build(BuildContext context) {
    final text = context.myazaText;
    final colors = context.myazaColors;
    final hint = text.bodySmall.copyWith(color: colors.textSecondary);

    // No "enter the code we sent to …" line here: the sheet header carries it
    // (see verification_widget), matching the web SDK. Two copies drifted apart.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Opacity(
          opacity: codeUsedUp ? 0.5 : 1,
          child: OtpInput(
            key: ValueKey('$challengeId/$sendCount'),
            length: codeLength,
            style: style,
            enabled: enabled && !codeUsedUp,
            alphanumeric: alphanumeric,
            onChanged: onChanged,
            onCompleted: onCompleted,
          ),
        ),
        const SizedBox(height: UiSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: expiresAt == null
                  ? Text(context.verificationText('contact.code.expiresSoon'),
                      style: hint)
                  : ExpiryCountdown(expiresAt: expiresAt!, style: hint),
            ),
            TextButton(
              onPressed: onResend == null ? null : () => onResend!(null),
              child: Text(
                context.verificationText('contact.code.resend'),
                style: hint.copyWith(
                  fontWeight: FontWeight.w600,
                  color:
                      onResend == null ? colors.textSecondary : colors.primary,
                ),
              ),
            ),
          ],
        ),
        if (otherChannel != null)
          Center(
            child: TextButton(
              onPressed:
                  onResend == null ? null : () => onResend!(otherChannel),
              child: Text(
                context.verificationText('contact.code.otherChannel', vars: {
                  'channel':
                      channelLabel(otherChannel!, context.verificationText),
                }),
                textAlign: TextAlign.center,
                style: hint,
              ),
            ),
          ),
      ],
    );
  }
}
