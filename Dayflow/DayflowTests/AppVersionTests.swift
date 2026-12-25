import XCTest

@testable import Dayflow

final class AppVersionTests: XCTestCase {
  func testBuildsOfTheSameVersionReadDifferently() {
    XCTAssertEqual(AppVersion.text(version: "2.9.9", build: "182.69.1"), "2.9.9 (182.69.1)")
    XCTAssertNotEqual(
      AppVersion.text(version: "2.9.9", build: "182.68.1"),
      AppVersion.text(version: "2.9.9", build: "182.69.1"))
  }

  func testAMissingPartLeavesNoEmptyParentheses() {
    XCTAssertEqual(AppVersion.text(version: "2.9.9", build: ""), "2.9.9")
    XCTAssertEqual(AppVersion.text(version: "", build: "182"), "182")
  }

  /// Sparkle looks this optional method up by name, so a misspelt one would be skipped silently
  /// and "You're up to date!" would show only 2.9.9.
  func testSparkleFindsTheUpToDateFormatter() {
    let display = BuildVersionDisplay()
    XCTAssertTrue(
      display.responds(
        to: NSSelectorFromString(
          "formatBundleDisplayVersion:withBundleVersion:matchingUpdate:")))
    XCTAssertEqual(
      display.formatBundleDisplayVersion(
        "2.9.9", withBundleVersion: "182.69.1", matchingUpdate: nil),
      "2.9.9 (182.69.1)")
  }

  @MainActor
  func testTheUpdaterHandsSparkleTheFormatter() {
    XCTAssertTrue(
      UpdaterManager.shared.standardUserDriverRequestsVersionDisplayer() is BuildVersionDisplay)
    XCTAssertTrue(
      UpdaterManager.shared.responds(
        to: NSSelectorFromString("standardUserDriverRequestsVersionDisplayer")))
  }
}
