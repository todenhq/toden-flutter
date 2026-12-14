import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/bank_account.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../i18n/translate.dart';
import '../providers/bank_account_submission.dart';
import '../providers/verification_provider.dart';
import '../services/api_service.dart';
import '../widgets/country_summary_select.dart';
import '../widgets/ui_alert.dart';
import '../widgets/ui_button.dart';
import '../widgets/ui_field.dart';
import 'bank_account_field_input.dart';

// ─── Bank account step ────────────────────────────────────────────────────────
// The person picks the account's country (starting on their ID's, or the
// business's registry's), their bank, and fills in what that country's banks
// check. The fields come from the server with the bank list
// (config/bank_account.dart BankAccountField), so the screen hard-codes none:
// Nigeria asks the 10-digit NUBAN, South Africa also the account type and who
// holds the account. Nothing is checked here beyond what a person can fix;
// the server checks the account against the verified name at submit.
// Mirrors the RN SDK's screens/BankAccountStep.tsx, and looks like the web SDK's.

/// The country row's words: the web SDK's BankAccountStep, word for word.
CountrySummaryCopy _countryCopy(TextFn t) => CountrySummaryCopy(
      placeholder: t('bankAccount.country.placeholder'),
      change: t('bankAccount.country.change'),
      choose: t('bankAccount.country.choose'),
      search: t('bankAccount.country.search'),
      noMatches: t('bankAccount.country.noMatches'),
      selected: t('bankAccount.country.selected'),
      yourLocation: t('bankAccount.country.yourLocation'),
    );

class BankAccountScreen extends ConsumerStatefulWidget {
  const BankAccountScreen({super.key});

  @override
  ConsumerState<BankAccountScreen> createState() => _BankAccountScreenState();
}

class _BankAccountScreenState extends ConsumerState<BankAccountScreen> {
  String? _country;
  String _bankCode = '';
  final Map<String, String> _values = {};
  Map<String, String> _errors = {};

  /// Null while loading; empty when the list could not be read.
  List<Bank>? _banks;
  List<BankAccountField> _served = const [];
  bool _failed = false;
  int _load = 0;

  @override
  void initState() {
    super.initState();
    final config = ref.read(verificationConfigProvider);
    final state = ref.read(kYCNotifierProvider);
    final step = bankAccountStepOf(config);
    final saved = state.bankAccount;
    if (step == null) return;
    _country = saved?.country ?? startingBankCountry(step.countries, bankAccountCountryOf(config, state));
    if (saved != null) {
      _bankCode = saved.bankCode;
      _values.addAll(saved.values);
    }
    _loadBanks();
  }

  /// The banks and fields for the current country, dropping a load the person has moved on from.
  Future<void> _loadBanks() async {
    final country = _country;
    if (country == null) return;
    final load = ++_load;
    setState(() {
      _banks = null;
      _served = const [];
      _failed = false;
    });
    final business = bankAccountForBusiness(ref.read(verificationConfigProvider));
    try {
      final res = await ref
          .read(kYCNotifierProvider.notifier)
          .api
          .bankAccountBanks(country, holder: business ? 'business' : 'person');
      if (!mounted || load != _load) return;
      setState(() {
        _banks = res.banks;
        // A server older than the served fields still needs the account number.
        _served = res.fields.isNotEmpty ? res.fields : const [BankAccountField.accountNumber];
      });
    } catch (_) {
      if (!mounted || load != _load) return;
      setState(() {
        _banks = const [];
        _failed = true;
      });
    }
  }

  /// Another country: its own banks and fields, so what was entered for the last one goes.
  void _pickCountry(String code) {
    if (code == _country || !isBankAccountCountry(code)) return;
    setState(() {
      _country = code;
      _bankCode = '';
      _values.clear();
      _errors = {};
    });
    _loadBanks();
  }

  List<BankAccountField> _fields() {
    final config = ref.read(verificationConfigProvider);
    final state = ref.read(kYCNotifierProvider);
    return fieldsToAsk(
      _served,
      country: bankAccountCountryOf(config, state),
      idType: state.selectedIdType?.key,
      business: bankAccountForBusiness(config),
      slotIdTypes: [for (final slot in state.multiIdSlots) slot.idType],
    );
  }

