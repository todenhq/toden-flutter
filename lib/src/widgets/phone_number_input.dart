import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/dial_codes.g.dart';
import '../config/phone_seed.dart';
import '../config/theme.dart';
import 'country_flag.dart';
import 'dial_code_picker.dart';
import 'ui_input.dart';
import 'ui_field.dart';
import 'ui_field_input.dart';
import 'icons/icons.dart';

// ─── Phone number input ───────────────────────────────────────────────────────
//
// Dial-code country picker + national number → E.164. A pragmatic port of the
// web SDK's libphonenumber-backed input: the picker uses the generated dial-code
// table; formatting and validity come from the country's numbering plan (the
// pure helpers in config/phone_seed.dart). Emits `(e164, isValid)`.

typedef PhoneChanged = void Function(String e164, bool isValid);

/// Lets the field's owner put a whole number in it, dial-code country
/// included, and know which dial-code country it is on (the tester's Test
/// data on the contact step lists numbers for that country). Attach it with
/// [PhoneNumberInput.controller]; [country] is reported once the field is
/// built and whenever the country changes, always after the frame.
class PhoneNumberInputController extends ChangeNotifier {
  String? _country;
  void Function(String e164, String? country)? _fill;

  /// The field's dial-code country (ISO-2), or null before it is built.
  String? get country => _country;

  /// Puts [e164] in the field as if typed: the dial code switches to
  /// [country] when given and on offer (else the number's own), the national
  /// digits are formatted, and the field emits the new value and validity.
  void fill(String e164, {String? country}) => _fill?.call(e164, country);

  void _report(String country) {
    if (country == _country) return;
    _country = country;
    notifyListeners();
  }
}

class PhoneNumberInput extends StatefulWidget {
  /// Initial dial-code country (ISO-2). Falls back to NG if unknown.
  final String defaultCountry;
  final PhoneChanged onChanged;

  /// The current E.164 value, when the OWNER holds one (e.g. the register's
  /// phone number prefilled into the business form). The widget displays it —
  /// a prefill the applicant cannot SEE is a value they cannot correct — and
  /// re-seeds itself when it changes under it (a register prefill landing, or
  /// a company change clearing it). The widget's own keystrokes never loop
  /// back through this.
  final String? value;

  /// The contact-verification step autofocuses (the phone IS the screen);
  /// a phone sitting mid-form must not steal focus from the fields above it.
  final bool autofocus;

  /// The visitor's IP country. Pinned to the top of the picker and tagged, so
  /// a guess we made on their behalf is visible AS a guess and one tap away
  /// rather than buried at its alphabetical position. Mirrors the web SDK.
  final String? geoCountry;

  /// The dial-code countries on offer (ISO-2), the workflow's choice; null or
  /// empty offers every country. With one, its code is shown fixed, with no
  /// picker. Mirrors the web SDK's PhoneNumberInput `countries`.
  final List<String>? countries;

  /// Fills the field from above and reports its dial-code country.
  final PhoneNumberInputController? controller;

  /// The number box's focus, for an owner that gives it back (after the Test
  /// data sheet closes). The standalone field only: inside a UiField the
  /// field's own box owns focus.
  final FocusNode? focusNode;

  const PhoneNumberInput({
    super.key,
    required this.defaultCountry,
    required this.onChanged,
    this.value,
    this.autofocus = true,
    this.geoCountry,
    this.countries,
    this.controller,
    this.focusNode,
  });

  @override
  State<PhoneNumberInput> createState() => _PhoneNumberInputState();
}

class _PhoneNumberInputState extends State<PhoneNumberInput> {
  late String _iso;
  String _national = '';
  String? _lastEmitted;
  final _controller = TextEditingController();

  /// The countries on offer, or null for every one.
  List<String>? get _offered => phoneDialCountries(widget.countries);

  @override
  void initState() {
    super.initState();
    _iso = phoneStartCountry(widget.defaultCountry, _offered);
    if ((widget.value ?? '').isNotEmpty) _seedFrom(widget.value!);
    widget.controller?._fill = _fillFrom;
    _reportCountry();
  }

