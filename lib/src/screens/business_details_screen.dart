import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/business.dart';
import '../config/business_details_validity.dart';
import '../config/business_region.dart' show regionAnswered;
import '../config/business_register_gap.dart';
import '../config/business_prefill.dart';
import '../config/business_search.dart';
import '../config/registration_hint.dart';
import '../config/theme.dart';
import '../providers/verification_provider.dart';
import '../providers/step_order.dart' show effectiveCountry;
import '../widgets/ui_button.dart';
import '../widgets/ui_select.dart';
import 'business_check_panel.dart';
import 'business_details_parts.dart' show BusinessCountryRow;
import 'business_details_fields.dart';
import 'business_picked_section.dart';
import 'business_not_listed.dart';
import 'business_number_entry.dart';
import 'business_region_select.dart';
import 'business_search.dart';
import '../services/api_service.dart' show BusinessRegion;
import '../i18n/text_scope.dart';

// ─── Business (KYB) registry details — two screens in one step ────────────────
//
// 'pick' is choosing WHICH company. 'details' is confirming what the register
// then said about it. They are separate because the register has not been
// asked yet while you are still picking, so showing the detail fields there
// would invite somebody to fill in answers we are about to overwrite.
// Continue is what runs the paid check and moves between them. Mirrors the
// web and RN SDKs' BusinessDetailsStep — keep the three in lockstep.

class BusinessDetailsScreen extends ConsumerStatefulWidget {
  const BusinessDetailsScreen({super.key});

  @override
  ConsumerState<BusinessDetailsScreen> createState() =>
      _BusinessDetailsScreenState();
}

class _BusinessDetailsScreenState extends ConsumerState<BusinessDetailsScreen> {
  String _stepPhase = 'pick'; // 'pick' | 'details'
  // No search by name (the workflow switched it off, or the server refused it
  // for this attempt) asks for the registration number on the first screen;
  // Continue still checks the register and fills the second. Never "no
  // matches", which reads as "not registered".
  String? _searchRefused;
  // The search carries the region picker; without it number entry has to.
  List<BusinessRegion> _regions = const [];
  String? _regionsCountry;
  final _regCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _contactEmailCtrl = TextEditingController();
  final _infoCtrls = {
    for (final f in CompanyInfoField.values) f: TextEditingController(),
  };

  WorkflowBusinessConfig get _cfg =>
      ref.read(verificationConfigProvider).business ??
      WorkflowBusinessConfig(
        country: effectiveCountry(ref.read(verificationConfigProvider),
            ref.read(kYCNotifierProvider)),
      );

  @override
  void initState() {
    super.initState();
    _syncFromState();
  }

  bool get _searchOn => nameSearchOffered(_cfg) && _searchRefused == null;

  /// "Not in the registry?" opens the full form at once, typed in, and its
  /// Continue asks no register (config/business_register_gap.dart). Always
  /// the full form, coming back to the step too.
  bool get _manual =>
      isManualEntry(ref.read(kYCNotifierProvider).businessCheck.status);
  String get _phase => _manual ? 'details' : _stepPhase;

  /// Regions for number entry (or the typed-in form), loaded once per country
  /// when no search is carrying the picker.
  void _ensureRegions(String country, bool numberEntry) {
    if (!numberEntry || _regionsCountry == country) return;
    _regionsCountry = country;
    _regions = const [];
    loadBusinessRegions(ref, country).then((regions) {
      if (mounted && _regionsCountry == country) {
        setState(() => _regions = regions);
      }
    });
  }

