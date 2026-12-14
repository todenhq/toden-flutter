import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/id_types.dart';
import '../config/test_ids.dart';
import '../config/verification_config.dart';
import '../config/theme.dart';
import '../providers/verification_provider.dart';
import '../providers/step_order.dart';
import '../services/validators.dart';
import '../widgets/ui_button.dart';
import '../widgets/ui_field.dart';
import '../widgets/ui_input.dart';
import '../widgets/test_ids_picker.dart';
import '../i18n/text_scope.dart';
import '../i18n/translate.dart' show TextFn;

// ─── ID input screen ──────────────────────────────────────────────────────────

class IdInputScreen extends ConsumerStatefulWidget {
  const IdInputScreen({super.key});

  @override
  ConsumerState<IdInputScreen> createState() => _IdInputScreenState();
}

class _IdInputScreenState extends ConsumerState<IdInputScreen> {
  late final TextEditingController _idCtrl;
  final FocusNode _idFocus = FocusNode();
  String? _idError;

  /// The tester's test IDs for this ID type (config/test_ids.dart); empty
  /// outside Sandbox and Development and until the server answers.
  List<SandboxTestId> _testIds = const [];

  @override
  void initState() {
    super.initState();
    // No OCR pre-fill — for number-only IDs (BVN, NIN, vNIN) the user
    // always types the number manually.
    final s = ref.read(kYCNotifierProvider);
    _idCtrl = TextEditingController(text: s.idNumber ?? '');
    _loadTestIds();
  }

  bool get _numberOnly => _idType?.requiresDocumentCapture == false;

  void _loadTestIds() {
    final idType = _idType;
    final environment = ref.read(kYCNotifierProvider).serverConfig.environment;
    if (idType == null || !_numberOnly || !testIdsOffered(environment)) return;
    loadTestIds(ref.read(kYCNotifierProvider.notifier).api, _country, idType.key).then((rows) {
      if (mounted) setState(() => _testIds = rows);
    });
  }

  /// A picked test ID goes in as if typed: through the field's own formatters.
  void _fillTestId(String number) {
    final idType = _idType;
    final formatters = idType == null ? null : _inputFormatters(idType.key);
    var value = TextEditingValue(text: number, selection: TextSelection.collapsed(offset: number.length));
    for (final f in formatters ?? const <TextInputFormatter>[]) {
      value = f.formatEditUpdate(_idCtrl.value, value);
    }
    _idCtrl.value = value;
    _onIdChanged(value.text);
  }

  @override
  void dispose() {
    _idCtrl.dispose();
    _idFocus.dispose();
    super.dispose();
  }

  VerificationConfig get _config => ref.read(verificationConfigProvider);
  IdTypeConfig? get _idType => ref.read(kYCNotifierProvider).selectedIdType;
  String get _country =>
      effectiveCountry(_config, ref.read(kYCNotifierProvider));

  void _onIdChanged(String value) {
    final idType = _idType;
    if (idType == null) return;
    final result = validateIdNumber(value.trim(), _country, idType.key);
    setState(() {
      _idError = (result.isValid || value.trim().isEmpty)
          ? null
          : result.errorIn(context.verificationText);
    });
  }

  bool get _canSubmit {
    final val = _idCtrl.text.trim();
    final idType = _idType;
    if (val.isEmpty || idType == null) return false;
    return validateIdNumber(val, _country, idType.key).isValid;
  }

  TextInputType _keyboardType(String key) => switch (key) {
        'bvn' || 'bvn-premium' || 'tax-id' || 'nin' => TextInputType.number,
        'phone-number' || 'nin-phone' => TextInputType.phone,
        _ => TextInputType.visiblePassword,
      };

  List<TextInputFormatter>? _inputFormatters(String key) => switch (key) {
        'bvn' || 'bvn-premium' || 'tax-id' || 'nin' => [
            FilteringTextInputFormatter.digitsOnly,
          ],
        _ => null,
      };

  void _onContinue() {
    if (!_canSubmit) return;
    final notifier = ref.read(kYCNotifierProvider.notifier);
    final configUserData = _config.userData;
    final existing = ref.read(kYCNotifierProvider).userData;

    notifier.setIdNumber(_idCtrl.text.trim());

    notifier.setUserData(UserData(
      firstName: existing?.firstName ?? configUserData?.firstName,
      lastName: existing?.lastName ?? configUserData?.lastName,
      dateOfBirth: existing?.dateOfBirth ?? configUserData?.dateOfBirth,
      gender: existing?.gender ?? configUserData?.gender,
      address: existing?.address ?? configUserData?.address,
    ));

    notifier.nextStep();
  }

  bool get _showTestIds => testIdsControlShown(
        environment: ref.read(kYCNotifierProvider).serverConfig.environment,
        numberOnly: _numberOnly,
        testIds: _testIds,
      );

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(kYCNotifierProvider);
    final idTypeCfg = state.selectedIdType;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── ID number field ────────────────────────────────────────────────────
        // Plain, as every required field's label: never an asterisk.
        // The tester's Test data at its end (config/test_ids.dart).
        if (idTypeCfg != null)
          LabelWithAccessory(
            label: UiFieldLabel(
                idTypeCfg.inputLabelIn(context.verificationText) ??
                    idTypeCfg.labelIn(context.verificationText),
                required: true),
            accessory: _showTestIds
                ? TestIdsControl(testIds: _testIds, onFill: _fillTestId, focusNode: _idFocus, value: _idCtrl.text)
                : null,
          ),
        const SizedBox(height: UiSpacing.sm),
        UiInput(
          focusNode: _idFocus,
          hint: _hintFor(idTypeCfg, context.verificationText),
          controller: _idCtrl,
          keyboardType: idTypeCfg != null
              ? _keyboardType(idTypeCfg.key)
              : TextInputType.text,
          inputFormatters:
              idTypeCfg != null ? _inputFormatters(idTypeCfg.key) : null,
          maxLength: idTypeCfg?.digits,
          errorText: _idError,
          autofocus: true,
          onChanged: _onIdChanged,
        ),

        const SizedBox(height: UiSpacing.xl),

        ListenableBuilder(
          listenable: _idCtrl,
          builder: (_, __) => UiButton(
            label: context.verificationText('common.continue'),
            onPressed: _canSubmit ? _onContinue : null,
          ),
        ),
      ],
    );
  }
}

// ─── Hint text helper ─────────────────────────────────────────────────────────

String _hintFor(IdTypeConfig? cfg, TextFn t) {
  if (cfg == null) return t('selectDocument.idInput.placeholderGeneric');
  final label = cfg.inputLabelIn(t) ?? cfg.labelIn(t);
  if (cfg.digits != null) {
    return t('selectDocument.idInput.placeholderDigits',
        vars: {'digits': cfg.digits, 'idLabel': label});
  }
  return t('selectDocument.idInput.placeholder', vars: {'idLabel': label});
}