  /// Tells the controller the country after the frame: its listeners may
  /// rebuild the owner, which cannot happen mid-build.
  void _reportCountry() {
    final controller = widget.controller;
    if (controller == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(widget.controller, controller)) controller._report(_iso);
    });
  }

  /// A whole number put in from above ([PhoneNumberInputController.fill]):
  /// shown, and emitted as if typed.
  void _fillFrom(String e164, String? country) {
    final offered = _offered;
    final iso = country?.toUpperCase();
    if (iso != null && kDialCodes.containsKey(iso) && (offered == null || offered.contains(iso))) {
      _iso = iso;
    }
    _seedFrom(e164);
    _emit();
    _reportCountry();
  }

  @override
  void didUpdateWidget(PhoneNumberInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only an EXTERNAL change re-seeds: our own emit comes straight back as
    // the new `value`, and re-seeding on that would fight the formatter
    // mid-keystroke.
    if (!identical(widget.controller, oldWidget.controller)) {
      if (oldWidget.controller?._fill == _fillFrom) oldWidget.controller?._fill = null;
      widget.controller?._fill = _fillFrom;
      _reportCountry();
    }
    final incoming = widget.value ?? '';
    if (incoming != (oldWidget.value ?? '') && incoming != _lastEmitted) {
      _seedFrom(incoming);
      _reportCountry();
    }
    // The list can arrive after the field (a workflow resolved late): keep
    // the chosen code inside it.
    final offered = _offered;
    if (offered != null && !offered.contains(_iso)) {
      setState(() => _iso = offered.first);
      _onTyped(_controller.text);
      _reportCountry();
    }
  }

  /// Display a value handed down from above: split an E.164 into dial code +
  /// national digits (see [splitPhoneSeed]), or show bare digits as national.
  void _seedFrom(String raw) {
    final seed = splitPhoneSeed(raw, _iso);
    // A supplied number's own country wins, while the workflow offers it.
    final offered = _offered;
    if (seed.iso != null && (offered == null || offered.contains(seed.iso))) {
      _iso = seed.iso!;
    }
    final formatted = seed.digits.isEmpty ? '' : _format(seed.digits);
    _controller.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
    _national = formatted;
    if (mounted) setState(() {});
  }

  String get _dial => kDialCodes[_iso] ?? '234';

  /// Emits the E.164 value with REAL validity from the numbering plan.
  void _emit() {
    final digits = _national.replaceAll(RegExp(r'\D'), '');
    final e164 = phoneE164(digits, _iso);
    _lastEmitted = e164;
    widget.onChanged(e164, phoneDigitsValid(digits, _iso));
  }

  String _format(String raw) => formatNationalDigits(raw, _iso);

  Future<void> _pickCountry() async {
    final picked = await showDialCodePicker(
      context,
      _iso,
      pinned: widget.geoCountry,
      codes: _offered,
    );
    if (picked != null && picked != _iso) {
      setState(() => _iso = picked);
      // Regroup the existing digits for the new country's plan.
      _onTyped(_controller.text);
      _reportCountry();
    }
  }

  @override
  void dispose() {
    if (widget.controller?._fill == _fillFrom) widget.controller?._fill = null;
    _controller.dispose();
    super.dispose();
  }

  /// Re-formats the field in place. The caret is parked at the end: this field
  /// is typed left-to-right, and separators shift on nearly every keystroke, so
  /// tracking an interior caret would fight the formatter more than it helps.
  void _onTyped(String value) {
    final formatted = _format(value);
    if (formatted != _controller.text) {
      _controller.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
    _national = formatted;
    _emit();
  }

  // A phone number reads left to right in every language, dialling code
  // first, so the field keeps that order in a right-to-left flow.
  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.ltr,
        child: _field(context),
      );

  Widget _field(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;

    // One country on offer: nothing to choose, so its code is shown fixed.
    final offered = _offered;
    final fixed = offered != null && offered.length == 1;
    if (UiFieldScope.maybeOf(context) != null) return _inFieldBox(fixed);
    if (fixed) {
      return Row(
        children: [
          Semantics(
            label: '$_iso +$_dial',
            excludeSemantics: true,
            child: Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: colors.backgroundSecondary.withValues(alpha: 0.4),
                border: Border.all(color: colors.border),
                borderRadius: BorderRadius.circular(UiRadius.md),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  UiCountryFlag(country: _iso, size: 22),
                  const SizedBox(width: 6),
                  Text('+$_dial', style: text.label),
                ],
              ),
            ),
          ),
          const SizedBox(width: UiSpacing.sm),
          Expanded(child: _numberField()),
        ],
      );
    }

    return Row(
      children: [
        InkWell(
          onTap: _pickCountry,
          borderRadius: BorderRadius.circular(UiRadius.md),
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: UiSpacing.sm),
            decoration: BoxDecoration(
              border: Border.all(color: colors.border),
              borderRadius: BorderRadius.circular(UiRadius.md),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                UiCountryFlag(country: _iso, size: 22),
                const SizedBox(width: UiSpacing.xs),
                Text('+$_dial', style: text.label),
                const SizedBox(width: UiSpacing.xs),
                UiIcon(UiIcons.chevronDown, size: 14, color: colors.textMuted),
              ],
            ),
          ),
        ),
        const SizedBox(width: UiSpacing.sm),
        Expanded(child: _numberField()),
      ],
    );
  }

  /// Inside a UiField: the dial code and the number share the field's box, a
  /// hairline between them (the web SDK's phone field in its Field).
  Widget _inFieldBox(bool fixed) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final dialCode = Container(
      height: UiSizing.inputHeight - 2,
      padding: const EdgeInsetsDirectional.only(end: 12),
      decoration: BoxDecoration(
        border: BorderDirectional(
          // Width 0 is a hairline: one physical pixel.
          end: BorderSide(color: colors.border, width: 0),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          UiCountryFlag(country: _iso, size: 22),
          const SizedBox(width: 6),
          Text('+$_dial', style: text.input),
          if (!fixed) ...[
            const SizedBox(width: UiSpacing.xs),
            UiIcon(UiIcons.chevronDown, size: 14, color: colors.textMuted),
          ],
        ],
      ),
    );
    return Row(
      children: [
        fixed
            ? Semantics(
                label: '$_iso +$_dial',
                excludeSemantics: true,
                child: dialCode,
              )
            : InkWell(onTap: _pickCountry, child: dialCode),
        const SizedBox(width: 12),
        Expanded(
          child: UiFieldInput(
            controller: _controller,
            hint: '803 123 4567',
            keyboardType: TextInputType.phone,
            // Digits only, but spaces the formatter inserts must survive.
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')),
            ],
            autofocus: widget.autofocus,
            onChanged: _onTyped,
          ),
        ),
      ],
    );
  }

  Widget _numberField() => UiInput(
        controller: _controller,
        focusNode: widget.focusNode,
        hint: '803 123 4567',
        keyboardType: TextInputType.phone,
        // Digits only, but spaces the formatter inserts must survive.
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')),
        ],
        autofocus: widget.autofocus,
        onChanged: _onTyped,
      );
}

/// The dial-code countries a workflow offers, upper case and known to the
/// dial-code table; null when it offers every country (absent or empty).
List<String>? phoneDialCountries(List<String>? countries) {
  if (countries == null || countries.isEmpty) return null;
  final known = [
    for (final c in countries)
      if (kDialCodes.containsKey(c.toUpperCase())) c.toUpperCase(),
  ];
  return known.isEmpty ? null : known;
}

/// Where the phone field starts: [preferred] when it is on offer, else
/// Nigeria when that is, else the first country offered.
String phoneStartCountry(String preferred, List<String>? offered) {
  final up = preferred.toUpperCase();
  bool onOffer(String c) => kDialCodes.containsKey(c) && (offered == null || offered.contains(c));
  if (onOffer(up)) return up;
  if (onOffer('NG')) return 'NG';
  return offered?.first ?? 'NG';
}
