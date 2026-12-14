import XCTest
@testable import toden_flutter

/// The zoom a combined back camera opens at (CombinedCameraRules): framed as
/// its wide lens, never zoomed out to the ultra wide.
final class CombinedCameraRulesTests: XCTestCase {
  private func zoom(_ lenses: [String], _ switchOvers: [Double]) -> Double {
    CombinedCameraRules.neutralZoom(constituents: lenses, wide: "wide", switchOvers: switchOvers)
  }

  func testTripleOpensAtTheWideLens() {
    XCTAssertEqual(zoom(["ultraWide", "wide", "telephoto"], [2, 10]), 2)
  }

  func testDualWideOpensAtTheWideLens() {
    XCTAssertEqual(zoom(["ultraWide", "wide"], [2]), 2)
  }

  func testDualIsAlreadyAtTheWideLens() {
    XCTAssertEqual(zoom(["wide", "telephoto"], [2]), 1)
  }

  func testNothingUsableKeepsZoomOne() {
    XCTAssertEqual(zoom(["ultraWide", "telephoto"], [3]), 1, "no wide lens")
    XCTAssertEqual(zoom(["ultraWide", "wide"], []), 1, "no switch-over factors")
    XCTAssertEqual(zoom(["ultraWide", "wide"], [0.5]), 1, "below the camera's range")
    XCTAssertEqual(zoom(["ultraWide", "wide"], [.nan]), 1)
  }
}
