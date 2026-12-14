import 'package:flutter/widgets.dart';

import '../services/api_service.dart' show SessionMediaPreview;
import '../services/restored_media.dart';

// ─── A restored upload, drawn as a fresh one is ──────────────────────────────
//
// Asks the flow's RestoredMedia for [mediaId]'s preview once, when built (and
// again only for another id), and hands the result to [builder]: loading,
// the file, or failed. A media id that is not a restored upload (a fresh
// upload, or no flow above) is `failed` at once and never asks, so the caller
// draws the placeholder it always drew.

enum RestoredMediaLoad { loading, ready, failed }

typedef RestoredMediaWidgetBuilder = Widget Function(
  BuildContext context,
  RestoredMediaLoad load,
  SessionMediaPreview? preview,
);

class RestoredMediaView extends StatefulWidget {
  const RestoredMediaView({
    super.key,
    required this.mediaId,
    required this.builder,
  });

  final String mediaId;
  final RestoredMediaWidgetBuilder builder;

  @override
  State<RestoredMediaView> createState() => _RestoredMediaViewState();
}

class _RestoredMediaViewState extends State<RestoredMediaView> {
  RestoredPreview? _preview;
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_asked) _ask();
  }

  @override
  void didUpdateWidget(RestoredMediaView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mediaId != widget.mediaId) _ask();
  }

  void _ask() {
    _asked = true;
    final preview = restoredMediaOf(context)?.preview(widget.mediaId);
    _preview = preview;
    if (preview == null || preview.isDone) return;
    final asked = widget.mediaId;
    preview.future.then((_) {
      // Settled for the id still shown: draw it. One rebuild, no new ask.
      if (mounted && widget.mediaId == asked) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    if (preview == null) {
      return widget.builder(context, RestoredMediaLoad.failed, null);
    }
    if (!preview.isDone) {
      return widget.builder(context, RestoredMediaLoad.loading, null);
    }
    final value = preview.value;
    return widget.builder(
      context,
      value == null ? RestoredMediaLoad.failed : RestoredMediaLoad.ready,
      value,
    );
  }
}
