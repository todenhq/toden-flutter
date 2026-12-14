import 'package:flutter/material.dart';

import '../../config/address_collection.dart';
import '../../config/address_field_modes.dart';
import '../../config/theme.dart';
import '../../services/api_service.dart';
import '../../widgets/ui_button.dart';
import '../../widgets/themed_sheet.dart';
import 'address_area_fields.dart';
import 'address_detail_fields.dart';
import '../../i18n/text_scope.dart';
import '../../widgets/sheet_bar.dart';

export 'address_detail_fields.dart' show AddressDetailsPatch;

// ─── The EDIT-DETAILS sheet ──────────────────────────────────────────────────
//
// OkHi-style (user decision 2026-08-31): everything on the address is
// editable. Two grouped sections — street and building, then area and region —
// with the map's answer prefilling the area fields so the applicant corrects
// rather than retypes. An untouched prefill is never stored as their claim:
// the parent only receives what they actually edit.
//
// Each typed field honours its workflow mode (address_field_modes.dart):
// 'off' hides it, 'required' holds the pin step's Continue and keeps its label
// plain while the others carry the "Optional" pill.
// Mirrors the web and RN SDKs' DetailsSheet; keep the three in lockstep. The
// SDK's own floating sheet supplies the handle and close control, so this is
// only the body.

Future<void> showAddressDetailsSheet(
  BuildContext context, {
  required bool isBusiness,
  required bool directionsRequired,
  required AddressParts? parts,
  required String? country,
  required AddressState address,
  required AddressCollectionConfig? config,
  required ValueChanged<AddressDetailsPatch> onChanged,
}) {
  final modes = addressFieldModes(config);
  final anyRequired = modes.values.any((m) => m == AddressFieldMode.required);
  // The house sheet header carries the title and the line under it.
  return showUiSheet<void>(
    context,
    isScrollControlled: true,
    title: context.verificationText('address.details.title'),
    description: anyRequired
        ? context.verificationText('address.details.hint.required')
        : context.verificationText('address.details.hint'),
    builder: (_) => _AddressDetailsBody(
      isBusiness: isBusiness,
      directionsRequired: directionsRequired,
      parts: parts,
      country: country,
      address: address,
      modes: modes,
      onChanged: onChanged,
    ),
  );
}

class _AddressDetailsBody extends StatefulWidget {
  final bool isBusiness;
  final bool directionsRequired;
  final AddressParts? parts;
  final String? country;
  final AddressState address;
  final Map<String, AddressFieldMode> modes;
  final ValueChanged<AddressDetailsPatch> onChanged;

  const _AddressDetailsBody({
    required this.isBusiness,
    required this.directionsRequired,
    required this.parts,
    required this.country,
    required this.address,
    required this.modes,
    required this.onChanged,
  });

  @override
  State<_AddressDetailsBody> createState() => _AddressDetailsBodyState();
}

class _AddressDetailsBodyState extends State<_AddressDetailsBody> {
  // Typed wins (a cleared field STAYS cleared); the map's answer fills the
  // gap only while the applicant has never touched the field (null).
  String _shown(String? typed, String? part) => typed ?? (part ?? '').trim();

  late final _number =
      TextEditingController(text: widget.address.propertyNumber);
  late final _street = TextEditingController(
      text: _shown(widget.address.street, widget.parts?.street));
  late final _unit = TextEditingController(text: widget.address.unit ?? '');
  late final _building =
      TextEditingController(text: widget.address.propertyName);
  late final _directions =
      TextEditingController(text: widget.address.directions);
  late final _neighbourhood = TextEditingController(
      text: _shown(widget.address.neighbourhood, widget.parts?.area));
  late final _city = TextEditingController(
      text: _shown(widget.address.city, widget.parts?.city));
  late final _state = TextEditingController(
      text: _shown(widget.address.state, widget.parts?.state));
  late final _postcode = TextEditingController(
      text: _shown(widget.address.postcode, widget.parts?.postcode));

  bool _on(String key) => widget.modes[key] != AddressFieldMode.off;
  bool _req(String key) => widget.modes[key] == AddressFieldMode.required;

  @override
  void dispose() {
    for (final c in [
      _number,
      _street,
      _unit,
      _building,
      _directions,
      _neighbourhood,
      _city,
      _state,
      _postcode
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  AddressEditField? _field(String key,
      {required String label,
      required String hint,
      required int maxLength,
      required TextEditingController controller,
      required AddressDetailsPatch Function(String) patch}) {
    if (!_on(key)) return null;
    return AddressEditField(
        label: label,
        hint: hint,
        maxLength: maxLength,
        required: _req(key),
        controller: controller,
        onChanged: (v) => widget.onChanged(patch(v)));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    final streetSection = _on('propertyNumber') ||
        _on('street') ||
        _on('unit') ||
        _on('propertyName');
    return SafeArea(
      top: false,
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          // The sheets' own side padding (sheet_parts.dart; 2026-12-02).
          padding: const EdgeInsetsDirectional.fromSTEB(
              UiSpacing.lg, 0, UiSpacing.lg, UiSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The title and its line scroll with the fields, under the
              // pinned bar (2026-12-12).
              const UiSheetLargeTitle(),
              if (streetSection)
                AddressSectionHeading(t('address.details.streetSection')),
              addressFieldPair(
                _field('propertyNumber',
                    label: t('address.details.number'),
                    hint: t('address.details.number.placeholder'),
                    maxLength: 20,
                    controller: _number,
                    patch: (v) => AddressDetailsPatch(propertyNumber: v)),
                _field('street',
                    label: t('address.details.street'),
                    hint: t('address.details.street.placeholder'),
                    maxLength: 120,
                    controller: _street,
                    patch: (v) => AddressDetailsPatch(street: v)),
              ),
              if (_on('propertyNumber') || _on('street'))
                const SizedBox(height: UiSpacing.sm),
              addressFieldPair(
                _field('unit',
                    label: t('address.details.unit'),
                    hint: t('address.details.unit.placeholder'),
                    maxLength: 30,
                    controller: _unit,
                    patch: (v) => AddressDetailsPatch(unit: v)),
                _field('propertyName',
                    label: t('address.details.building'),
                    hint: t('address.details.building.placeholder'),
                    maxLength: 80,
                    controller: _building,
                    patch: (v) => AddressDetailsPatch(propertyName: v)),
              ),
              if (_on('unit') || _on('propertyName'))
                const SizedBox(height: UiSpacing.sm),
              AddressEditField(
                label: t(widget.isBusiness
                    ? 'address.details.directions.business'
                    : 'address.details.directions'),
                required: widget.directionsRequired,
                hint: t('address.details.directions.placeholder'),
                maxLength: 500,
                multiline: true,
                controller: _directions,
                onChanged: (v) =>
                    widget.onChanged(AddressDetailsPatch(directions: v)),
              ),
              AddressAreaFields(
                modes: widget.modes,
                neighbourhood: _neighbourhood,
                city: _city,
                state: _state,
                postcode: _postcode,
                country: widget.country,
                onChanged: widget.onChanged,
              ),
              const SizedBox(height: UiSpacing.lg),
              UiButton(
                  label: context.verificationText('common.done'),
                  onPressed: () => Navigator.of(context).pop()),
            ],
          ),
        ),
      ),
    );
  }
}
