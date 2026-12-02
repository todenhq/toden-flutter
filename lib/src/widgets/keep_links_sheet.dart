import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/theme.dart';
import 'sheet_parts.dart';
import 'ui_button.dart';
import 'themed_sheet.dart';
import 'icons/icons.dart';

// Shown when the applicant taps Done while key people still owe a check.
//
// The invite links live on the success screen, and on mobile that screen dies
// with the app: once closed, the applicant has no way back to the links unless
// the org re-sends them. The session's own hosted web page is the way back —
// the same success screen, alive for as long as the invites are — so the one
// moment to hand it over is the moment they leave. Mirrors the RN SDK's
// KeepLinksSheet.

/// Offers the session's hosted page before the flow closes. Calls [onDone]
/// when the applicant chooses to leave; dismissing the sheet keeps them on
/// the success screen.
Future<void> showKeepLinksSheet(
  BuildContext context, {
  required String url,
  required VoidCallback onDone,
}) {
  return showUiSheet<void>(
    context,
    isScrollControlled: true,
    builder: (sheetContext) => _KeepLinksBody(url: url, onDone: onDone),
  );
}

class _KeepLinksBody extends StatefulWidget {
  final String url;
  final VoidCallback onDone;

  const _KeepLinksBody({required this.url, required this.onDone});

  @override
  State<_KeepLinksBody> createState() => _KeepLinksBodyState();
}

class _KeepLinksBodyState extends State<_KeepLinksBody> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: kSheetBodyPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The chip intro's opening and note (2026-12-02).
          const SheetIntro(icon: UiIcons.globe, title: 'Keep a way back to these links'),
          const SizedBox(height: UiSpacing.md),
          const SheetNote(
            icon: UiIcons.triangleAlert,
            warning: true,
            text: "This screen will not be shown again. Your key people's links live on a web page made for you. "
                'Open it in your browser or copy the address somewhere safe, then check who has finished and '
                'share the links from there at any time.',
          ),
          const SizedBox(height: UiSpacing.lg),
          UiButton(
            label: 'Open in my browser',
            leadingIcon: const UiIcon(UiIcons.globe, size: 18),
            onPressed: () {
              launchUrl(Uri.parse(widget.url),
                  mode: LaunchMode.externalApplication);
            },
          ),
          const SizedBox(height: UiSpacing.sm),
          UiButton.outline(
            label: _copied ? 'Link copied' : 'Copy the page link',
            leadingIcon: UiIcon(
              _copied ? UiIcons.check : UiIcons.copy,
              size: 18,
            ),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: widget.url));
              if (mounted) setState(() => _copied = true);
            },
          ),
          const SizedBox(height: UiSpacing.xs),
          UiButton.ghost(
            label: "I'm done here",
            onPressed: () {
              Navigator.of(context).pop();
              widget.onDone();
            },
          ),
        ],
      ),
    );
  }
}
