import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../widgets/ui_input.dart';
import '../widgets/phone_number_input.dart';
import '../widgets/test_data_picker.dart' show LabelWithAccessory;
import '../i18n/business_variants.dart';
import '../i18n/text_scope.dart';

// The code panel moved to its own file with the phone code engine; kept
// reachable from here for every existing import.
export 'contact_code_panel.dart';

// ─── Contact verification — presentational parts ──────────────────────────────
//
// The two panels the contact step swaps between: destination entry here, code
// entry in contact_code_panel.dart. Split out of
// contact_verification_screen.dart to keep both files inside the 200-line
// limit; the screen owns all state and API calls. The already-verified panel
// lives in contact_verification_verified.dart.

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

  /// Fills the phone field from above and reports its dial-code country.
  final PhoneNumberInputController? phoneController;

  /// The field's focus (the email box, or the phone number's box).
  final FocusNode? focusNode;

  /// At the end of the label row: the tester's Test data, in Sandbox and
  /// Development (widgets/test_contacts_picker.dart).
  final Widget? labelAccessory;

  const ContactDestinationField({
    super.key,
    required this.isPhone,
    required this.emailController,
    required this.defaultCountry,
    required this.enabled,
    required this.onEmailChanged,
    required this.onPhoneChanged,
    this.phoneValue,
    this.phoneController,
    this.focusNode,
    this.labelAccessory,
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
        LabelWithAccessory(
          label: Text(
              context.verificationText(businessKey(
                  isPhone ? 'contact.phone.label' : 'contact.email.label',
                  context.scopedBusinessFlow)),
              style: text.label),
          accessory: labelAccessory,
        ),
        const SizedBox(height: UiSpacing.xs),
        if (isPhone)
          PhoneNumberInput(
            value: phoneValue,
            defaultCountry: defaultCountry,
            geoCountry: geoCountry,
            countries: dialCountries,
            onChanged: onPhoneChanged,
            controller: phoneController,
            focusNode: focusNode,
          )
        else
          UiInput(
            controller: emailController,
            focusNode: focusNode,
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
