package co.toden.flutter

import androidx.camera.core.CameraSelector
import org.junit.Assert.assertEquals
import org.junit.Test

/** The words "Select camera" is built from (DocumentCameraList's pure part). */
class DocumentCameraListTest {
  @Test
  fun facesAsCameraXSays() {
    assertEquals("back", DocumentCameraList.facingOf(CameraSelector.LENS_FACING_BACK))
    assertEquals("front", DocumentCameraList.facingOf(CameraSelector.LENS_FACING_FRONT))
    assertEquals("external", DocumentCameraList.facingOf(CameraSelector.LENS_FACING_EXTERNAL))
    assertEquals("external", DocumentCameraList.facingOf(-1))
  }

  @Test
  fun aLogicalCameraIsNamedByItsLensCount() {
    assertEquals("dual", DocumentCameraList.lensOf(2, 1f))
    assertEquals("triple", DocumentCameraList.lensOf(3, 1f))
    assertEquals("quad", DocumentCameraList.lensOf(4, 0.6f))
    assertEquals("unknown", DocumentCameraList.lensOf(5, 1f))
  }

  @Test
  fun aSingleLensIsNamedByItsViewAgainstTheDefault() {
    assertEquals("wide", DocumentCameraList.lensOf(0, 1f))
    assertEquals("wide", DocumentCameraList.lensOf(1, 1f))
    assertEquals("ultraWide", DocumentCameraList.lensOf(0, 0.5f))
    assertEquals("telephoto", DocumentCameraList.lensOf(0, 3f))
  }

  @Test
  fun eachIdIsListedOnceInOrder() {
    val back = DocumentCameraList.Entry("0", "back", "triple")
    val front = DocumentCameraList.Entry("1", "front", "wide")
    val again = DocumentCameraList.Entry("0", "back", "wide")
    assertEquals(listOf(back, front), DocumentCameraList.distinct(listOf(back, front, again)))
  }

  @Test
  fun anEntryTravelsAsAMap() {
    assertEquals(
      mapOf("id" to "2", "facing" to "back", "lens" to "ultraWide"),
      DocumentCameraList.Entry("2", "back", "ultraWide").toMap(),
    )
  }
}
