import 'package:crypto/crypto.dart';

import '../presence/presence_report_proof.dart' show boundChallenge;
import '../services/device_attestation.dart';
import '../services/device_intel_platform.dart';

// ─── Signed capture: the platform's proof over the uploaded files ───────────
//
// The app hashes the exact bytes it uploads for the selfie, the liveness video
// and, on an iPhone with a Face ID camera, its depth frame
// (liveness/depth_frame.dart), and for every document photo its own camera
// took (2026-12-13: the ID's sides, proof of address, the premises photo,
// supporting and company documents; never a file or photo the person picked),
// writes the digest text below over those hashes, and asks the platform
// (App Attest on iPhone, Play Integrity on Android) to sign
// SHA-256(challenge || SHA-256(digest)), the same binding a presence report
// uses. Core hashes each upload as it arrives and checks both agree before it
// checks the signature, so a verified proof means these files came from the
// genuine app on a genuine device. Best-effort: anything that cannot be proved
// (a simulator, no Play Integrity project, an error, the time budget) is left
// off and the verification goes without it.
//
// `captureDigestText` is the wire contract, mirrored by kyc-core
// (lib/liveness-capture/signed-capture.ts) and the React Native SDK. All share
// one test vector: change it in every copy in the same commit, or no capture
// ever verifies.

/// The uploads a signed capture covers, in the digest's order.
const kSignedCaptureSlots = ['selfie', 'livenessVideo', 'livenessDepth'];

/// The slots with a line in every digest, empty when not sent. The depth
/// frame came later (2026-11-19) and adds its line only when one was sent, so
/// a proof without one reads exactly as it did before.
const _alwaysListedSlots = ['selfie', 'livenessVideo'];

/// Lowercase hex SHA-256 of [bytes]: what Core records for an upload.
String uploadSha256(List<int> bytes) => sha256.convert(bytes).toString();

/// An upload's hash, kept with the media id the upload came back as.
typedef UploadHash = ({String mediaId, String sha256});

/// The hashes to sign, by slot: only those whose media id is still the one
/// the verification sends ([sent]), so a retake or a restored session can
/// never sign a file the verification does not name.
Map<String, String> signableUploads({
  required Map<String, String?> sent,
  required Map<String, UploadHash> uploaded,
}) =>
    {
      for (final MapEntry(key: slot, value: upload) in uploaded.entries)
        if (sent[slot] == upload.mediaId) slot: upload.sha256,
    };

/// A document file to sign: the media id its upload came back as, and the
/// SHA-256 of the bytes sent.
typedef SignedFile = ({String mediaId, String sha256});

/// The media ids a digest line can carry: never a colon or a line break.
final RegExp _kSignableMediaId = RegExp(r'^[A-Za-z0-9_-]{1,128}$');

/// [files] as the digest lists them: valid ids only, each once (the first
/// wins), hashes in lowercase, sorted by media id (plain code-unit order, as
/// every other copy sorts).
List<SignedFile> normalisedSignedFiles(Iterable<SignedFile> files) {
  final byId = <String, String>{};
  for (final file in files) {
    if (!_kSignableMediaId.hasMatch(file.mediaId)) continue;
    byId.putIfAbsent(file.mediaId, () => file.sha256.toLowerCase());
  }
  final ids = byId.keys.toList()..sort((a, b) => a.compareTo(b));
  return [for (final id in ids) (mediaId: id, sha256: byId[id]!)];
}

/// The document files a request may sign: the media ids it carries
/// ([requestDocumentMediaIds]) whose upload this app's camera took and hashed
/// ([cameraHashes], by media id). A picked file was never hashed, so it is
/// never signed.
List<SignedFile> documentFilesToSign({
  required Iterable<String> sent,
  required Map<String, String> cameraHashes,
}) =>
    normalisedSignedFiles([
      for (final id in sent)
        if (cameraHashes[id] case final hash?) (mediaId: id, sha256: hash),
    ]);

