import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../i18n/text_scope.dart';

import '../config/business_application.dart';
import '../config/theme.dart';
import '../widgets/ui_field.dart';
import '../widgets/ui_input.dart';

// ─── Who owns this company ───────────────────────────────────────────────────
//
// A beneficial owner is a natural person, so a corporate shareholder is a
// branch of the ownership chain that stops at a legal entity. Where the company
// is registered somewhere we can look up, the server follows it. Where it is
// not — a foreign parent, an offshore vehicle — this is the only route to the
// people above it, and asking is better than recording nothing.
//
// Deliberately short: a name and a share. Everything else about them is
// unknowable to the person filling in this form, and a longer list is one
// people abandon.

const _maxOwners = 10;

class KeyPersonOwners extends StatefulWidget {
  final List<KeyPersonOwnerEntry> owners;
  final String companyName;
  final ValueChanged<List<KeyPersonOwnerEntry>> onChanged;

  const KeyPersonOwners({
    super.key,
    required this.owners,
    required this.companyName,
    required this.onChanged,
  });

  @override
  State<KeyPersonOwners> createState() => _KeyPersonOwnersState();
}

class _KeyPersonOwnersState extends State<KeyPersonOwners> {
  // One controller per field, kept across rebuilds so typing does not reset the
  // caret. Rows are dynamic, so the sheet cannot own these the way it owns the
  // fixed fields above.
  final _controllers = <String, TextEditingController>{};

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(String key, String value) =>
      _controllers.putIfAbsent(key, () => TextEditingController(text: value));

  List<KeyPersonOwnerEntry> get owners => widget.owners;
  String get companyName => widget.companyName;

  void _onChanged(List<KeyPersonOwnerEntry> next) {
    // Removing a row shifts every later one down, so the keyed controllers no
    // longer line up with their values. Dropping them lets the next build
    // rebuild each from the row it is now showing.
    if (next.length != owners.length) {
      for (final c in _controllers.values) {
        c.dispose();
      }
      _controllers.clear();
    }
    widget.onChanged(next);
  }

  void _patch(int index, KeyPersonOwnerEntry next) => _onChanged([
        for (var i = 0; i < owners.length; i++) i == index ? next : owners[i],
      ]);

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final t = context.verificationText;
    final name = companyName.trim();

    return Container(
      padding: const EdgeInsets.all(UiSpacing.md),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(UiRadius.lg),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Listing the owners is never needed to save, so the heading
          // carries the "Optional" pill.
          UiFieldLabel(
            name.isEmpty
                ? t('keyPeople.form.owners.titleUnnamed')
                : t('keyPeople.form.owners.title', vars: {'company': name}),
            optionalTag: t('business.optional'),
          ),
          const SizedBox(height: 2),
          Text(
            t('keyPeople.form.owners.description'),
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
          for (var i = 0; i < owners.length; i++) ...[
            const SizedBox(height: UiSpacing.sm),
            UiInput(
              key: ValueKey('owner-name-$i'),
              hint: t('keyPeople.form.owners.namePlaceholder'),
              controller: _controllerFor('name-$i', owners[i].name),
              textCapitalization: TextCapitalization.words,
              onChanged: (v) => _patch(i, owners[i].copyWith(name: v)),
            ),
            const SizedBox(height: UiSpacing.xs),
            UiInput(
              key: ValueKey('owner-pct-$i'),
              hint: t('keyPeople.form.owners.sharePlaceholder'),
              controller: _controllerFor('pct-$i', owners[i].ownershipPct),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              suffix: Text(
                '%',
                style: text.bodySmall.copyWith(color: colors.textSecondary),
              ),
              onChanged: (v) => _patch(i, owners[i].copyWith(ownershipPct: v)),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => _onChanged([
                  for (var j = 0; j < owners.length; j++)
                    if (j != i) owners[j],
                ]),
                child: Text(
                  t('keyPeople.form.owners.remove'),
                  style: text.bodySmall.copyWith(color: UiColors.error),
                ),
              ),
            ),
          ],
          if (owners.length < _maxOwners) ...[
            const SizedBox(height: UiSpacing.sm),
            OutlinedButton(
              onPressed: () =>
                  _onChanged([...owners, const KeyPersonOwnerEntry()]),
              child: Text(
                owners.isEmpty
                    ? t('keyPeople.form.owners.add')
                    : t('keyPeople.form.owners.addAnother'),
                style: text.bodySmall.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
