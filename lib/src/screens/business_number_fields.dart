import 'package:flutter/material.dart';

import '../config/business.dart';
import '../config/registration_hint.dart';
import '../config/theme.dart';
import '../widgets/ui_field.dart';
import '../widgets/ui_field_input.dart';
import '../i18n/text_scope.dart';

// The registration number and the registered name. Shared by the first screen
// of the business step (when the number IS the question: search off, refused
// or "enter the number") and the second, where the register's answer is
// confirmed. Mirrors the web and RN SDKs. Labels follow the step's one
// convention (widgets/ui_field.dart): the number is always required, so its
// label is plain; the name is plain when required and carries the "Optional"
// pill otherwise.

class BusinessNumberFields extends StatelessWidget {
  final BusinessProduct productDef;
  final RegistrationHint regHint;
  final bool numberValid;
  final bool formatOk;
  final bool showName;
  final bool requireName;
  final TextEditingController regCtrl;
  final TextEditingController nameCtrl;
  final void Function(String key, String value) onChanged;

  const BusinessNumberFields({
    super.key,
    required this.productDef,
    required this.regHint,
    required this.numberValid,
    required this.formatOk,
    required this.showName,
    required this.requireName,
    required this.regCtrl,
    required this.nameCtrl,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    final isTin = productDef.input == BusinessProductInput.tin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The format error waits until the person leaves the box (UiField):
        // "RC2" is not wrong, it is unfinished. The registry tip holds the
        // line until then.
        UiField(
          label: isTin
              ? productDef.inputLabelIn(t)
              : t('business.details.registrationNumberLabel'),
          hint: regHint.tip,
          error: regCtrl.text.trim().isNotEmpty && !numberValid
              ? (!formatOk && regHint.formatError != null
                  ? regHint.formatError
                  : t(isTin
                      ? 'business.details.invalidTin'
                      : 'business.details.invalidRegistrationNumber'))
              : null,
          prefilled: regCtrl.text.trim().isNotEmpty,
          child: UiFieldInput(
            controller: regCtrl,
            hint: regHint.placeholder,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            onChanged: (v) => onChanged('registrationNumber', v),
          ),
        ),
        if (showName) ...[
          const SizedBox(height: UiSpacing.md),
          UiField(
            label: t('business.details.nameLabel'),
            optionalTag: requireName ? null : t('business.optional'),
            child: UiFieldInput(
              controller: nameCtrl,
              hint: t('business.details.namePlaceholder'),
              autocorrect: false,
              autofillHints: const [AutofillHints.organizationName],
              onChanged: (v) => onChanged('registrationName', v),
            ),
          ),
        ],
      ],
    );
  }
}
