import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

// ─── Screen reader announcements ─────────────────────────────────────────────
//
// The explicit announcement path the phone step uses on iOS, where its status
// line and error card have no live region (design 5.4). Announcements asked
// for during one frame go out as ONE message after it, errors first: two
// announcements sent together cut each other off on VoiceOver (M5R2-10).
// Sent on the platform channel directly: `SemanticsService.announce` is
// deprecated on the Flutter CI pins and its replacement does not exist at
// the package's 3.27 floor.

class _Announcement {
  final int viewId;
  final int direction;
  final String message;
  final bool first;
  const _Announcement(this.viewId, this.direction, this.message, this.first);
}

final List<_Announcement> _queued = [];
final RegExp _sentenceEnd = RegExp(r'[.!?…]$');

/// Says [message] through the screen reader after this frame; [first] puts
/// it ahead of the frame's other announcements (an error before a status).
void announceToScreenReader(BuildContext context, String message,
    {bool first = false}) {
  if (message.trim().isEmpty) return;
  if (_queued.isEmpty) {
    SchedulerBinding.instance
      ..addPostFrameCallback((_) => _flush())
      ..ensureVisualUpdate();
  }
  _queued.add(_Announcement(View.of(context).viewId,
      Directionality.of(context).index, message, first));
}

void _flush() {
  final batch = [
    ..._queued.where((a) => a.first),
    ..._queued.where((a) => !a.first),
  ];
  _queued.clear();
  if (batch.isEmpty) return;
  final message = batch.length == 1
      ? batch.single.message
      : batch
          .map((a) =>
              _sentenceEnd.hasMatch(a.message) ? a.message : '${a.message}.')
          .join(' ');
  SystemChannels.accessibility.send(<String, dynamic>{
    'type': 'announce',
    'data': <String, dynamic>{
      'viewId': batch.first.viewId,
      'message': message,
      'textDirection': batch.first.direction,
    },
  });
}
