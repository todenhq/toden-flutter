package co.toden.flutter

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DocumentCameraModeTest {
  @Test
  fun theScanKeepsItsAnalysisWhenNothingIsSent() {
    assertTrue(DocumentCameraMode.fromArgs(null).analyze)
    assertTrue(DocumentCameraMode.fromArgs(emptyMap<String, Any>()).analyze)
    assertTrue(DocumentCameraMode().analyze)
  }

  @Test
  fun onlyAnExplicitFalseTurnsAnalysisOff() {
    assertFalse(DocumentCameraMode.fromArgs(mapOf("analyze" to false)).analyze)
    assertTrue(DocumentCameraMode.fromArgs(mapOf("analyze" to true)).analyze)
    // Anything that is not a boolean false is the scan's camera.
    assertTrue(DocumentCameraMode.fromArgs(mapOf("analyze" to "false")).analyze)
    assertTrue(DocumentCameraMode.fromArgs(mapOf("analyze" to null)).analyze)
    assertTrue(DocumentCameraMode.fromArgs("analyze").analyze)
  }

  @Test
  fun aPickedCameraIsReadOnlyFromANonBlankString() {
    assertNull(DocumentCameraMode.fromArgs(null).cameraId)
    assertNull(DocumentCameraMode.fromArgs(mapOf("analyze" to false)).cameraId)
    assertNull(DocumentCameraMode.fromArgs(mapOf("cameraId" to "")).cameraId)
    assertNull(DocumentCameraMode.fromArgs(mapOf("cameraId" to 2)).cameraId)
    assertEquals("2", DocumentCameraMode.fromArgs(mapOf("cameraId" to "2")).cameraId)
    val photo = DocumentCameraMode.fromArgs(mapOf("analyze" to false, "cameraId" to "0"))
    assertFalse(photo.analyze)
    assertEquals("0", photo.cameraId)
  }
}
