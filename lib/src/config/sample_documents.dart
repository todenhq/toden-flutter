// Sandbox sample documents: the server's own invented, SPECIMEN-marked images
// a tester can pick in place of capturing or uploading a real document.
// Offered only where the server says the environment is Sandbox (`/config`),
// never from the key's prefix. Mirrors the web SDK's lib/sample-documents.ts.
//
// A picked sample's bytes stand in for the photo. The bytes are remembered as
// that sample, so the upload names the sample's id instead of sending them
// (ApiService.upload) and the server stores its own copy.

import 'dart:typed_data';

/// One of the server's Sandbox sample documents (`GET /api/v1/sample-documents`).
class SampleDocument {
  const SampleDocument({
    required this.id,
    required this.kind,
    required this.label,
    required this.mediaTypes,
    this.documents,
    this.backId,
    required this.imageUrl,
    required this.width,
    required this.height,
  });

  /// The id the upload names.
  final String id;

  /// `id_front`, `id_back`, `passport`, `proof_of_address`, `supporting_document`
  /// or `business_document`.
  final String kind;

  /// A short English name from the server.
  final String label;

  /// The upload types it may stand in for.
  final List<String> mediaTypes;

  /// The specific documents it is, by the keys an input asks with (a proof of
  /// address kind, a supporting document's key). Null from an older server,
  /// which then offers no sample for an input that names its document.
  final List<String>? documents;

  /// On an ID card front: the id of the same card's back. Null from an older
  /// server, and on every other sample.
  final String? backId;

  /// A public URL of the image.
  final String imageUrl;
  final int width;
  final int height;

  /// Null for an entry that is not a sample (a server that answers otherwise).
  static SampleDocument? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final kind = json['kind'];
    final url = json['imageUrl'];
    if (id is! String || kind is! String || url is! String) return null;
    return SampleDocument(
      id: id,
      kind: kind,
      label: json['label'] is String ? json['label'] as String : id,
      mediaTypes: [
        for (final t in (json['mediaTypes'] is List ? json['mediaTypes'] as List : const [])) if (t is String) t,
      ],
      documents: json['documents'] is List
          ? [for (final d in json['documents'] as List) if (d is String) d]
          : null,
      backId: json['backId'] is String ? json['backId'] as String : null,
      imageUrl: url,
      width: json['width'] is num ? (json['width'] as num).toInt() : 1,
      height: json['height'] is num ? (json['height'] as num).toInt() : 1,
    );
  }
}

/// PURE. Whether samples are offered in this server environment: Sandbox only.
/// Sandbox and Development (2026-12-11), never Production.
bool sampleDocumentsOffered(String? environment) =>
    environment == 'SANDBOX' || environment == 'DEVELOPMENT';

/// PURE. The samples that fit an input of upload [type]. An ID side gets that
/// side of that kind of document ([passport] for a passport's front). Any
/// other input gets only the samples that ARE the [document] it asks for (a
/// proof of address kind, a supporting document's key, `signature` for one
/// that can be drawn, or a company document type), so an "Identity slip" is
/// never offered an employment letter (2026-12-11), and nothing at all when no
/// sample is that document, none is named, or the server is too old to say.
///
/// [documents] asks for any of several: a company document group, whose
/// ticked documents are alternatives (2026-12-12).
List<SampleDocument> samplesForInput(
  List<SampleDocument> samples,
  String type, {
  bool passport = false,
  String? document,
  List<String> documents = const [],
}) {
  final usable = samples.where((s) => s.mediaTypes.contains(type));
  if (type == 'document_front') {
    return usable.where((s) => s.kind == (passport ? 'passport' : 'id_front')).toList();
  }
  if (type == 'document_back') return usable.where((s) => s.kind == 'id_back').toList();
  final wanted = [if (document != null && document.isNotEmpty) document, ...documents];
  if (wanted.isEmpty) return const [];
  return usable.where((s) => wanted.any((key) => s.documents?.contains(key) ?? false)).toList();
}

/// PURE. Which of a company document group's documents a picked sample is:
/// the first the group lists that the sample is, so the upload is filed as
/// the document it really is. Null when it is none of them.
String? groupDocumentOf(SampleDocument sample, List<String> groupDocuments) {
  for (final key in groupDocuments) {
    if (sample.documents?.contains(key) ?? false) return key;
  }
  return null;
}

/// The document key a sample signature is listed under.
const _signatureDocument = 'signature';

/// PURE. The document a supporting document slot asks a sample for: a slot
/// that can be signed on screen is a signature whatever the author keyed it,
/// and any other is its own key. (A draw-only slot takes strokes, so it shows
/// no sample.)
String supportingSampleDocument(String key, {required bool drawable}) =>
    drawable ? _signatureDocument : key;

/// PURE. The back that goes with a picked front: the card's own back, which
/// the server names on the front (`backId`), so a front brings the same
/// holder's back. An older server names none, and then the first ID card back
/// is used.
SampleDocument? backSampleFor(List<SampleDocument> samples, SampleDocument front) {
  if (front.kind != 'id_front') return null;
  bool isBack(SampleDocument s) => s.kind == 'id_back' && s.mediaTypes.contains('document_back');
  if (front.backId != null) {
    for (final s in samples) {
      if (s.id == front.backId && isBack(s)) return s;
    }
  }
  for (final s in samples) {
    if (isBack(s)) return s;
  }
  return null;
}

/// PURE. Whether an ID type is a passport, whose sample is the passport page.
bool isPassportIdType(String? idType) => idType != null && idType.toLowerCase().contains('passport');

/// A picked sample, ready to stand in for a capture.
class PickedSample {
  const PickedSample(this.sample, this.bytes);
  final SampleDocument sample;

  /// Its image, already remembered as this sample.
  final Uint8List bytes;
}

// Kept on the bytes object itself, so the photo keeps it wherever it goes and
// it is dropped with it.
final Expando<String> _sampleIds = Expando<String>('sampleId');

/// Remembers that [bytes] are the server's sample [sampleId].
void rememberSampleBytes(Uint8List bytes, String sampleId) => _sampleIds[bytes] = sampleId;

/// The sample [bytes] are, when they are one.
String? sampleIdOfBytes(Uint8List bytes) => _sampleIds[bytes];
