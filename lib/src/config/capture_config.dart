import 'package:camera/camera.dart';
import 'package:video_compress/video_compress.dart';

/// Central tuning knobs for capture resolution and post-capture compression.
///
/// ## Compression strategy
///
/// We capture both a video and a still image for liveness, and both a video and
/// a still image for document. Each artifact is compressed by how much quality
/// it actually needs:
///
///   * **Video (liveness + document) — aggressive.** The video only proves the
///     capture happened; it isn't used for matching/OCR. A clip over
///     [videoTargetBytes] is re-encoded with [videoPresets] in turn. This is
///     the main lever for video size — it works regardless of the camera
///     resolution preset.
///   * **Selfie still — moderate.** Captured at [livenessResolution] and
///     compressed at [selfieImageQuality] (80) within
///     [selfieMinWidth]×[selfieMinHeight]. Plenty of detail for facial matching.
///   * **Document still — conservative (OCR-critical).** The server OCR has to
///     read small text (ID numbers, dates), so the document camera stays at
///     [documentResolution] (high) and the still is compressed at the higher
///     [documentImageQuality] (90) and never scaled below
///     [documentMinWidth]×[documentMinHeight].
///
/// ## Why the document camera is not `medium`
///
/// The still photo and the recorded video come from the **same**
/// [CameraController], so lowering the document preset to `medium` (~480p) would
/// also shrink the OCR still below a readable size. Instead the document camera
/// stays high and its *video* is shrunk by [videoPresets] at encode
/// time. Liveness is [livenessResolution] (`veryHigh`) for the same reason: the
/// selfie and the recording come from its frames. Face detection does not need
/// them whole and is sent a cut-down copy (liveness/detection_frame.dart).
class CaptureConfig {
  CaptureConfig._();

  // ── Camera capture resolution ──────────────────────────────────────────────

  /// Liveness/selfie camera preset. `veryHigh` is true 1080p (`high` is only
  /// 720p in the camera plugin) — the selfie carries the facial-matching quality
  /// burden, so it must stay sharp. The recorded liveness *video* is shrunk by
  /// [videoPresets] at encode time, not by lowering the camera preset.
  static const ResolutionPreset livenessResolution = ResolutionPreset.veryHigh;

  /// Document camera preset. `veryHigh` (~1080p) — bumped from `high` (~720p),
  /// which was the real cause of soft document captures: at 720p the fine detail
  /// in ID numbers/dates simply wasn't there, so raising JPEG quality alone
  /// couldn't recover it. 1080p doubles the linear detail (matches the selfie
  /// path) so OCR has sharp text to read. The document *video* is still shrunk
  /// by [videoPresets] at encode time, so the higher preset doesn't bloat it.
  static const ResolutionPreset documentResolution = ResolutionPreset.veryHigh;

  // ── Video re-encode (aggressive) ────────────────────────────────────────────

  /// A recorded clip under this is sent as it is; a larger one is re-encoded
  /// (services/video_upload_plan.dart). Small enough for a phone hotspot.
  static const int videoTargetBytes = 5 * 1024 * 1024;

  /// The presets tried in turn until a clip is under [videoTargetBytes].
  /// `video_compress` only exposes discrete presets (no bitrate knob).
  /// `MediumQuality` keeps the clip clear; `Res640x480Quality` is a second
  /// encode on another export path; `LowQuality` is the last resort, because a
  /// small clip still reaches Core and no clip at all sends a passed
  /// verification to review.
  static const List<VideoQuality> videoPresets = [
    VideoQuality.MediumQuality,
    VideoQuality.Res640x480Quality,
    VideoQuality.LowQuality,
  ];

  /// How long all the encodes of one clip may take together. The plugin has no
  /// time limit of its own, and the document and liveness steps wait for it.
  static const Duration videoShrinkBudget = Duration(seconds: 45);

  // ── Selfie still image (moderate, but kept sharp) ────────────────────────────

  /// Starting JPEG quality for the selfie. The encoder steps this down (never the
  /// resolution) until the file fits [selfieMaxBytes], so facial detail is kept
  /// while the size stays under the upload budget.
  static const int selfieImageQuality = 88;

  /// Upper bound on the encoded selfie file size. Kept under ~1 MB so uploads are
  /// fast and well within the server's media limit, while staying high enough for
  /// reliable liveness + facial comparison.
  static const int selfieMaxBytes = 950 * 1024;

  /// Minimum quality the size-fit loop will drop to before it resorts to scaling
  /// down — keeps the face from going soft/blocky.
  static const int selfieMinQuality = 70;

  /// Cap on the selfie's longest edge (px). 1080 keeps ample facial detail for
  /// matching while keeping files small; never upscaled, never squeezed square.
  static const int selfieMaxLongEdge = 1080;

  /// The face region is brightened only when its mean luminance (0–255) falls
  /// below this — fixes backlit/underexposed selfies without touching good ones.
  static const int selfieDarkThreshold = 115;

  /// Light unsharp-mask blend applied to the selfie (0 = off, 1 = full sharpen
  /// kernel). Enhances edge/feature definition; keep modest to avoid halos/noise.
  static const double selfieSharpenAmount = 0.6;

  // ── Document still image (conservative — OCR-critical) ───────────────────────

  /// Higher quality (was 90) to preserve fine text edges now that the capture is
  /// 1080p — pairs with the resolution bump for a clearer document.
  static const int documentImageQuality = 95;

  /// Don't downscale the document below ~1080p — keeps OCR text legible. Raised
  /// alongside [documentResolution] so the sharper capture isn't shrunk away.
  /// Applies to a photo picked from the device ([compressDocumentImage]).
  static const int documentMinWidth = 1440;
  static const int documentMinHeight = 1440;

  /// The longer side a camera photo of a document may have, the web SDK's:
  /// above what a crop of the camera's photo gives, so it is never scaled down
  /// and a card's barcode keeps its bars.
  static const int documentMaxDimension = 2600;

  /// The quality the native camera hands its photo over at, before the crop.
  /// That copy is never uploaded (the crop writes the one that is), so it is
  /// kept whole: turning it upright re-encodes it, and at 95 that was a lossy
  /// pass the barcode paid for.
  static const int documentCaptureHandoverQuality = 100;
}

/// The size that brings a [width] by [height] document photo inside
/// [CaptureConfig.documentMaxDimension] by its longer side, keeping its shape;
/// null when it is already inside. Pure, for tests.
({int width, int height})? documentStillResize(int width, int height) {
  const limit = CaptureConfig.documentMaxDimension;
  final longest = width > height ? width : height;
  if (longest <= limit || longest <= 0) return null;
  final scale = limit / longest;
  return (
    width: (width * scale).round().clamp(1, limit),
    height: (height * scale).round().clamp(1, limit),
  );
}
