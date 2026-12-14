import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../widgets/background_ask_parts.dart';
import '../widgets/icons/icons.dart';
import '../widgets/phone_number_input.dart' show PhoneNumberInputController;
import '../widgets/ui_alert.dart';

import 'contact_verification_parts.dart';

// ─── Contact verification — destination entry ─────────────────────────────────
//
// The first half of the step, composed as one widget so the screen has a single
// child per phase. Laid out as the code screen is (contact_code_panel.dart;
// user, 2026-12-13, a port of React Native's screens/ContactEntryPanel.tsx):
// the hero (the phone or the envelope) beside the title and what the code is
// for, then the field (Sandbox and Development keep their one test indicator,
// the field's Test data control), then the "Send the code by" row as one
// grouped-card row (contact_send_by.dart). The primary button and the rates
// line follow (contact_verification_actions.dart).

/// The first half of the step: where to send the code, and, when the number's
/// country is offered more than one channel, which one sends it. One widget so the screen composes a single child.
class ContactEntryPanel extends StatelessWidget {
  final bool isPhone;

  /// Entered via submit recovery: the server refused this channel's proof.
  final bool recovery;

  /// The title and the line beside the hero (config/contact_code_screen.dart
  /// contactEntryCopy).
  final ({String title, String intro}) copy;

  final TextEditingController emailController;
  final String defaultCountry;
  final String? geoCountry;

  /// The dial-code countries the phone field offers (empty = every country).
  final List<String> dialCountries;
  final bool enabled;
  final ValueChanged<String> onEmailChanged;
  final void Function(String e164, bool isValid) onPhoneChanged;

  /// The number the phone field opens on (E.164).
  final String? phoneValue;

  /// The "Send the code by" row under the phone field, or null
  /// (contact_send_by.dart).
  final Widget? channelRow;

  /// The phone field's controller, the field's focus and the control at the
  /// end of its label row (ContactDestinationField).
  final PhoneNumberInputController? phoneController;
  final FocusNode? focusNode;
  final Widget? labelAccessory;

  const ContactEntryPanel({
    super.key,
    required this.isPhone,
    required this.copy,
    required this.emailController,
    required this.defaultCountry,
    required this.enabled,
    required this.onEmailChanged,
    required this.onPhoneChanged,
    this.recovery = false,
    this.channelRow,
    this.phoneValue,
    this.phoneController,
    this.focusNode,
    this.labelAccessory,
    this.geoCountry,
    this.dialCountries = const [],
  });

  @override
  Widget build(BuildContext context) {
    final text = context.myazaText;
    final colors = context.myazaColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: UiSpacing.md),
        // The hero beside the title and its line, on one row, as on the code
        // screen.
        Row(
          children: [
            AskHero(icon: isPhone ? UiIcons.smartphone : UiIcons.mail),
            const SizedBox(width: UiSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(copy.title,
                        key: const Key('contact-entry-title'),
                        style: text.heading2),
                  ),
                  const SizedBox(height: UiSpacing.xs),
                  Text(copy.intro,
                      key: const Key('contact-entry-intro'),
                      style:
                          text.bodyMedium.copyWith(color: colors.textSecondary)),
                ],
              ),
            ),
          ],
        ),
        if (recovery) ...[
          const SizedBox(height: UiSpacing.lg),
          UiAlert(
            variant: UiAlertVariant.warning,
            title: context.verificationText('contact.recovery.title'),
            message: context.verificationText(
                isPhone ? 'contact.phone.recovery' : 'contact.email.recovery'),
          ),
        ],
        const SizedBox(height: UiSpacing.lg),
        ContactDestinationField(
          phoneValue: phoneValue,
          isPhone: isPhone,
          emailController: emailController,
          defaultCountry: defaultCountry,
          geoCountry: geoCountry,
          dialCountries: dialCountries,
          enabled: enabled,
          onEmailChanged: onEmailChanged,
          onPhoneChanged: onPhoneChanged,
          phoneController: phoneController,
          focusNode: focusNode,
          labelAccessory: labelAccessory,
        ),
        if (channelRow != null) ...[
          const SizedBox(height: UiSpacing.lg),
          channelRow!,
        ],
      ],
    );
  }
}