/// Every document media id a /verify request body carries: the ID's sides
/// (single or each check's), proof of address, the premises photo, supporting
/// and company documents. Never the selfie, a recording or a silent frame.
Set<String> requestDocumentMediaIds(Map<String, dynamic> request) {
  final ids = <String>{};
  void add(Object? id) {
    if (id is String && id.isNotEmpty) ids.add(id);
  }

  final media = request['mediaIds'];
  if (media is Map) {
    for (final key in const ['documentFront', 'documentBack', 'proofOfAddress', 'addressPhoto']) {
      add(media[key]);
    }
  }
  final checks = request['idChecks'];
  if (checks is List) {
    for (final check in checks) {
      if (check is Map) {
        add(check['documentFront']);
        add(check['documentBack']);
      }
    }
  }
  void addListed(Object? list) {
    if (list is! List) return;
    for (final entry in list) {
      if (entry is Map) add(entry['mediaId']);
    }
  }

  addListed(request['supportingDocuments']);
  final business = request['business'];
  if (business is Map) addListed(business['documents']);
  return ids;
}

/// The liveness uploads a /verify request body names, by slot, for
/// [signableUploads]'s `sent`.
Map<String, String?> requestLivenessMediaIds(Map<String, dynamic> request) {
  final media = request['mediaIds'];
  return {
    for (final slot in kSignedCaptureSlots)
      slot: media is Map && media[slot] is String ? media[slot] as String : null,
  };
}

/// The text the platform's proof covers: one line per upload, empty for a
/// selfie or video that was not sent; the depth frame's line only when sent;
/// then one line per signed document file (2026-12-13), sorted by media id,
/// so a proof without one reads exactly as it did before.
String captureDigestText(Map<String, String> media,
    [Iterable<SignedFile> files = const []]) {
  final depth = media['livenessDepth'] ?? '';
  return [
    'toden-capture-v1',
    for (final slot in _alwaysListedSlots)
      '$slot:${(media[slot] ?? '').toLowerCase()}',
    if (depth.isNotEmpty) 'livenessDepth:${depth.toLowerCase()}',
    for (final file in normalisedSignedFiles(files))
      'file:${file.mediaId}:${file.sha256}',
  ].join('\n');
}

/// [device] with [proof] beside its liveness claim. The device block is the
/// request's own map, completed in place once the request has said which
/// files it carries. Nothing changes without a proof.
void addCaptureProof(Map<String, dynamic>? device, Map<String, dynamic>? proof) {
  if (device == null || proof == null) return;
  final integrity = device['integrity'];
  device['integrity'] = {
    if (integrity is Map) ...integrity.cast<String, dynamic>(),
    'captureProof': proof,
  };
}

/// `integrity.captureProof` for the verification, or null when there is
/// nothing to sign or the platform gave no proof. One attestation covers the
/// liveness uploads in [media] and the document [files] together. Never
/// throws; bounded by [budget] like every other attestation.
Future<Map<String, dynamic>?> signCapture({
  required Map<String, String> media,
  Iterable<SignedFile> files = const [],
  required String? platform,
  required DeviceIntelPlatform native,
  required ChallengeFetcher fetchChallenge,
  String? cloudProjectNumber,
  Duration budget = kAttestationBudget,
}) async {
  final signed = {
    for (final slot in kSignedCaptureSlots)
      if (media[slot] != null) slot: media[slot]!.toLowerCase(),
  };
  final documents = normalisedSignedFiles(files);
  if (signed.isEmpty && documents.isEmpty) return null;
  final digestText = captureDigestText(signed, documents);
  final attestation = await collectAttestation(
    platform: platform,
    native: native,
    fetchChallenge: fetchChallenge,
    cloudProjectNumber: cloudProjectNumber,
    budget: budget,
    bindChallenge: (challenge) => boundChallenge(challenge, digestText),
  );
  if (attestation == null) return null;
  return {
    'media': signed,
    if (documents.isNotEmpty)
      'files': [
        for (final file in documents) {'mediaId': file.mediaId, 'sha256': file.sha256},
      ],
    'attestation': attestation,
  };
}
