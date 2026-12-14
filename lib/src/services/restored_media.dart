import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_service.dart';

// ─── Previews for uploads a resumed session brought back ─────────────────────
//
// Saved progress carries media ids, never bytes, so a session closed and
// reopened has its uploads as ids alone: the ID sides, proof of address,
// company documents and supporting documents (a drawn signature among them).
// The server serves those files back for preview
// (api_session_media.dart), and only the ids its saved progress holds, so the
// SDK asks only for ids that came back with the restored progress: a fresh
// upload has its own bytes and never asks.
//
// One request per media id for the session: the Future is kept, so every
// screen showing the same upload shares it and a step left and entered again
// draws at once. A 404 is the server's answer for good. Any other failure may
// be asked again by a widget built later, never by the one that saw it fail
// (that would loop).

/// Fetches one restored upload's preview: the api's
/// [VerificationApiSessionMedia.sessionMediaPreview].
typedef SessionMediaFetch = Future<SessionMediaPreview> Function(
    String sessionId, String mediaId);

/// PURE. The media ids in a saved progress snapshot the server serves back
/// for preview: document kinds only, never the selfie or a recording.
Set<String> restoredPreviewIdsOf(Map<String, dynamic> progress) {
  final ids = <String>{};
  void add(Object? id) {
    if (id is String && id.isNotEmpty) ids.add(id);
  }

  Map<String, dynamic> mapOf(Object? v) =>
      v is Map ? v.cast<String, dynamic>() : const {};
  List<Object?> listOf(Object? v) => v is List ? v : const [];

  final mediaIds = mapOf(progress['mediaIds']);
  add(mediaIds['documentFront']);
  add(mediaIds['documentBack']);
  add(mediaIds['proofOfAddress']);
  final data = mapOf(progress['data']);
  for (final row in listOf(data['supportingDocuments'])) {
    add(mapOf(row)['mediaId']);
  }
  for (final row in listOf(mapOf(data['businessApplication'])['documents'])) {
    add(mapOf(row)['mediaId']);
  }
  for (final row in listOf(data['multiIdSlots'])) {
    add(mapOf(row)['documentFront']);
    add(mapOf(row)['documentBack']);
  }
  return ids;
}

/// One restored upload's preview, shared by everything that shows it.
class RestoredPreview {
  RestoredPreview._();

  late final Future<SessionMediaPreview?> future;

  /// True once [future] has settled; [value] is then the file, or null when
  /// it could not be had.
  bool get isDone => _done;
  SessionMediaPreview? get value => _value;

  bool _done = false;
  SessionMediaPreview? _value;

  /// A failure that is not the server's final answer (a 404).
  bool _retryable = false;
}

/// The flow's restored uploads and their previews. Scoped per flow by
/// verificationFlowOverrides; told about a session by the notifier as it
/// restores the session's progress.
class RestoredMedia {
  String? _sessionId;
  SessionMediaFetch? _fetch;
  final Set<String> _ids = {};
  final Map<String, RestoredPreview> _previews = {};

  /// The session [sessionId] restored progress naming [mediaIds], whose
  /// previews [fetch] reads. Another session starts the list again.
  void remember({
    required String sessionId,
    required Iterable<String> mediaIds,
    required SessionMediaFetch fetch,
  }) {
    if (_sessionId != sessionId) {
      _ids.clear();
      _previews.clear();
    }
    _sessionId = sessionId;
    _fetch = fetch;
    _ids.addAll(mediaIds.where((id) => id.isNotEmpty));
  }

  /// Whether [mediaId] came back with restored progress.
  bool isRestored(String? mediaId) => mediaId != null && _ids.contains(mediaId);

  /// The preview of [mediaId], or null when it is not a restored upload (a
  /// fresh one, or nothing was restored). Asked once and shared; a failure
  /// other than a 404 is asked again by the next caller.
  RestoredPreview? preview(String? mediaId) {
    final sessionId = _sessionId;
    final fetch = _fetch;
    if (sessionId == null || fetch == null || !isRestored(mediaId)) {
      return null;
    }
    final id = mediaId!;
    final key = '$sessionId/$id';
    final kept = _previews[key];
    if (kept != null && !(kept.isDone && kept._retryable)) return kept;
    final preview = RestoredPreview._();
    preview.future = fetch(sessionId, id).then<SessionMediaPreview?>(
      (file) {
        preview
          .._value = file
          .._done = true;
        return file;
      },
      onError: (Object error) {
        preview
          .._done = true
          .._retryable =
              !(error is VerificationApiException && error.statusCode == 404);
        return null;
      },
    );
    _previews[key] = preview;
    return preview;
  }
}

/// The flow's [RestoredMedia]. Overridden per flow by
/// verificationFlowOverrides, so one flow's restored uploads never reach
/// another's.
final restoredMediaProvider = Provider<RestoredMedia>((ref) => RestoredMedia());

/// The flow's [RestoredMedia] from [context], or null outside a flow (a
/// widget drawn on its own, with no ProviderScope above it).
RestoredMedia? restoredMediaOf(BuildContext context) {
  final scope = context
      .getElementForInheritedWidgetOfExactType<UncontrolledProviderScope>()
      ?.widget;
  return scope is UncontrolledProviderScope
      ? scope.container.read(restoredMediaProvider)
      : null;
}