  @override
  void dispose() {
    _regCtrl.dispose();
    _nameCtrl.dispose();
    _contactEmailCtrl.dispose();
    for (final c in _infoCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// State is the source of truth (every keystroke writes through), so the
  /// controllers only ever need catching up when something ELSE moved it: a
  /// register prefill landing, or a company change clearing the fields the
  /// old register filled.
  void _syncFromState() {
    final values = businessFieldValues(ref.read(kYCNotifierProvider));
    void sync(TextEditingController ctrl, String value) {
      if (ctrl.text != value) ctrl.text = value;
    }

    sync(_regCtrl, values['registrationNumber']!);
    sync(_nameCtrl, values['registrationName']!);
    sync(_contactEmailCtrl, values['contactEmail']!);
    for (final f in CompanyInfoField.values) {
      sync(_infoCtrls[f]!, values[f.key]!);
    }
  }

  void _set(String key, String value) {
    ref.read(kYCNotifierProvider.notifier).setBusinessField(key, value);
    // An identity-key change clears the register-filled fields in state; the
    // controllers holding those values must follow.
    _syncFromState();
    setState(() {});
  }

  /// "Not in the registry?" and back (the test-result pin and what is
  /// cleared: the notifier's setBusinessManualEntry).
  void _chooseManualEntry(bool on) {
    ref.read(kYCNotifierProvider.notifier).setBusinessManualEntry(on);
    _syncFromState();
    setState(() => _stepPhase = 'pick');
  }

  Future<void> _onContinue() async {
    final notifier = ref.read(kYCNotifierProvider.notifier);
    // The paid registry check — awaited, so the details screen opens already
    // holding what the register said. Only a definitive "not on the register"
    // stops the flow: everything else (a short balance, an outage) continues
    // and is checked at submission, as it was before.
    final result = await notifier.checkBusiness();
    if (!mounted) return;
    if (!result.canContinue) {
      setState(() {});
      return;
    }
    // First Continue ends at the details screen rather than the next step: the
    // register has only just answered, and this is where what it said gets put
    // in front of them to confirm or correct.
    if (_phase == 'pick') {
      final current = businessFieldValues(ref.read(kYCNotifierProvider));
      final prefill = registerPrefillPatch(result.company, current);
      if (prefill.prefilled.isNotEmpty) {
        notifier.applyBusinessPrefill(prefill.patch, prefill.prefilled);
      }
      _syncFromState();
      setState(() => _stepPhase = 'details');
      return;
    }
    notifier.nextStep();
  }

  @override
  Widget build(BuildContext context) {
    final text = context.myazaText;
    final s = ref.watch(kYCNotifierProvider);
    final cfg = _cfg;
    final countries = cfg.offeredCountries;
    // Precedence mirrors the web SDK: the visitor's pick, then the workflow's
    // PRIMARY country (always in the offered list but not necessarily first).
    final country = s.businessCountry ?? cfg.country;
    final products = cfg.productsForCountry(country);
    final stored = s.businessProduct;
    // Re-derived per country rather than remembered: a product the picked
    // country does not offer would be rejected at submit.
    final product =
        (stored != null && products.contains(stored)) ? stored : products.first;
    final productDef = businessProduct(product);
    final regHint = registrationNumberHint(country, productDef,
        t: context.verificationText, language: context.flowLanguage);

    // The workflow's requirements, and on the details screen, once a register
    // could not find the company, every field the server asked for as well
    // (config/business_register_gap.dart): shown and required whatever the
    // workflow set for it.
    final DetailsRequirements workflowRequirements = (
      modes: cfg.companyInfoModes,
      nameRequired: cfg.requireRegistrationName,
    );
    final requirements = _phase == 'details'
        ? detailsRequirementsForCheck(
            workflowRequirements,
            status: s.businessCheck.status,
            registerGapRequiredFields:
                s.businessCheck.registerGapRequiredFields,
          )
        : workflowRequirements;
    final modes = requirements.modes;
    final nameRequired = requirements.nameRequired;
    final showCompanyInfo = modes.values.any((m) => m != CompanyInfoMode.off);
    final showContactEmail = cfg.needsKeyPeopleContactEmail;

    final regNumber = (s.registrationNumber ?? '').trim();
    // A company has been named, so the card replaces the search. The NUMBER is
    // what names it (a prefilled session sends one without a name; the
    // register supplies the name on Continue, so an unnamed card is momentary).
    final picked = regNumber.isNotEmpty;
    final formatCheck = regHint.isValidFormat;
    final formatOk =
        formatCheck == null || regNumber.isEmpty || formatCheck(regNumber);
    final numberValid = regNumber.length >= 2 && formatOk;

    // Read on every build, so a config changing while mounted lands right.
    final view = businessPickView(
      searchOffered: nameSearchOffered(cfg),
      refused: _searchRefused != null,
      picked: picked,
    );
    final manual = isManualEntry(s.businessCheck.status);
    _ensureRegions(country, view.numberEntry || manual);
    final regions =
        view.numberEntry || manual ? _regions : const <BusinessRegion>[];
    final isFormValid = businessDetailsValid(
      phase: _phase,
      values: businessFieldValues(s),
      modes: modes,
      product: product,
      numberValid: numberValid,
      nameRequired: nameRequired,
      showContactEmail: showContactEmail,
      regionMissing: !regionAnswered(
          regions, s.businessSubdivisionCode, s.businessRegionNotListed),
    );
    final checking = s.businessCheck.status == 'checking';
    // Production never shows the test-result toggle, and never honours a pin.
    final isSandbox = s.serverConfig.environment != 'PRODUCTION';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The summary row the PoA and ID steps use (CountrySummarySelect),
        // the visitor's own country pinned in its list: a guess, tagged as
        // one, and the register they pick is what counts.
        if (countries.length > 1) ...[
          BusinessCountryRow(
            countries: countries,
            country: country,
            geoCountry: s.serverConfig.geoCountry,
            onPick: (code) {
              _set('country', code);
              // The product list narrows per country, so a stale pick is
              // cleared rather than carried into a refused submission.
              _set('product', '');
              // And so do the regions.
              ref.read(kYCNotifierProvider.notifier).setBusinessRegion('');
            },
          ),
          const SizedBox(height: UiSpacing.md),
        ],
        if (products.length > 1) ...[
          Text(context.verificationText('business.details.productLabel'),
              style: text.label),
          const SizedBox(height: UiSpacing.xs),
          UiSelect<String>(
            value: product,
            sheetTitle:
                context.verificationText('business.details.productLabel'),
            options: [
              for (final p in products)
                UiSelectOption(
                    value: p,
                    label:
                        businessProduct(p).labelIn(context.verificationText)),
            ],
            onChanged: (v) => _set('product', v),
          ),
          const SizedBox(height: UiSpacing.md),
        ],

        // HIDDEN, not unmounted, once a company is chosen: unmounting threw
        // away the query and results, so "Change" dropped somebody back to an
        // empty box. Hiding keeps the picker alive, which makes Change cheap.
        if (_searchOn)
          Offstage(
            offstage: !(_phase == 'pick' && country.isNotEmpty && view.search),
            child: BusinessSearch(
              country: country,
              onRefused: (message) => setState(() {
                _searchRefused = message ??
                    context.verificationText('business.search.refused');
              }),
              onPicked: (hit) {
                // Names the company and nothing more: the register is asked on
                // Continue, and the fields it fills live on the screen after.
                _set('registrationNumber', hit.registrationNumber);
                _set('registrationName', pickedBusinessName(hit.name));
              },
              onManualEntry: () => _chooseManualEntry(true),
            ),
          ),

        if (_phase == 'pick' && view.card)
          BusinessPickedSection(
            country: country,
            name: s.registrationName ?? '',
            registrationNumber: regNumber,
            isSandbox: isSandbox,
            onChange: () {
              // Back to the search rather than an undo: they are changing
              // WHICH company this is about, and the fields belong to the old
              // one.
              _set('registrationNumber', '');
              _set('registrationName', '');
            },
          ),

        // No search: the number is the whole first screen. The name is asked
        // only when the workflow requires it; the register supplies it on
        // Continue, which then fills the details screen.
        if (_phase == 'pick' && view.numberEntry)
          BusinessNumberEntry(
            notice: _searchRefused,
            regions: regions,
            productDef: productDef,
            regHint: regHint,
            numberValid: numberValid,
            formatOk: formatOk,
            requireName: nameRequired,
            regCtrl: _regCtrl,
            nameCtrl: _nameCtrl,
            country: country,
            name: s.registrationName ?? '',
            isSandbox: isSandbox,
            onChanged: _set,
          ),
        if (_phase == 'details' && manual)
          BusinessSearchInsteadLink(onTap: () => _chooseManualEntry(false)),
        if (_phase == 'details') BusinessRegionSelect(regions: regions),
        if (_phase == 'details')
          BusinessDetailsFields(
            productDef: productDef,
            regHint: regHint,
            numberValid: numberValid,
            formatOk: formatOk,
            requireName: nameRequired,
            country: country,
            geoCountry: s.serverConfig.geoCountry,
            modes: modes,
            showCompanyInfo: showCompanyInfo,
            showContactEmail: showContactEmail,
            showRegisterNote: registerRecordNoteShown(s.businessCheck.status),
            regCtrl: _regCtrl,
            nameCtrl: _nameCtrl,
            contactEmailCtrl: _contactEmailCtrl,
            infoCtrls: _infoCtrls,
            phoneValue: s.businessPhone ?? '',
            contactEmailValid: (s.businessContactEmail ?? '').trim().isEmpty ||
                isValidContactEmail((s.businessContactEmail ?? '').trim()),
            onChanged: _set,
          ),

        if (checkPanelVisible(s.businessCheck.status)) ...[
          const SizedBox(height: UiSpacing.lg),
          BusinessCheckPanel(status: s.businessCheck.status),
        ],

        const SizedBox(height: UiSpacing.lg),
        UiButton(
          label: checking
              ? context.verificationText('business.details.checking')
              : _phase == 'details'
                  ? context.verificationText('business.details.confirm')
                  : context.verificationText('common.continue'),
          isLoading: checking,
          onPressed: !isFormValid || checking
              ? null
              : () => _persistAndContinue(country, product),
        ),
      ],
    );
  }

  /// Persist the resolved country/product so the submission uses exactly what
  /// was on screen — only when different: these are identity keys, and writing
  /// an unchanged value would needlessly reset the check we just ran.
  void _persistAndContinue(String country, String product) {
    final s = ref.read(kYCNotifierProvider);
    if (s.businessCountry != country) _set('country', country);
    if (s.businessProduct != product) _set('product', product);
    _onContinue();
  }
}
