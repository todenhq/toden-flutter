package co.toden.flutter

import com.google.android.play.core.integrity.StandardIntegrityException
import com.google.android.play.core.integrity.model.StandardIntegrityErrorCode
import java.util.concurrent.ExecutionException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The Android half of the Play Integrity contract. The requestHash vector is
 * the one kyc-core's attestation/bind.test.ts pins (and the Dart and React
 * Native copies): the server's challenge is the bytes 0x00 to 0x1f, bound to
 * the shared signed-capture digest text, which hashes exactly as a presence
 * report's digest does (SHA-256(challenge || SHA-256(text))).
 */
class PlayIntegrityTest {
  private val challenge = ByteArray(32) { it.toByte() }
  private val captureText = listOf(
    "toden-capture-v1",
    "selfie:" + "a".repeat(64),
    "livenessVideo:" + "b".repeat(64),
    "file:med_a:" + "e".repeat(64),
    "file:med_b:" + "d".repeat(64),
  ).joinToString("\n")

  @Test
  fun boundRequestHashMatchesTheSharedVector() {
    val hash = PresenceReportProof.requestHash(challenge, captureText)
    assertEquals("6e6fb0e18c871b1818925bdab9111c6ed2f90ab7c711a9ccc99327c0b098ade0", hash)
    assertEquals(64, hash.length) // Google allows 500.
  }

  private fun integrityError(code: Int): StandardIntegrityException {
    val constructor = StandardIntegrityException::class.java.getDeclaredConstructor(
      Int::class.javaPrimitiveType, Boolean::class.javaPrimitiveType, Throwable::class.java,
    )
    constructor.isAccessible = true
    return constructor.newInstance(code, false, null)
  }

  @Test
  fun anExpiredProviderIsRecognisedHoweverItIsWrapped() {
    val invalid = integrityError(StandardIntegrityErrorCode.INTEGRITY_TOKEN_PROVIDER_INVALID)
    assertTrue(PlayIntegrity.providerInvalid(invalid))
    assertTrue(PlayIntegrity.providerInvalid(ExecutionException(invalid)))
  }

  @Test
  fun otherFailuresAreNotAnExpiredProvider() {
    assertFalse(PlayIntegrity.providerInvalid(integrityError(StandardIntegrityErrorCode.NETWORK_ERROR)))
    assertFalse(PlayIntegrity.providerInvalid(integrityError(StandardIntegrityErrorCode.CLOUD_PROJECT_NUMBER_IS_INVALID)))
    assertFalse(PlayIntegrity.providerInvalid(RuntimeException("other")))
    assertFalse(PlayIntegrity.providerInvalid(null))
  }
}
