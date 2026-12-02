import 'package:flutter/material.dart';

import '../../config/address_book.dart';
import '../../config/theme.dart';
import '../../i18n/text_scope.dart';
import '../../widgets/icons/icons.dart';
import '../../widgets/sheet_parts.dart';

// ─── The saved address sheets' pieces ────────────────────────────────────────
//
// Shared with the address book step. Mirrors the React Native SDK's
// AddressBookParts: each choice carries an icon and a word, never colour alone.

/// A sheet's opening: the shared sheet intro (sheet_parts.dart), the hero in
/// soft rings over the title and one line of why, left-aligned (2026-12-02).
class AddressBookSheetHeading extends StatelessWidget {
  final UiIconData icon;
  final String title;
  final String description;

  const AddressBookSheetHeading({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) =>
      SheetIntro(icon: icon, title: title, description: description);
}

/// The sheet's error line, announced when it appears. Nothing when no error.
class AddressBookError extends StatelessWidget {
  final String? message;

  const AddressBookError(this.message, {super.key});

  @override
  Widget build(BuildContext context) {
    final error = message;
    if (error == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: UiSpacing.sm),
      child: Semantics(
        liveRegion: true,
        child: Text(error,
            style: context.myazaText.bodySmall.copyWith(color: UiColors.error)),
      ),
    );
  }
}

/// The saved addresses as a single-choice list: the chip intro's soft
/// grouped card, a round tinted tile leading each row, a hairline between,
/// the radio at the row's end (2026-12-02).
class SavedAddressList extends StatelessWidget {
  final List<SavedAddress> addresses;
  final String? selected;
  final ValueChanged<String> onSelect;

  const SavedAddressList({
    super.key,
    required this.addresses,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final text = context.myazaText;
    final t = context.verificationText;
    return SheetCard(
      semanticsLabel: t('address.book.pick.title'),
      children: [
        for (var i = 0; i < addresses.length; i++)
          SheetRow(
            first: i == 0,
            icon: UiIcons.mapPin,
            title: _line(addresses[i]),
            radio: true,
            selected: addresses[i].entryId == selected,
            semanticsLabel: _line(addresses[i]),
            trailing: SheetRadio(on: addresses[i].entryId == selected),
            onTap: () => onSelect(addresses[i].entryId),
            child: addresses[i].presenceStatus == 'verified'
                ? Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const UiIcon(UiIcons.mapPinCheck, size: 14, color: UiColors.success),
                      const SizedBox(width: UiSpacing.xs),
                      Flexible(
                        child: Text(t('address.book.presence.verified'),
                            style: text.bodySmall.copyWith(color: UiColors.success)),
                      ),
                    ]),
                  )
                : null,
          ),
      ],
    );
  }

  static String _line(SavedAddress a) {
    final line = savedAddressLine(label: a.label, area: a.area);
    return line.isNotEmpty ? line : (a.countryCode ?? '');
  }
}

/// The saved address already picked (returning to this step).
class ChosenSavedAddress extends StatelessWidget {
  final AddressBookReuse chosen;
  const ChosenSavedAddress({super.key, required this.chosen});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    return Container(
      padding: const EdgeInsets.all(UiSpacing.md),
      decoration: BoxDecoration(
        color: colors.primary50,
        border: Border.all(color: colors.primary200),
        borderRadius: BorderRadius.circular(UiRadius.lg),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: colors.primary100,
            borderRadius: BorderRadius.circular(UiRadius.full),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            UiIcon(UiIcons.bookUser, size: 12, color: colors.primary),
            const SizedBox(width: 6),
            Text(context.verificationText('address.book.chosen.badge').toUpperCase(),
                style: text.bodySmall.copyWith(
                  color: colors.primary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                )),
          ]),
        ),
        const SizedBox(height: UiSpacing.sm),
        Text(savedAddressLine(label: chosen.label, area: chosen.area),
            style: text.body.copyWith(fontWeight: FontWeight.w600)),
      ]),
    );
  }
}
