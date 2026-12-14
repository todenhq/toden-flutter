package co.toden.flutter

import android.content.Context
import com.google.android.gms.tasks.Task
import com.google.android.play.core.integrity.IntegrityManagerFactory
import com.google.android.play.core.integrity.StandardIntegrityException
import com.google.android.play.core.integrity.StandardIntegrityManager
import com.google.android.play.core.integrity.StandardIntegrityManager.PrepareIntegrityTokenRequest
import com.google.android.play.core.integrity.StandardIntegrityManager.StandardIntegrityTokenProvider
import com.google.android.play.core.integrity.StandardIntegrityManager.StandardIntegrityTokenRequest
import com.google.android.play.core.integrity.model.StandardIntegrityErrorCode

/**
 * Play Integrity, Standard API, for `fingerprint.attestation` and the signed
 * capture on Android (kyc-core docs/DEVICE_INTEL_WIRE.md §2).
 *
 * Preparing the token provider is the slow part (Google: a few seconds, most
 * under ten), so it starts as soon as the session config names the project
 * ([warm]) and the one prepare is shared: a request that arrives while it is
 * still running waits on the same Task rather than starting another, and a
 * prepare that outlives the Dart side's bound keeps going and serves the next
 * request. Google limits an app instance to five prepares a minute.
 *
 * A provider Google reports as expired (INTEGRITY_TOKEN_PROVIDER_INVALID) is
 * prepared afresh once and the request retried, as Google asks; any other
 * failure answers null and the submission goes out without an attestation. The
 * requestHash is the lowercase hex SHA-256 of the server's challenge, computed
 * in Dart (device_attestation.dart) or by [PresenceReportProof].
 *
 * Called on the main thread; the Task callbacks also land there, so the state
 * below is only ever touched from the main thread.
 */
class PlayIntegrity(private val context: Context) {
  private var manager: StandardIntegrityManager? = null
  private var prepared: Task<StandardIntegrityTokenProvider>? = null
  private var preparedFor: Long? = null

  /** Start preparing the provider for [cloudProjectNumber], if not already. Never throws. */
  fun warm(cloudProjectNumber: Long) {
    try {
      prepare(cloudProjectNumber)
    } catch (_: Throwable) {
      // Best-effort: the token request prepares again if this could not.
    }
  }

  fun token(cloudProjectNumber: Long, requestHash: String, done: (String?) -> Unit) {
    attempt(cloudProjectNumber, requestHash, retried = false, done)
  }

  private fun attempt(cloudProjectNumber: Long, requestHash: String, retried: Boolean, done: (String?) -> Unit) {
    val task = try {
      prepare(cloudProjectNumber)
    } catch (_: Throwable) {
      done(null)
      return
    }
    task
      .addOnSuccessListener { provider ->
        provider.request(StandardIntegrityTokenRequest.builder().setRequestHash(requestHash).build())
          .addOnSuccessListener { done(it.token()) }
          .addOnFailureListener { error ->
            if (!retried && providerInvalid(error)) {
              forget(task)
              attempt(cloudProjectNumber, requestHash, retried = true, done)
            } else {
              done(null)
            }
          }
      }
      .addOnFailureListener {
        // A prepare that failed is dropped, so the next request tries again.
        forget(task)
        done(null)
      }
  }

  private fun prepare(cloudProjectNumber: Long): Task<StandardIntegrityTokenProvider> {
    prepared?.takeIf { preparedFor == cloudProjectNumber && !(it.isComplete && !it.isSuccessful) }?.let { return it }
    val mgr = manager ?: IntegrityManagerFactory.createStandard(context.applicationContext).also { manager = it }
    val task = mgr.prepareIntegrityToken(
      PrepareIntegrityTokenRequest.builder().setCloudProjectNumber(cloudProjectNumber).build(),
    )
    prepared = task
    preparedFor = cloudProjectNumber
    return task
  }

  /** Drops [task] if it is still the one kept: a newer prepare is never thrown away. */
  private fun forget(task: Task<StandardIntegrityTokenProvider>) {
    if (prepared === task) {
      prepared = null
      preparedFor = null
    }
  }

  companion object {
    /** Whether [error] is Google's "this provider has expired", however it is wrapped. */
    fun providerInvalid(error: Throwable?): Boolean {
      var cause = error
      while (cause != null) {
        if (cause is StandardIntegrityException) {
          return cause.errorCode == StandardIntegrityErrorCode.INTEGRITY_TOKEN_PROVIDER_INVALID
        }
        cause = cause.cause?.takeIf { it !== cause }
      }
      return false
    }
  }
}
