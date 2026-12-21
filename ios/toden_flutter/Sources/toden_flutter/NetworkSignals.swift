import CFNetwork
import Foundation

// ---------------------------------------------------------------------------
// Whether a VPN is up, as the iPhone itself reports it (user request
// 2026-12-21): what a VPN cannot hide from the device it runs on. A VPN on an
// iPhone came out in Switzerland on an address no public VPN list held.
//
// iOS lists the network interfaces that carry proxy settings under
// `__SCOPED__`; a VPN adds a tunnel there (utun, ipsec, ppp, tap, tun). No
// permission. The SIM's country is not read: iOS has returned nothing useful
// to apps since iOS 16.4 (CTCarrier gives "--"). The country chosen in the
// Region setting is read instead (2026-12-21): it is apart from the language,
// so a phone in Lagos set to English (US) usually still says Nigeria.
//
// The Android half is NetworkSignals.kt. React Native has the same check
// (sdk-react-native ios/MyazaNetworkSignals.swift); change both together.
// ---------------------------------------------------------------------------

enum NetworkSignals {
  /// Interface name parts a VPN tunnel goes by.
  private static let tunnels = ["utun", "ipsec", "ppp", "tap", "tun"]

  /// `{ vpn, regionCountry }`: vpn is 'active', 'inactive' or 'unknown'.
  static func read() -> [String: Any] {
    ["vpn": vpn(), "regionCountry": regionCountry()]
  }

  private static func vpn() -> String {
    guard
      let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any],
      let scoped = settings["__SCOPED__"] as? [String: Any]
    else {
      return "unknown"
    }
    let up = scoped.keys.contains { name in tunnels.contains { name.lowercased().hasPrefix($0) } }
    return up ? "active" : "inactive"
  }

  /// The Region setting's country, ISO-2, or "" (a region such as 001, the world, is not a country).
  private static func regionCountry() -> String {
    let code: String?
    if #available(iOS 16, *) {
      code = Locale.current.region?.identifier
    } else {
      code = Locale.current.regionCode
    }
    guard let code, code.count == 2, code.allSatisfy({ $0.isLetter }) else { return "" }
    return code.uppercased()
  }
}
