import XCTest

@testable import Dayflow

/// The scheme runs tests in US English, so the exact text can be checked.
final class LocalizedDurationTests: XCTestCase {
  func testMinutesAndHours() {
    XCTAssertEqual(LocalizedDuration.string(60), "1 minute")
    XCTAssertEqual(LocalizedDuration.string(120), "2 minutes")
    XCTAssertEqual(LocalizedDuration.string(3600), "1 hour")
    XCTAssertEqual(LocalizedDuration.string(5400), "1 hour, 30 minutes")
    XCTAssertEqual(LocalizedDuration.string(7200), "2 hours")
  }

  func testAbbreviatedStyle() {
    XCTAssertEqual(LocalizedDuration.string(5400, style: .abbreviated), "1h 30m")
  }

  func testMoreThanADayStaysInHours() {
    XCTAssertEqual(LocalizedDuration.string(25 * 3600), "25 hours")
  }

  func testLessThanAMinuteAndNegativeTimeAreZero() {
    let zero = LocalizedDuration.string(0)
    XCTAssertTrue(zero.hasPrefix("0 "), zero)
    for seconds in [30, 59.9, -10, -3600] {
      XCTAssertEqual(LocalizedDuration.string(seconds), zero)
    }
  }

  func testRemainingSecondsAreFloored() {
    for seconds in [61, 89, 119.9] {
      XCTAssertEqual(LocalizedDuration.string(seconds), "1 minute")
    }
  }
}
