import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../widgets/whatsapp_icon.dart';
import '../widgets/icons/icons.dart';
import '../i18n/text_scope.dart';
import '../i18n/translate.dart' show TextFn;

// ─── Contact verification — delivery-channel choice ───────────────────────────
//
// How the user wants their one-time code delivered.
//
// The org decides which channels are ON OFFER; the person receiving the code
// decides between them, because only they know whether they have WhatsApp
// installed or whether SMS is reaching them today. With a single offered
// channel there is no choice to make and this renders nothing.
//
// Styling mirrors CountryOptionTile (bordered card, primary tint when picked)
// so every "choose one" surface in the SDK looks the same.

const Map<String, String> kChannelLabels = {
  'sms': 'SMS',
  'whatsapp': 'WhatsApp',
};

/// The text key of each channel's name, for anything that shows it.
const Map<String, String> kChannelLabelKeys = {
  'sms': 'contact.channel.sms',
  'whatsapp': 'contact.channel.whatsapp',
};

/// A channel's name in the flow's language.
String channelLabel(String channel, TextFn t) {
  final key = kChannelLabelKeys[channel];
  return key == null ? channel : t(key);
}

const Map<String, String> _kChannelHints = {
  'sms': 'contact.channel.smsHint',
  'whatsapp': 'contact.channel.whatsappHint',
};

/// WhatsApp needs its own brand mark; SMS reads fine as a generic glyph.
Widget _channelGlyph(String channel, Color color) => channel == 'whatsapp'
    ? WhatsAppIcon(color: color, size: 16)
    : UiIcon(UiIcons.messageSquare, size: 16, color: color);

class ContactChannelChoice extends StatelessWidget {
  final List<String> offered;
  final String picked;
  final bool enabled;
  final ValueChanged<String> onPick;

  const ContactChannelChoice({
    super.key,
    required this.offered,
    required this.picked,
    required this.onPick,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    if (offered.length < 2) return const SizedBox.shrink();
    final text = context.myazaText;
    final colors = context.myazaColors;

    return Padding(
      padding: const EdgeInsets.only(top: UiSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.verificationText('contact.channel.question'),
              style: text.bodySmall.copyWith(color: colors.textSecondary)),
          const SizedBox(height: UiSpacing.sm),
          Row(
            children: [
              for (final channel in offered) ...[
                Expanded(
                  child: _ChannelTile(
                    label: channelLabel(channel, context.verificationText),
                    channel: channel,
                    hint: _kChannelHints[channel] == null
                        ? ''
                        : context.verificationText(_kChannelHints[channel]!),
                    isSelected: picked == channel,
                    onTap: enabled ? () => onPick(channel) : null,
                  ),
                ),
                if (channel != offered.last)
                  const SizedBox(width: UiSpacing.sm),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ChannelTile extends StatelessWidget {
  final String label;
  final String hint;
  final String channel;
  final bool isSelected;
  final VoidCallback? onTap;

  const _ChannelTile({
    required this.label,
    required this.hint,
    required this.channel,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final radius = BorderRadius.circular(UiRadius.md);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        color: isSelected ? colors.primary50 : colors.background,
        borderRadius: radius,
        border: Border.all(
          color: isSelected ? colors.primary : colors.border,
          width: isSelected ? 1.5 : 1.0,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: UiSpacing.sm + 2,
              horizontal: UiSpacing.sm,
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? colors.primary.withValues(alpha: 0.1)
                        : colors.backgroundSecondary,
                    borderRadius: BorderRadius.circular(UiRadius.sm),
                  ),
                  child: Center(
                    child: _channelGlyph(
                      channel,
                      isSelected ? colors.primary : colors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: UiSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: text.bodyMedium
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        hint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall
                            .copyWith(color: colors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
