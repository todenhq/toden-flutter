import 'package:flutter/widgets.dart';

/// Rebuilds everything under it when the flow's [language] changes.
///
/// Screens read their words through `context.verificationText`, which reads
/// the flow's config without listening to it, and many of them are const, so a
/// language picked in the header (widgets/language_picker.dart) would reach
/// only the widgets that happen to rebuild. This marks every widget below it
/// for a rebuild in the same frame, the way a hot reload does, so each screen
/// reads its words again in the new language while keeping its state (typed
/// answers, a camera, a scroll position).
class FlowLanguageRebuild extends StatefulWidget {
  const FlowLanguageRebuild({
    super.key,
    required this.language,
    required this.child,
  });

  /// The flow's language code.
  final String language;
  final Widget child;

  @override
  State<FlowLanguageRebuild> createState() => _FlowLanguageRebuildState();
}

class _FlowLanguageRebuildState extends State<FlowLanguageRebuild> {
  bool _changed = false;

  @override
  void didUpdateWidget(FlowLanguageRebuild oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.language != widget.language) _changed = true;
  }

  @override
  Widget build(BuildContext context) {
    if (_changed) {
      _changed = false;
      // Marking widgets below the one being built is allowed during build;
      // they are built after it, in this frame.
      (context as Element).visitChildren(_markForRebuild);
    }
    return widget.child;
  }
}

void _markForRebuild(Element element) {
  element.markNeedsBuild();
  element.visitChildren(_markForRebuild);
}
