package co.toden.flutter

/**
 * What a [DocumentCamera] session runs besides the preview and the still.
 *
 * The scan analyses every frame (text, corners, the side clip). The in-SDK
 * "take a photo" camera wants only the upright preview, the torch and a still,
 * so it starts with [analyze] off: no ImageAnalysis use case is bound at all,
 * which leaves CameraX free to give the preview and the still their best
 * streams.
 *
 * [cameraId] is the camera picked in "Select camera" (its Camera2 id, from
 * [DocumentCameraList]); null opens the default back camera, the automatic
 * choice.
 */
data class DocumentCameraMode(
  val analyze: Boolean = true,
  val cameraId: String? = null,
) {
  companion object {
    /** Read from the `start` call's arguments. Only an explicit
     *  `analyze: false` turns analysis off, so a caller that sends nothing
     *  (the scan, or an older Dart build) gets the scan's camera unchanged.
     *  Only a non-blank string `cameraId` picks a camera. */
    fun fromArgs(args: Any?): DocumentCameraMode {
      val map = args as? Map<*, *>
      return DocumentCameraMode(
        analyze = map?.get("analyze") != false,
        cameraId = (map?.get("cameraId") as? String)?.takeIf { it.isNotBlank() },
      )
    }
  }
}
