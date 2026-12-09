import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../i18n/text_scope.dart';
import '../../widgets/ui_input.dart';
import '../../widgets/icons/icons.dart';
import '../../widgets/ui_spinner.dart';

/// The minimum a query must reach before either backend is asked. Below it the
/// answer is noise and the request is wasted.
const int kAddressSearchMinQuery = 3;

/// The AUTOCOMPLETE backend's field: typing IS the request, so it carries a
/// leading search icon and a trailing spinner while a details call resolves.
class AddressAutocompleteField extends StatelessWidget {
  final TextEditingController controller;
  final bool busy;
  final ValueChanged<String> onChanged;

  const AddressAutocompleteField({
    super.key,
    required this.controller,
    required this.busy,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    return Semantics(
      textField: true,
      label: context.verificationText('address.search.label'),
      child: UiInput(
        controller: controller,
        hint: context.verificationText('address.search.placeholder'),
        autofocus: true,
        autocorrect: false,
        textInputAction: TextInputAction.search,
        onChanged: onChanged,
        prefix: UiIcon(UiIcons.search, size: 16, color: colors.textSecondary),
        suffix: busy
            ? SizedBox(
                width: 16,
                height: 16,
                child: UiSpinner(strokeWidth: 2, color: colors.textSecondary),
              )
            : null,
      ),
    );
  }
}

/// The BASIC backend's field: explicit submit only, so a search button sits
/// beside the input and is disabled below the minimum query length.
///
/// A separate widget from the autocomplete field because the two are different
/// contracts, not two styles: the basic source forbids per-keystroke calls, so
/// there is deliberately no way to fire one from typing here.
class AddressBasicSearchField extends StatefulWidget {
  final TextEditingController controller;
  final bool busy;
  final VoidCallback onSubmit;

  const AddressBasicSearchField({
    super.key,
    required this.controller,
    required this.busy,
    required this.onSubmit,
  });

  @override
  State<AddressBasicSearchField> createState() =>
      _AddressBasicSearchFieldState();
}

class _AddressBasicSearchFieldState extends State<AddressBasicSearchField> {
  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final ready =
        widget.controller.text.trim().length >= kAddressSearchMinQuery;
    final enabled = ready && !widget.busy;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Semantics(
            textField: true,
            label: context.verificationText('address.search.label'),
            child: UiInput(
              controller: widget.controller,
              hint: context.verificationText('address.search.placeholder'),
              autocorrect: false,
              textInputAction: TextInputAction.search,
              // Rebuilt on every keystroke only so the button's enabled state
              // tracks the query; nothing is requested until submit.
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => widget.onSubmit(),
            ),
          ),
        ),
        const SizedBox(width: UiSpacing.sm),
        Semantics(
          button: true,
          label: context.verificationText('address.search.button'),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: enabled ? widget.onSubmit : null,
              borderRadius: BorderRadius.circular(UiRadius.sm),
              child: Container(
                width: UiSizing.inputHeight,
                height: UiSizing.inputHeight,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.all(color: colors.border),
                  borderRadius: BorderRadius.circular(UiRadius.sm),
                ),
                child: widget.busy
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: UiSpinner(strokeWidth: 2, color: colors.primary),
                      )
                    : UiIcon(UiIcons.search,
                        size: 18,
                        color: enabled ? colors.primary : colors.gray400),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
