import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../config/theme.dart';

// ─── The step's pinned footer ────────────────────────────────────────────────
//
// What a step pins between its scrolling body and "Protected by": "Use a
// sample document" on proof of address and on the supporting and company
// documents, which a tester must see without scrolling (user, 2026-12-12).
// A step wraps it in [StepFooter]; the sheet draws it in [StepFooterOutlet], a
// sibling of the body, so it never scrolls away and never lies over the
// body's content. It holds only while the StepFooter is mounted. Mirrors RN's
// components/StepFooter.tsx and the web SDK's components/step-footer-slot.tsx.
//
// The child is built in the outlet, under the same ProviderScope, theme and
// text scope as the step, and keeps its state there for as long as its
// StepFooter lives.

/// The footers on screen, oldest first.
class StepFooterController extends ChangeNotifier {
  final Map<Object, Widget> _entries = {};
  bool _scheduled = false;
  bool _disposed = false;

  List<MapEntry<Object, Widget>> get entries =>
      _entries.entries.toList(growable: false);

  /// Puts or replaces the footer of one StepFooter, keeping its place.
  void put(Object id, Widget child) {
    if (identical(_entries[id], child)) return;
    _entries[id] = child;
    _changed();
  }

  /// Drops it, when its step (or the branch that drew it) goes.
  void remove(Object id) {
    if (_entries.remove(id) != null) _changed();
  }

  // A StepFooter puts during its build and removes during its dispose, when
  // the tree is locked: the outlet is told after the frame instead.
  void _changed() {
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase != SchedulerPhase.persistentCallbacks &&
        binding.schedulerPhase != SchedulerPhase.postFrameCallbacks) {
      notifyListeners();
      return;
    }
    if (_scheduled) return;
    _scheduled = true;
    binding.addPostFrameCallback((_) {
      _scheduled = false;
      if (!_disposed) notifyListeners();
    });
    binding.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class StepFooterScope extends InheritedWidget {
  const StepFooterScope(
      {super.key, required this.controller, required super.child});

  final StepFooterController controller;

  /// Null outside a sheet: a StepFooter there draws its child in place.
  static StepFooterController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StepFooterScope>()?.controller;

  @override
  bool updateShouldNotify(StepFooterScope oldWidget) =>
      oldWidget.controller != controller;
}

/// Owns the sheet's footer controller and hands it down.
class StepFooterHost extends StatefulWidget {
  const StepFooterHost({super.key, required this.child});

  final Widget child;

  @override
  State<StepFooterHost> createState() => _StepFooterHostState();
}

class _StepFooterHostState extends State<StepFooterHost> {
  final StepFooterController _controller = StepFooterController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      StepFooterScope(controller: _controller, child: widget.child);
}

/// Pins [child] above "Protected by" while this is mounted.
class StepFooter extends StatefulWidget {
  const StepFooter({super.key, required this.child});

  final Widget child;

  @override
  State<StepFooter> createState() => _StepFooterState();
}

class _StepFooterState extends State<StepFooter> {
  final Object _id = Object();
  StepFooterController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = StepFooterScope.maybeOf(context);
    if (next != _controller) {
      _controller?.remove(_id);
      _controller = next;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return widget.child;
    // Every build: the child carries the step's latest handlers.
    controller.put(_id, widget.child);
    return const SizedBox.shrink();
  }

  @override
  void dispose() {
    _controller?.remove(_id);
    super.dispose();
  }
}

/// Where the sheet draws the pinned footers: between the step's body and
/// PoweredBy, at the body's side padding. Nothing when none is pinned.
class StepFooterOutlet extends StatelessWidget {
  const StepFooterOutlet({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = StepFooterScope.maybeOf(context);
    if (controller == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final entries = controller.entries;
        if (entries.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: UiSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final entry in entries)
                KeyedSubtree(key: ObjectKey(entry.key), child: entry.value),
            ],
          ),
        );
      },
    );
  }
}
