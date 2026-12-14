import 'package:flutter/material.dart';

import '../config/camera_choice.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'icons/icons.dart';
import 'sheet_parts.dart';
import 'themed_sheet.dart';
import 'sheet_bar.dart';

// ─── "Select camera" ─────────────────────────────────────────────────────────
//
// The document camera's list of cameras, opened from a round glass button at
// the end of its top bar (immersive_controls.dart). The cameras are named in
// words (config/camera_choice.dart); the one in use is ticked and says so.
// Shown only with two cameras or more. Mirrors the web SDK's and React
// Native's components/viewfinder/CameraChooser.tsx.

/// What the "Select camera" control needs: the cameras, the one open, and
/// what a pick does.
class CameraChoice {
  const CameraChoice({
    required this.options,
    required this.currentName,
    required this.onChoose,
  });

  final List<CameraOption> options;
  final String? currentName;
  final ValueChanged<String> onChoose;

  /// Whether the control is shown at all.
  bool get offered => offersCameraChoice(options);
}

/// Opens the sheet; a pick of another camera calls [CameraChoice.onChoose]
/// once the sheet has closed.
Future<void> showCameraChooserSheet(
    BuildContext context, CameraChoice choice) async {
  final t = context.verificationText;
  final picked = await showUiSheet<String>(
    context,
    title: t('general.camera.select'),
    // Opened as the other sheets are: the switch glyph in its rings, the
    // close level with it, the title under them (user, 2026-12-11).
    heroIcon: UiIcons.switchCamera,
    // As tall as the list needs, scrolling past the screen's height.
    isScrollControlled: true,
    builder: (sheetContext) {
      final colors = sheetContext.myazaColors;
      final st = sheetContext.verificationText;
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: SheetBodyPadding(
            // The hero and the title scroll with the list, under the pinned
            // bar (2026-12-12).
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const UiSheetLargeTitle(),
                SheetCard(
                  semanticsLabel: st('general.camera.select'),
                  children: [
                    for (var i = 0; i < choice.options.length; i++)
                      _row(sheetContext, choice, i, colors.primary, st),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  if (picked != null && picked != choice.currentName) choice.onChoose(picked);
}

Widget _row(BuildContext sheetContext, CameraChoice choice, int i,
    Color tick, String Function(String key) t) {
  final option = choice.options[i];
  final inUse = option.name == choice.currentName;
  return SheetRow(
    first: i == 0,
    icon: UiIcons.camera,
    title: option.label,
    caption: inUse ? t('general.camera.inUse') : null,
    selected: inUse,
    radio: true,
    trailing: inUse ? UiIcon(UiIcons.check, size: 20, color: tick) : null,
    onTap: () => Navigator.of(sheetContext).pop(option.name),
  );
}
