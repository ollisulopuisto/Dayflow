import XCTest

@testable import Dayflow

@MainActor
final class UpdaterFeedTests: XCTestCase {
  /// The release workflow adds the feed, so every other build must stay without one.
  func testBuildFromSourceHasNoUpdateFeed() {
    XCTAssertNil(UpdaterManager.feedURLString)
    XCTAssertFalse(UpdaterManager.shared.canCheckForUpdates)
  }

  func testAnalyticsParametersNeverGoToTheForkFeed() {
    XCTAssertFalse(
      UpdaterManager.sendsFeedParameters(
        to: "https://github.com/ollisulopuisto/Dayflow/releases/download/appcast/appcast.xml"))
    XCTAssertFalse(UpdaterManager.sendsFeedParameters(to: nil))
    XCTAssertFalse(UpdaterManager.sendsFeedParameters(to: "https://dayflow.so.example.com/a.xml"))
    XCTAssertTrue(UpdaterManager.sendsFeedParameters(to: "https://dayflow.so/appcast.xml"))
  }
}
