import XCTest

@testable import Dayflow

@MainActor
final class MainWindowControllerTests: XCTestCase {
  func testEveryRequestOpensTheWindow() {
    let controller = MainWindowController()
    var opened = 0
    controller.register { opened += 1 }

    XCTAssertEqual(opened, 0)
    controller.showMainWindow()
    controller.showMainWindow()
    XCTAssertEqual(opened, 2)
  }

  /// A click before anything can open the window must not be lost, or open it twice.
  func testAnEarlyRequestIsHonouredOnceAfterRegistration() async throws {
    let controller = MainWindowController()
    var opened = 0
    controller.showMainWindow()

    controller.register { opened += 1 }
    controller.register { opened += 1 }
    try await Task.sleep(for: .milliseconds(200))

    XCTAssertEqual(opened, 1)
  }
}
