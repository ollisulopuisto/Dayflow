import XCTest

@testable import Dayflow

final class ScreenshotConfigTests: XCTestCase {
  private var savedHeight: Any?

  override func setUp() {
    super.setUp()
    savedHeight = UserDefaults.standard.object(forKey: ScreenshotConfig.captureHeightKey)
  }

  override func tearDown() {
    UserDefaults.standard.set(savedHeight, forKey: ScreenshotConfig.captureHeightKey)
    super.tearDown()
  }

  func testEveryOfferedHeightIsSavedAndReadBack() {
    for height in ScreenshotConfig.heightOptions {
      ScreenshotConfig.captureHeight = height
      XCTAssertEqual(ScreenshotConfig.captureHeight, height)
      XCTAssertEqual(
        UserDefaults.standard.integer(forKey: ScreenshotConfig.captureHeightKey), height)
    }
  }

  func testAnUnknownHeightFallsBackToTheDefault() {
    UserDefaults.standard.set(4320, forKey: ScreenshotConfig.captureHeightKey)
    XCTAssertEqual(ScreenshotConfig.captureHeight, ScreenshotConfig.defaultHeight)
  }

  func testEveryOfferedHeightIsWhatA16By9DisplayRecords() {
    for height in ScreenshotConfig.heightOptions {
      let size = ScreenshotConfig.frameSize(
        displayWidth: 2560, displayHeight: 1440, targetHeight: height)
      XCTAssertEqual(size.height, height)
      XCTAssertEqual(size.width, height * 16 / 9)
    }
  }

  func testOtherDisplayShapesKeepTheirProportions() {
    let laptop = ScreenshotConfig.frameSize(
      displayWidth: 1728, displayHeight: 1080, targetHeight: 1080)
    XCTAssertEqual(laptop.width, 1728)
    XCTAssertEqual(laptop.height, 1080)

    let ultrawide = ScreenshotConfig.frameSize(
      displayWidth: 5120, displayHeight: 1440, targetHeight: 1080)
    XCTAssertEqual(ultrawide.width, 1920)
    XCTAssertEqual(ultrawide.height, 540)
  }

  func testDiskEstimateIsTheMeasuredSizeAtTenSeconds() {
    XCTAssertEqual(ScreenshotConfig.estimatedBytesPerHour(height: 720, interval: 10), 5_000_000)
    XCTAssertEqual(ScreenshotConfig.estimatedBytesPerHour(height: 1080, interval: 10), 10_300_000)
    XCTAssertEqual(ScreenshotConfig.estimatedBytesPerHour(height: 1080, interval: 5), 20_600_000)
  }
}
