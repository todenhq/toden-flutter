import AVFoundation
import Flutter

/// Lists the iPhone's combined (virtual) back cameras for the document
/// camera's "Select camera" list (lib/src/services/combined_cameras.dart).
///
/// The camera plugin lists only the single lenses. It opens a camera by its
/// unique id (`AVCaptureDevice(uniqueID:)`), so the Dart side opens one of
/// these through the plugin with the id given here; nothing else is native.
/// Each entry is `{id, kind, neutralZoom}`: no system name, which can carry
/// the owner's. A simulator, or a phone with one back lens, lists none.
public class CombinedCameras: NSObject, FlutterPlugin {
  private let queue = DispatchQueue(label: "co.toden.flutter.combined-cameras", qos: .userInitiated)

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "kyc_sdk_flutter/combined_cameras",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(CombinedCameras(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "list":
      // Discovery can take a few milliseconds; never on the main thread.
      queue.async {
        let cameras = Self.list()
        DispatchQueue.main.async { result(cameras) }
      }
    case "names":
      queue.async {
        let names = Self.names()
        DispatchQueue.main.async { result(names) }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func list() -> [[String: Any]] {
    let session = AVCaptureDevice.DiscoverySession(
      deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera],
      mediaType: .video,
      position: .back
    )
    return session.devices.compactMap { device in
      guard let kind = kind(of: device.deviceType) else { return nil }
      let zoom = CombinedCameraRules.neutralZoom(
        constituents: device.constituentDevices.map(\.deviceType),
        wide: .builtInWideAngleCamera,
        switchOvers: device.virtualDeviceSwitchOverVideoZoomFactors.map(\.doubleValue)
      )
      return ["id": device.uniqueID, "kind": kind, "neutralZoom": zoom]
    }
  }

  /// iOS's own name for each camera, by unique id ("Back Triple Camera",
  /// "Front Camera"), so an upload names its camera as the device does
  /// (lib/src/config/camera_system_names.dart). Built-in cameras only: their
  /// names are fixed by iOS and never carry the owner's.
  private static func names() -> [String: String] {
    let session = AVCaptureDevice.DiscoverySession(
      deviceTypes: [
        .builtInWideAngleCamera, .builtInUltraWideCamera, .builtInTelephotoCamera,
        .builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInTrueDepthCamera,
      ],
      mediaType: .video,
      position: .unspecified
    )
    var names: [String: String] = [:]
    for device in session.devices { names[device.uniqueID] = device.localizedName }
    return names
  }

  /// The Dart side's name for each combined camera; nil for any other.
  private static func kind(of type: AVCaptureDevice.DeviceType) -> String? {
    switch type {
    case .builtInTripleCamera: return "triple"
    case .builtInDualWideCamera: return "dualWide"
    case .builtInDualCamera: return "dual"
    default: return nil
    }
  }
}
