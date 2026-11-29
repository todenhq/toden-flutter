import 'package:flutter/widgets.dart';

// ─── The flow's own close, for a screen that covers the header ───────────────
//
// The sheet header's X closes the whole flow. A full-screen screen opened from
// inside a step (the photo camera) covers that header, so it draws its own X
// and closes through this: the same handler, so the host hears the same
// onClose either way.
//
// The flow provides it, set to null whenever the header shows no X (the host
// passed `disableClose`, or the step cannot be left), so a screen that reads it
// shows no close button exactly when the header shows none.
//
// Mid-flow the screen asks "Leave verification?" first ([confirmLeave]),
// from its OWN context, so the question opens over it and Keep going returns
// to it as it was (the photo camera, still running); on Leave it closes
// itself, then the flow through [onClose], which does not ask again.
//
// Mirrors the React Native SDK's components/flowClose.ts and leaveGuard.tsx.

class FlowClose extends InheritedWidget {
  /// Close the whole flow, or null when closing is turned off.
  final VoidCallback? onClose;

  /// "Leave verification?" (widgets/leave_confirm_sheet.dart), true for Leave;
  /// null when the screen on show closes without asking.
  final Future<bool> Function(BuildContext context)? confirmLeave;

  const FlowClose({
    super.key,
    required this.onClose,
    this.confirmLeave,
    required super.child,
  });

  /// The flow's close handler, or null when there is none (closing is off, or
  /// the widget is mounted outside a flow). Read at the moment of use; nothing
  /// rebuilds on it.
  static VoidCallback? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<FlowClose>()?.onClose;

  /// The question to ask before [of] closes the flow, or null for none.
  static Future<bool> Function(BuildContext context)? confirmOf(
          BuildContext context) =>
      context.getInheritedWidgetOfExactType<FlowClose>()?.confirmLeave;

  @override
  bool updateShouldNotify(FlowClose oldWidget) =>
      (oldWidget.onClose == null) != (onClose == null) ||
      (oldWidget.confirmLeave == null) != (confirmLeave == null);
}

/// The host's `onClose`, told at most once however many ways one showing of
/// the flow ends: the close that pops the flow's route, that pop reaching the
/// sheet's PopScope, and the route's Future completing all report the same
/// close. Null for no callback.
VoidCallback? closeOnce(VoidCallback? onClose) {
  if (onClose == null) return null;
  var told = false;
  return () {
    if (told) return;
    told = true;
    onClose();
  };
}
