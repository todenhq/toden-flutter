import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../widgets/icons/icons.dart';
import '../widgets/sheet_bar.dart';
import '../widgets/sheet_parts.dart';
import '../widgets/themed_sheet.dart';
import '../widgets/whatsapp_icon.dart';
import '../widgets/background_ask_parts.dart';
import '../widgets/ui_button.dart';
import 'contact_verification_channel.dart' show channelLabel;

// ─── Contact verification: "Send the code by" ───────────────────────────────
//
// WhatsApp is the default (user decision 2026-12-13). Under the phone number
// one row says which channel sends the code, drawn as one row of the code
// screen's grouped card (AskReasons, user 2026-12-13, as React Native): the
// channel's glyph in its tile, "Send the code by" over the channel's name and
// its line, and a ghost Change, named "Send the code by WhatsApp, change". Shown
// only when the number's country is offered more than one channel. Change
// opens the house sheet (pinned bar, large title) listing only the channels
// Core serves, each a big-glyph row; the chosen one is tinted and ticked, the
// rows are one radio group, and a pick closes the sheet. The main button
// below says what a press sends (config/whatsapp_optin.dart). Mirrors the web
// and React Native SDKs' "Send the code by" row and sheet.

/// The channel's glyph: the WhatsApp mark, or the message glyph for SMS.
Widget sendByGlyph(String channel, Color color, {double size = 20}) =>
    channel == 'whatsapp'
        ? WhatsAppIcon(color: color, size: size)
        : UiIcon(UiIcons.messageSquare, size: size, color: color);

const Map<String, String> _kHints = {
  'sms': 'contact.channel.smsHint',
  'whatsapp': 'contact.channel.whatsappHint',
};

/// The round tinted tile leading the row and each sheet row (SheetTile's
/// look, with the WhatsApp mark it cannot draw).
class SendByTile extends StatelessWidget {
  final String channel;
  const SendByTile({super.key, required this.channel});

  @override
  Widget build(BuildContext context) {
    final primary = context.myazaColors.primary;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
          color: primary.withValues(alpha: SheetTint.tile),
          shape: BoxShape.circle),
      alignment: Alignment.center,
      child: sendByGlyph(channel, primary),
    );
  }
}

class ContactSendByRow extends StatelessWidget {
  /// The channel chosen.
  final String channel;

  /// Null disables it (a request in flight).
  final VoidCallback? onChange;

  const ContactSendByRow(
      {super.key, required this.channel, required this.onChange});

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    final name = channelLabel(channel, t);
    final primary = context.myazaColors.primary;
    // One row of the code screen's grouped card (background_ask_parts.dart
    // AskReasons): the channel's glyph in its tile, "Send the code by" over
    // the channel's name and its line, and Change at the end, named "Send
    // the code by WhatsApp, change".
    return AskReasons(
      key: const Key('contact-send-by-card'),
      reasons: [
        AskReason(
          UiIcons.messageSquare,
          name,
          _kHints[channel] == null ? '' : t(_kHints[channel]!),
          stage: t('contact.sendBy.label'),
          glyph: sendByGlyph(channel, primary),
          trailing: Semantics(
            key: const Key('contact-send-by-row'),
            button: true,
            enabled: onChange != null,
            label: t('contact.sendBy.rowName', vars: {'channel': name}),
            excludeSemantics: true,
            onTap: onChange,
            child: UiButton.ghost(
              key: const Key('contact-send-by-change'),
              label: t('contact.sendBy.change'),
              fullWidth: false,
              onPressed: onChange,
            ),
          ),
        ),
      ],
    );
  }
}

/// Opens the "Send the code by" sheet over [offered] and answers the channel
/// picked, or null when it was closed without a pick.
Future<String?> showContactSendBySheet(BuildContext context,
    {required List<String> offered, required String picked}) {
  final t = context.verificationText;
  return showUiSheet<String>(
    context,
    title: t('contact.sendBy.label'),
    description: t('contact.sendBy.sheetBody'),
    heroIcon: UiIcons.messageSquare,
    isScrollControlled: true,
    builder: (sheetContext) {
      final st = sheetContext.verificationText;
      final tick = sheetContext.myazaColors.primary;
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: SheetBodyPadding(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const UiSheetLargeTitle(),
                SheetCard(
                  semanticsLabel: st('contact.sendBy.label'),
                  children: [
                    for (var i = 0; i < offered.length; i++)
                      SheetRow(
                        key: Key('contact-send-by-${offered[i]}'),
                        first: i == 0,
                        leading: SendByTile(channel: offered[i]),
                        title: channelLabel(offered[i], st),
                        caption: _kHints[offered[i]] == null
                            ? null
                            : st(_kHints[offered[i]]!),
                        selected: offered[i] == picked,
                        radio: true,
                        trailing: offered[i] == picked
                            ? UiIcon(UiIcons.check, size: 20, color: tick)
                            : null,
                        onTap: () => Navigator.of(sheetContext).pop(offered[i]),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
