//
//  DayflowUITests.swift
//  DayflowUITests
//

import XCTest

/// CI skips this target and starts a Release build in scripts/ci/launch_check.sh
/// instead. Run these from Xcode.
final class DayflowUITests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  @MainActor
  func testLaunchShowsAWindow() throws {
    let app = XCUIApplication()
    app.launch()
    XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15), "No window after launch")

    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = "Launch Screen"
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
