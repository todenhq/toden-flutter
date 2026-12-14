import Foundation

/// The pure rules behind `CombinedCameras`, kept free of AVFoundation so they
/// can be tested anywhere.
///
/// A combined camera is one of the iPhone's virtual back cameras: the triple
/// (ultra wide, wide, telephoto), dual wide (ultra wide, wide) or dual (wide,
/// telephoto). It switches between its lenses by itself, the ultra wide's
/// close focus included when a card is held near, which a single lens cannot.
enum CombinedCameraRules {
  /// The zoom factor at which the camera frames as its wide lens does.
  ///
  /// A combined camera's zoom 1 is its widest lens: on a triple or dual wide
  /// that is the ultra wide, so the camera would open zoomed out. Its lenses
  /// are listed widest first, with the zoom factor at which each one after the
  /// first takes over (`virtualDeviceSwitchOverVideoZoomFactors`), so the wide
  /// lens starts at the factor before its own place. 1 when the wide lens is
  /// first (a dual) or the device reports nothing usable.
  static func neutralZoom<Lens: Equatable>(
    constituents: [Lens], wide: Lens, switchOvers: [Double]
  ) -> Double {
    guard
      let at = constituents.firstIndex(of: wide),
      at >= 1, at - 1 < switchOvers.count
    else { return 1 }
    let factor = switchOvers[at - 1]
    return factor.isFinite && factor >= 1 ? factor : 1
  }
}
