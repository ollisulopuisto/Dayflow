import AppKit
import XCTest

@testable import Dayflow

@MainActor
final class WindowActivationPolicyTests: XCTestCase {

  // MARK: - Promoting while a window is in front

  func testWindowInFrontPromotesAccessoryToRegular() {
    XCTAssertEqual(
      WindowActivationPolicy.targetPolicy(
        for: .windowInFront,
        current: .accessory,
        showsDockIcon: false,
        isMainWindowOnScreen: true
      ),
      .regular
    )
  }

  func testWindowInFrontLeavesRegularAlone() {
    XCTAssertNil(
      WindowActivationPolicy.targetPolicy(
        for: .windowInFront,
        current: .regular,
        showsDockIcon: false,
        isMainWindowOnScreen: true
      )
    )
  }

  // MARK: - App activated without a show path (window switcher)

  func testAppActivatedWithWindowOnScreenPromotes() {
    XCTAssertEqual(
      WindowActivationPolicy.targetPolicy(
        for: .appActivated,
        current: .accessory,
        showsDockIcon: false,
        isMainWindowOnScreen: true
      ),
      .regular
    )
  }

  func testAppActivatedWithoutWindowStaysAccessory() {
    XCTAssertNil(
      WindowActivationPolicy.targetPolicy(
        for: .appActivated,
        current: .accessory,
        showsDockIcon: false,
        isMainWindowOnScreen: false
      )
    )
  }

  // MARK: - Main window closed

  func testMainWindowClosedDemotesWhenDockIconHidden() {
    XCTAssertEqual(
      WindowActivationPolicy.targetPolicy(
        for: .mainWindowClosed,
        current: .regular,
        showsDockIcon: false,
        isMainWindowOnScreen: false
      ),
      .accessory
    )
  }

  func testMainWindowClosedKeepsRegularWhenDockIconShown() {
    XCTAssertNil(
      WindowActivationPolicy.targetPolicy(
        for: .mainWindowClosed,
        current: .regular,
        showsDockIcon: true,
        isMainWindowOnScreen: false
      )
    )
  }

  func testMainWindowClosedKeepsRegularWhileAnotherWindowIsOnScreen() {
    XCTAssertNil(
      WindowActivationPolicy.targetPolicy(
        for: .mainWindowClosed,
        current: .regular,
        showsDockIcon: false,
        isMainWindowOnScreen: true
      )
    )
  }

  // MARK: - Dock-icon preference toggled

  func testHidingDockIconWhileWindowIsOnScreenStaysRegular() {
    XCTAssertNil(
      WindowActivationPolicy.targetPolicy(
        for: .dockIconPreferenceChanged(show: false),
        current: .regular,
        showsDockIcon: false,
        isMainWindowOnScreen: true
      )
    )
  }

  func testHidingDockIconWithoutWindowDemotes() {
    XCTAssertEqual(
      WindowActivationPolicy.targetPolicy(
        for: .dockIconPreferenceChanged(show: false),
        current: .regular,
        showsDockIcon: false,
        isMainWindowOnScreen: false
      ),
      .accessory
    )
  }

  func testShowingDockIconPromotesAccessory() {
    XCTAssertEqual(
      WindowActivationPolicy.targetPolicy(
        for: .dockIconPreferenceChanged(show: true),
        current: .accessory,
        showsDockIcon: true,
        isMainWindowOnScreen: false
      ),
      .regular
    )
  }
}
