import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../widgets/ui_alert.dart';
import 'screen_reader_announce.dart';

// ─── Contact verification: the error card ────────────────────────────────────
//
// The step's one alert. Legacy mode is 4.5.0's card exactly. In engine mode
// it follows the status line's rule of one announcement path per platform
// (design 5.4, M5R2-10): elsewhere UiAlert's own live region is the only
// one; on iOS there is no live region and the error is announced through
// the explicit path when it appears and when it changes, ahead of a status
// announced in the same frame, so neither cuts the other off. A phone
// first-send refusal takes the same iOS path in either mode ([announceOnIos],
// A11Y-09): it shows before any answer says which mode the step is in, and
// on iOS the double live region is not dependably spoken. Off iOS it keeps
// 4.5.0's card. A send limit's countdown ([live]) is seen ticking but heard
// once: the card's semantics keep [error], the words as first shown.

class ContactErrorCard extends StatefulWidget {
  final String error;

  /// Engine mode (the phone code engine's panel is on screen).
  final bool engine;

  /// Announce on iOS with no live region, in either mode.
  final bool announceOnIos;

  /// A send limit's ticking words, shown in place of [error] (null: none).
  final String? live;

  const ContactErrorCard({
    super.key,
    required this.error,
    this.live,
    this.engine = false,
    this.announceOnIos = false,
  });

  @override
  State<ContactErrorCard> createState() => _ContactErrorCardState();
}

class _ContactErrorCardState extends State<ContactErrorCard> {
  bool _shown = false;

  bool get _announces =>
      (widget.engine || widget.announceOnIos) &&
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The first call: the card has just appeared with its error.
    if (_shown) return;
    _shown = true;
    if (_announces) announceToScreenReader(context, widget.error, first: true);
  }

  @override
  void didUpdateWidget(ContactErrorCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_announces && widget.error != oldWidget.error) {
      announceToScreenReader(context, widget.error, first: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final live = widget.live;
    if (live != null) {
      return Semantics(
        label: widget.error,
        liveRegion: !_announces,
        excludeSemantics: true,
        child: UiAlert.error(title: live, liveRegion: false),
      );
    }
    if (!widget.engine && !_announces) {
      return Semantics(liveRegion: true, child: UiAlert.error(title: widget.error));
    }
    return UiAlert.error(title: widget.error, liveRegion: !_announces);
  }
}
