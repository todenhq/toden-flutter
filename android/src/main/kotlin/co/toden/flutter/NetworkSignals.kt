package co.toden.flutter

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.telephony.TelephonyManager
import java.net.NetworkInterface

/**
 * Whether a VPN is up and the SIM's and mobile network's countries, as the
 * phone itself reports them (user request 2026-12-21): what a VPN cannot hide
 * from the device it runs on.
 *
 * The VPN is read from the connectivity service when the host app holds
 * ACCESS_NETWORK_STATE (most do; the plugin does not add it to every host), and
 * otherwise from the network interfaces' names (tun, ppp, ipsec), which needs
 * no permission. The two countries come from TelephonyManager, which needs no
 * permission either. Never prompts, never throws.
 *
 * The iOS half is NetworkSignals.swift. React Native has the same check
 * (sdk-react-native AndroidNetworkSignals.kt); change both together.
 */
internal object NetworkSignals {
  /** Interface name parts a VPN tunnel goes by. */
  private val TUNNELS = listOf("tun", "ppp", "ipsec", "tap", "wg")

  /** `{ vpn, simCountry, carrierCountry }`; a country is empty when unknown. */
  fun read(context: Context): Map<String, String> {
    val tm = try {
      context.getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
    } catch (_: Throwable) {
      null
    }
    return mapOf(
      "vpn" to vpn(context),
      "simCountry" to iso2 { tm?.simCountryIso },
      "carrierCountry" to iso2 { tm?.networkCountryIso },
    )
  }

  /** 'active', 'inactive' or 'unknown'. */
  private fun vpn(context: Context): String {
    val fromService = fromConnectivity(context)
    if (fromService != null) return if (fromService) "active" else "inactive"
    val fromInterfaces = fromInterfaces() ?: return "unknown"
    return if (fromInterfaces) "active" else "inactive"
  }

  /** The active network's VPN transport, or null without the permission or a network. */
  private fun fromConnectivity(context: Context): Boolean? = try {
    if (context.checkSelfPermission(Manifest.permission.ACCESS_NETWORK_STATE) != PackageManager.PERMISSION_GRANTED) {
      null
    } else {
      val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
      val caps = cm?.activeNetwork?.let { cm.getNetworkCapabilities(it) }
      caps?.hasTransport(NetworkCapabilities.TRANSPORT_VPN)
    }
  } catch (_: Throwable) {
    null
  }

  /** Whether an interface that is up goes by a tunnel's name, or null when they cannot be listed. */
  private fun fromInterfaces(): Boolean? = try {
    val names = NetworkInterface.getNetworkInterfaces()?.toList()?.filter { it.isUp }?.map { it.name.lowercase() } ?: emptyList()
    names.any { name -> TUNNELS.any { name.startsWith(it) } }
  } catch (_: Throwable) {
    null
  }

  /** A country as ISO-2 upper case, or empty. */
  private inline fun iso2(read: () -> String?): String = try {
    val iso = read()?.trim()?.uppercase() ?: ""
    if (iso.length == 2 && iso.all { it in 'A'..'Z' }) iso else ""
  } catch (_: Throwable) {
    ""
  }
}
