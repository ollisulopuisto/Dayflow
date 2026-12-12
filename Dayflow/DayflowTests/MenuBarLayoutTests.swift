import AppKit
import XCTest

@testable import Dayflow

/// Pins the menu bar to the Selkeä menu rules: the Mac's order (app menu, File,
/// Edit, View, the app's own menus, Window, Help) and one level of submenus at most.
@MainActor
final class MenuBarLayoutTests: XCTestCase {
  /// The app's own translation, as the menu bar shows it.
  private func loc(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: nil, table: nil)
  }

  private func topLevelItems() throws -> [NSMenuItem] {
    let items = NSApp.mainMenu?.items ?? []
    guard items.count > 2 else {
      throw XCTSkip("The test host has no main menu yet.")
    }
    return items
  }

  private func index(of title: String, in items: [NSMenuItem]) -> Int? {
    items.firstIndex { $0.title == title || $0.submenu?.title == title }
  }

  func testOwnMenusSitBetweenViewAndWindow() throws {
    let items = try topLevelItems()
    let go = try XCTUnwrap(index(of: loc("Go"), in: items))
    let recording = try XCTUnwrap(
      index(of: loc("Recording"), in: items))
    let window = try XCTUnwrap(
      items.firstIndex { $0.submenu != nil && $0.submenu === NSApp.windowsMenu },
      "Window menu missing")

    XCTAssertEqual(recording, go + 1, "Go comes right before Recording")
    XCTAssertEqual(window, recording + 1, "Recording comes right before Window")

    // The menu right before Go is View, which holds the timeline zoom.
    let zoomIn = loc("Zoom In Timeline")
    let view = try XCTUnwrap(items[go - 1].submenu)
    view.update()
    XCTAssertTrue(view.items.contains { $0.title == zoomIn }, "View comes right before Go")

    XCTAssertTrue(
      items.last?.submenu === NSApp.helpMenu || items.last?.title == "Help",
      "Help is the last menu")
  }

  func testOwnMenusNestOneLevelAtMost() throws {
    let items = try topLevelItems()
    for title in ["Go", "Recording"] {
      let localized = loc(title)
      let position = try XCTUnwrap(index(of: localized, in: items), "\(title) menu missing")
      let menu = try XCTUnwrap(items[position].submenu)
      menu.update()
      for item in menu.items {
        guard let submenu = item.submenu else { continue }
        submenu.update()
        XCTAssertFalse(
          submenu.items.contains { $0.submenu != nil },
          "\(title) › \(item.title) nests a second submenu")
      }
    }
  }

  func testEveryCommandAppearsOnce() throws {
    let items = try topLevelItems()
    let commands = [
      "Check for Updates…", "View Release Notes", "Reset Onboarding…", "Search Timeline",
      "Zoom In Timeline", "Zoom Out Timeline", "Go to Today", "Previous Day, Week or Month",
      "Next Day, Week or Month", "Resume Dayflow", "Open Recordings",
    ].map { loc($0) }

    var titles: [String] = []
    func collect(_ menu: NSMenu) {
      menu.update()
      for item in menu.items {
        titles.append(item.title)
        if let submenu = item.submenu { collect(submenu) }
      }
    }
    for item in items { if let submenu = item.submenu { collect(submenu) } }

    for command in commands {
      XCTAssertEqual(titles.filter { $0 == command }.count, 1, "\(command) should appear once")
    }
  }

  func testPauseLengthsReadAsMenuItems() {
    XCTAssertEqual(
      DayflowMenuCommands.menuLabel(for: .indefinite),
      loc("Until Resumed"))
    XCTAssertFalse(DayflowMenuCommands.menuLabel(for: .timed(minutes: 15)).isEmpty)
  }

  func testResetOnboardingDoesNothingWhenCancelled() {
    var resets = 0
    DayflowMenuCommands.resetOnboardingAfterConfirming(confirm: { false }) { resets += 1 }
    XCTAssertEqual(resets, 0)

    DayflowMenuCommands.resetOnboardingAfterConfirming(confirm: { true }) { resets += 1 }
    XCTAssertEqual(resets, 1)
  }
}