  void _continue() {
    final fields = _fields();
    final found = validateBankAccount(fields, bankCode: _bankCode, values: _values, t: context.verificationText);
    setState(() => _errors = found);
    if (found.isNotEmpty || fields.isEmpty || _country == null) return;
    final bankName = _banks?.where((b) => b.code == _bankCode).firstOrNull?.name ?? '';
    final notifier = ref.read(kYCNotifierProvider.notifier);
    notifier.setBankAccount(BankAccountEntry(
      country: _country!,
      bankCode: _bankCode,
      bankName: bankName,
      values: {for (final f in fields) f.key: _values[f.key] ?? ''},
    ));
    notifier.nextStep();
  }

  void _skip() {
    final notifier = ref.read(kYCNotifierProvider.notifier);
    notifier.setBankAccount(null);
    notifier.nextStep();
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(verificationConfigProvider);
    final environment = ref.watch(kYCNotifierProvider.select((s) => s.serverConfig.environment));
    final step = bankAccountStepOf(config);
    final country = _country;
    if (step == null || country == null) return const SizedBox.shrink();
    final business = bankAccountForBusiness(config);
    final text = context.myazaText;
    final colors = context.myazaColors;
    final t = context.verificationText;
    final fields = _fields();
    final banks = _banks;
    // Checked as they type, as the ID number is: a field with something in it
    // shows its problem at once, so 16 digits for a 10-digit account is said
    // before Continue rather than after it (2026-12-01).
    final liveErrors = validateBankAccount(fields, bankCode: _bankCode, values: _values, t: t);
    String? fieldError(String key) =>
        _errors[key] ?? ((_values[key] ?? '').isNotEmpty ? liveErrors[key] : null);
    final ready = fields.isNotEmpty && liveErrors.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The summary row the web SDK shows: the flag, the caption over the
        // country and a Change pill (none when only one country is offered).
        CountrySummarySelect(
          countries: step.countries,
          value: country,
          onPick: _pickCountry,
          label: t('bankAccount.countryLabel'),
          copy: _countryCopy(t),
          // Lined up with the bank and account fields under it.
          horizontalPadding: UiSpacing.md,
        ),
        if (_failed) ...[
          const SizedBox(height: UiSpacing.md),
          UiAlert(
            variant: UiAlertVariant.error,
            title: t('bankAccount.error.loadTitle'),
            message: t('bankAccount.error.load'),
          ),
          const SizedBox(height: UiSpacing.sm),
          UiButton(label: t('bankAccount.error.retry'), variant: UiButtonVariant.outline, onPressed: _loadBanks),
        ],
        const SizedBox(height: UiSpacing.md),
        UiFieldLabel(t('bankAccount.bankLabel'), required: true),
        const SizedBox(height: UiSpacing.sm),
        BankSelect(
          banks: banks,
          value: _bankCode,
          onChanged: (code) => setState(() {
            _bankCode = code;
            _errors = {..._errors}..remove('bank');
          }),
        ),
        if (_errors['bank'] != null) ...[
          const SizedBox(height: UiSpacing.xs),
          Text(_errors['bank']!, style: text.bodySmall.copyWith(color: UiColors.error)),
        ],
        for (final field in fields) ...[
          const SizedBox(height: UiSpacing.md),
          BankAccountFieldInput(
            // Keyed by country and field, so a country's fields never inherit another's text.
            key: ValueKey('$country:${field.key}'),
            field: field,
            value: _values[field.key] ?? '',
            error: fieldError(field.key),
            onChanged: (value) => setState(() {
              _values[field.key] = value;
              _errors = {..._errors}..remove(field.key);
            }),
          ),
        ],
        const SizedBox(height: UiSpacing.md),
        Text(
          t(business ? 'bankAccount.note.business' : 'bankAccount.note'),
          style: text.bodySmall.copyWith(color: colors.textMuted),
        ),
        if (environment == 'SANDBOX') ...[
          const SizedBox(height: UiSpacing.md),
          // A quiet note, as on the web: a hint for testers, not an alert.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: UiSpacing.md, vertical: UiSpacing.sm),
            decoration: BoxDecoration(
              color: colors.backgroundSecondary,
              borderRadius: BorderRadius.circular(UiRadius.md),
            ),
            child: Text(t('bankAccount.sandbox'), style: text.bodySmall.copyWith(color: colors.textMuted)),
          ),
        ],
        const SizedBox(height: UiSpacing.lg),
        UiButton(label: t('common.continue'), onPressed: ready ? _continue : null),
        if (!step.required) ...[
          const SizedBox(height: UiSpacing.sm),
          UiButton(label: t('bankAccount.skip'), variant: UiButtonVariant.ghost, onPressed: _skip),
        ],
      ],
    );
  }
}
