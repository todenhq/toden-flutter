import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/company_types.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../providers/verification_provider.dart';
import '../widgets/ui_field_input.dart';
import '../widgets/ui_select.dart';

// ─── The company type, as a choice of the register country's own types ──────
//
// Where the country has a catalogue of company types, the field is the select
// the rest of the form uses, listing them in their own names plus "Other",
// which opens a text box for anything else. Where it has none, or the
// catalogue is unreachable, it is the plain text box. Split from
// business_company_info_fields.dart (200-line rule); the rules live in
// config/company_types.dart. Mirrors the web and RN SDKs' CompanyTypeField.

// A list this long is easier to type into than to scroll.
const int _searchFrom = 8;

class BusinessCompanyTypeField extends ConsumerStatefulWidget {
  /// The company's register country.
  final String country;

  /// Holds the company type; the picker writes a chosen label into it.
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  /// The types to offer, instead of reading the country's (tests).
  final List<String>? types;

  const BusinessCompanyTypeField({
    super.key,
    required this.country,
    required this.controller,
    required this.onChanged,
    this.types,
  });

  @override
  ConsumerState<BusinessCompanyTypeField> createState() =>
      _BusinessCompanyTypeFieldState();
}

class _BusinessCompanyTypeFieldState
    extends ConsumerState<BusinessCompanyTypeField> {
  List<String> _types = const [];
  bool _otherChosen = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(BusinessCompanyTypeField old) {
    super.didUpdateWidget(old);
    if (old.country != widget.country || old.types != widget.types) _load();
  }

  void _load() {
    final given = widget.types;
    if (given != null) {
      _types = given;
      return;
    }
    final country = widget.country;
    _types = const [];
    final api = ref.read(kYCNotifierProvider.notifier).api;
    loadCompanyTypes(api.businessCompanyTypes, country).then((types) {
      if (mounted && widget.country == country) setState(() => _types = types);
    });
  }

  void _write(String value) {
    widget.controller.text = value;
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    final placeholder = t('business.companyInfo.companyType.placeholder');
    final value = widget.controller.text;
    // Bare in the field's box (widgets/ui_field.dart), which carries the
    // label, the pill and the states.
    Widget textBox({required bool other}) => UiFieldInput(
          controller: widget.controller,
          hint: placeholder,
          textCapitalization: TextCapitalization.words,
          autocorrect: false,
          autofocus: other && _otherChosen,
          // In the box under the picker, a tap on the box still opens the
          // picker; this box is named on its own.
          activatedByBox: !other,
          semanticLabel:
              other ? t('business.companyInfo.companyType.label') : null,
          onChanged: (v) {
            // Typing keeps "Other" chosen, even text that spells a listed type.
            if (other && !_otherChosen) setState(() => _otherChosen = true);
            widget.onChanged(v);
          },
        );

    if (_types.isEmpty) return textBox(other: false);
    final selection = companyTypeSelection(value, _types, _otherChosen);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        UiSelect<String>(
          value: selection,
          sheetTitle: t('business.companyInfo.companyType.label'),
          searchable: _types.length >= _searchFrom,
          options: [
            for (final type in _types) UiSelectOption(value: type, label: type),
            UiSelectOption(
              value: companyTypeOther,
              label: t('business.companyInfo.companyType.other'),
            ),
          ],
          onChanged: (option) {
            final next = companyTypeAfterPick(option, value, _types);
            setState(() => _otherChosen = next.other);
            if (next.value != value) _write(next.value);
          },
        ),
        if (selection == companyTypeOther)
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                  top: BorderSide(
                      color: context.myazaColors.border, width: 0)),
            ),
            child: textBox(other: true),
          ),
      ],
    );
  }
}
