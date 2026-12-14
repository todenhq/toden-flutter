package co.toden.flutter

import android.util.Log
import androidx.annotation.OptIn
import androidx.camera.camera2.interop.Camera2CameraInfo
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.CameraInfo
import androidx.camera.core.CameraSelector

/**
 * The cameras the document camera can open, for Dart's "Select camera" list
 * (config/camera_choice.dart names them, so the words are the camera plugin
 * path's and React Native's).
 *
 * Each camera is CameraX's own entry (`availableCameraInfos`), reported by its
 * Camera2 id (stable on the device, and what [selectorFor] reopens), the way
 * it faces and its kind of lens. One entry per id: a logical camera is listed
 * once, as the combined camera it is, and its physical lenses only when the
 * system lists them as cameras of their own, as the iPhone list keeps the
 * single lenses beside the combined ones.
 *
 * The kind is the rule the React Native SDK's camera library applies on
 * Android, so both SDKs name a camera alike: a logical camera over 2, 3 or 4
 * physical lenses is `dual`, `triple` or `quad`; otherwise a lens wider than
 * its side's default camera is `ultraWide`, a narrower one `telephoto`, and
 * the rest `wide`.
 */
object DocumentCameraList {
  private const val TAG = "KycDocumentCamera"

  /** One camera as the channel reports it. */
  data class Entry(val id: String, val facing: String, val lens: String) {
    fun toMap(): Map<String, Any> = mapOf("id" to id, "facing" to facing, "lens" to lens)
  }

  /** PURE. CameraX's lens facing in the channel's words. */
  fun facingOf(lensFacing: Int): String = when (lensFacing) {
    CameraSelector.LENS_FACING_BACK -> "back"
    CameraSelector.LENS_FACING_FRONT -> "front"
    else -> "external"
  }

  /** PURE. The kind of camera, from its physical lens count (0 or 1 for a
   *  single lens) and CameraX's intrinsic zoom ratio (its view against the
   *  default camera of its side; 1 when unknown). */
  fun lensOf(physicalLenses: Int, intrinsicZoomRatio: Float): String = when {
    physicalLenses == 2 -> "dual"
    physicalLenses == 3 -> "triple"
    physicalLenses == 4 -> "quad"
    physicalLenses > 4 -> "unknown"
    intrinsicZoomRatio < 1f -> "ultraWide"
    intrinsicZoomRatio > 1f -> "telephoto"
    else -> "wide"
  }

  /** PURE. The first entry of each id, in order. */
  fun distinct(entries: List<Entry>): List<Entry> = entries.distinctBy { it.id }

  /** The camera's Camera2 id, or null when CameraX cannot say. */
  @OptIn(ExperimentalCamera2Interop::class)
  fun idOf(info: CameraInfo): String? = try {
    Camera2CameraInfo.from(info).cameraId
  } catch (e: Exception) {
    null
  }

  /** The cameras to offer; a camera that cannot be read is left out. */
  fun list(infos: List<CameraInfo>): List<Entry> = distinct(
    infos.mapNotNull { info ->
      try {
        val id = idOf(info) ?: return@mapNotNull null
        Entry(id, facingOf(info.lensFacing), lensOf(physicalLensesOf(info), info.intrinsicZoomRatio))
      } catch (e: Exception) {
        Log.w(TAG, "camera not listed: ${e.message}")
        null
      }
    },
  )

  /** Opens exactly the camera with this Camera2 id; binding throws when the
   *  device no longer has it. */
  fun selectorFor(id: String): CameraSelector = CameraSelector.Builder()
    .addCameraFilter { infos -> infos.filter { idOf(it) == id } }
    .build()

  /** The physical lenses behind a logical camera; 0 for a single lens. The
   *  map holds the camera itself and each of its physical lenses. */
  @OptIn(ExperimentalCamera2Interop::class)
  private fun physicalLensesOf(info: CameraInfo): Int =
    (Camera2CameraInfo.from(info).cameraCharacteristicsMap.size - 1).coerceAtLeast(0)
}
