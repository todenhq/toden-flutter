import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/bank_account.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../widgets/bank_logo.dart';
import '../widgets/ui_field.dart';
import '../widgets/ui_input.dart';
import '../widgets/ui_select.dart';

// The bank account step's controls: one field drawn from the server's
// description of it (config/bank_account.dart BankAccountField), a number,
// some text or a choice, and the searchable bank picker with each bank's logo.
// Mirrors the RN SDK's screens/BankAccountFieldInput.tsx.

class BankAccountFieldInput extends StatefulWidget {
  final BankAccountField field;
  final String value;
  final String? error;
  final ValueChanged<String> onChanged;

  const BankAccountFieldInput({
    super.key,
    required this.field,
    required this.value,
    required this.error,
    required this.onChanged,
  });

  @override
  State<BankAccountFieldInput> createState() => _BankAccountFieldInputState();
}

class _BankAccountFieldInputState extends State<BankAccountFieldInput> {
  late final TextEditingController _controller = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = widget.field;
    final text = context.myazaText;
    if (field.kind == BankAccountFieldKind.select) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Every field of the account is needed: plain labels, "Required"
          // only spoken.
          UiFieldLabel(field.labelIn(context.verificationText), required: true),
          const SizedBox(height: UiSpacing.sm),
          UiSelect<String>(
            value: widget.value.isEmpty ? null : widget.value,
            hint: bankAccountSelectHint(field, context.verificationText),
            sheetTitle: field.labelIn(context.verificationText),
            options: [for (final o in field.options) UiSelectOption(value: o.value, label: o.label)],
            onChanged: widget.onChanged,
          ),
          if (widget.error != null) ...[
            const SizedBox(height: UiSpacing.xs),
            Text(widget.error!, style: text.bodySmall.copyWith(color: UiColors.error)),
          ],
        ],
      );
    }
    final digits = field.kind == BankAccountFieldKind.digits;
    return UiInput(
      label: field.labelIn(context.verificationText),
      required: true,
      controller: _controller,
      hint: field.placeholder,
      helperText: field.hint,
      errorText: widget.error,
      keyboardType: digits ? TextInputType.number : TextInputType.text,
      textCapitalization: digits ? TextCapitalization.none : TextCapitalization.characters,
      autocorrect: false,
      // Room for the spaces and dashes people type in long numbers.
      maxLength: field.maxLength != null ? field.maxLength! + 6 : null,
      inputFormatters: digits ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9\s-]'))] : null,
      onChanged: widget.onChanged,
    );
  }
}

/// The bank picker: every bank of the country, searchable, each with its logo.
class BankSelect extends StatelessWidget {
  /// Null while loading.
  final List<Bank>? banks;
  final String value;
  final ValueChanged<String> onChanged;

  const BankSelect({super.key, required this.banks, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final list = banks;
    final t = context.verificationText;
    return UiSelect<String>(
      value: value.isEmpty ? null : value,
      hint: t(list == null ? 'bankAccount.bank.loading' : 'bankAccount.bank.placeholder'),
      sheetTitle: t('bankAccount.bankSheetTitle'),
      searchable: true,
      enabled: list != null && list.isNotEmpty,
      options: [
        for (final b in list ?? const <Bank>[])
          UiSelectOption(
            value: b.code,
            label: b.name,
            // Keyed by bank, so a logo that failed for one bank does not hide the next one's.
            leading: BankLogo(key: ValueKey('logo:${b.code}'), logo: b.logo, color: b.logoColor),
            selectedLeading: BankLogo(key: ValueKey('field:${b.code}'), logo: b.logo, color: b.logoColor, size: 32),
          ),
      ],
      onChanged: onChanged,
    );
  }
}
