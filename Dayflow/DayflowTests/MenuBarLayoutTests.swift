import AppKit
import XCTest

@testable import Dayflow

/// Pins the menu bar to the Selkeä menu rules: the Mac's order (app menu, File,
/// Edit, View, the app's own menus, Window, Help), one level of submenus at most,
/// every command once, and every menu title translated.
@MainActor
final class MenuBarLayoutTests: XCTestCase {
  /// Every title the app puts in the menu bar, as written in the code.
  private static let menuStrings = [
    "Check for Updates…", "Settings…", "Hide Dayflow", "Hide Others", "Show All",
    "Quit Dayflow", "Search Timeline", "Zoom In Timeline", "Zoom Out Timeline", "Go",
    "Go to Today", "Previous Day, Week or Month", "Next Day, Week or Month", "Recording",
    "Pause Dayflow", "Until Resumed", "Resume Dayflow", "Open Recordings", "View Release Notes",
    "Reset Onboarding…", "Reset onboarding?", "Reset and Quit", "Cancel",
  ]

  /// The app's own translation, as the menu bar shows it.
  private func loc(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: nil, table: nil)
  }

  /// The test host is the app, so its menu bar must be there. A missing menu bar
  /// is a failure, not a reason to skip.
  private func topLevelItems() throws -> [NSMenuItem] {
    let items = NSApp.mainMenu?.items ?? []
    XCTAssertGreaterThan(items.count, 2, "The test host has no menu bar")
    guard items.count > 2 else { throw XCTestError(.failureWhileWaiting) }
    return items
  }

  private func index(of title: String, in items: [NSMenuItem]) -> Int? {
    items.firstIndex { $0.title == title || $0.submenu?.title == title }
  }

  private func menu(_ title: String, in items: [NSMenuItem]) throws -> NSMenu {
    let position = try XCTUnwrap(index(of: loc(title), in: items), "\(title) menu missing")
    let menu = try XCTUnwrap(items[position].submenu)
    menu.update()
    return menu
  }

  private func item(_ title: String, in items: [NSMenuItem]) throws -> NSMenuItem {
    var found: [NSMenuItem] = []
    func collect(_ menu: NSMenu) {
      menu.update()
      for item in menu.items {
        if item.title == loc(title) { found.append(item) }
        if let submenu = item.submenu { collect(submenu) }
      }
    }
    for item in items { if let submenu = item.submenu { collect(submenu) } }
    XCTAssertEqual(found.count, 1, "\(title) should appear once")
    return try XCTUnwrap(found.first, "\(title) missing")
  }

  private func menuIndex(containing title: String, in items: [NSMenuItem]) -> Int? {
    items.firstIndex { top in
      guard let submenu = top.submenu else { return false }
      submenu.update()
      return submenu.items.contains { $0.title == loc(title) }
    }
  }

  // One claim per test: CI runs tests in parallel and its log shows only the
  // names of failing tests, so the name has to say which rule broke.

  private func titles(_ items: [NSMenuItem]) -> String {
    items.map(\.title).joined(separator: ", ")
  }

  func testAppMenuComesFirst() throws {
    let items = try topLevelItems()
    XCTAssertEqual(menuIndex(containing: "Quit Dayflow", in: items), 0, titles(items))
  }

  /// SwiftUI drops an empty File menu, and Dayflow has no file commands, so File
  /// may be missing. When it is there, it sits between the app menu and Edit.
  func testFileComesBeforeEditWhenPresent() throws {
    let items = try topLevelItems()
    let edit = try XCTUnwrap(menuIndex(containing: "Search Timeline", in: items), "Edit menu")
    XCTAssertGreaterThanOrEqual(edit, 1, titles(items))
    if let file = items.firstIndex(where: { $0.title == "File" || $0.submenu?.title == "File" }) {
      XCTAssertEqual(file, 1, titles(items))
      XCTAssertEqual(edit, 2, titles(items))
    } else {
      XCTAssertEqual(edit, 1, titles(items))
    }
  }

  func testViewComesAfterEdit() throws {
    let items = try topLevelItems()
    let edit = try XCTUnwrap(menuIndex(containing: "Search Timeline", in: items), "Edit menu")
    let view = try XCTUnwrap(menuIndex(containing: "Zoom In Timeline", in: items), "View menu")
    XCTAssertGreaterThan(view, edit, titles(items))
  }

  func testGoAndRecordingSitBetweenViewAndWindow() throws {
    let items = try topLevelItems()
    let view = try XCTUnwrap(menuIndex(containing: "Zoom In Timeline", in: items), "View menu")
    let go = try XCTUnwrap(index(of: loc("Go"), in: items), "Go menu")
    let recording = try XCTUnwrap(index(of: loc("Recording"), in: items), "Recording menu")
    let window = try XCTUnwrap(
      items.firstIndex { $0.submenu != nil && $0.submenu === NSApp.windowsMenu }, "Window menu")
    XCTAssertEqual(go, view + 1, titles(items))
    XCTAssertEqual(recording, go + 1, titles(items))
    XCTAssertEqual(window, recording + 1, titles(items))
  }

  func testHelpIsLast() throws {
    let items = try topLevelItems()
    XCTAssertEqual(
      menuIndex(containing: "View Release Notes", in: items), items.count - 1, titles(items))
  }

  func testViewShowsSectionsBeforeZoom() throws {
    let items = try topLevelItems()
    let view = try XCTUnwrap(items[try XCTUnwrap(menuIndex(containing: "Zoom In Timeline", in: items))].submenu)
    let titles = view.items.map(\.title)
    let timeline = try XCTUnwrap(titles.firstIndex(of: loc("Timeline")), "Timeline section")
    let zoomIn = try XCTUnwrap(titles.firstIndex(of: loc("Zoom In Timeline")))
    XCTAssertLessThan(timeline, zoomIn)
  }

  func testOwnMenusNestOneLevelAtMost() throws {
    let items = try topLevelItems()
    for title in ["Go", "Recording"] {
      for item in try menu(title, in: items).items {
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
    for command in [
      "Check for Updates…", "View Release Notes", "Reset Onboarding…", "Search Timeline",
      "Zoom In Timeline", "Zoom Out Timeline", "Go to Today", "Previous Day, Week or Month",
      "Next Day, Week or Month", "Pause Dayflow", "Resume Dayflow", "Open Recordings",
      // These replace the system's own items, which must not stay beside them.
      "Settings…", "Hide Dayflow", "Hide Others", "Show All", "Quit Dayflow",
    ] {
      _ = try item(command, in: items)
    }
  }

  func testShortcuts() throws {
    let items = try topLevelItems()
    let notes = try item("View Release Notes", in: items)
    XCTAssertEqual(notes.keyEquivalent.lowercased(), "n")
    XCTAssertTrue(notes.keyEquivalentModifierMask.contains([.command, .shift]))

    // Resetting onboarding quits the app, so no key reaches it by accident.
    XCTAssertEqual(try item("Reset Onboarding…", in: items).keyEquivalent, "")
  }

  func testMenuStringsAreTranslatedInEveryLanguage() throws {
    let languages = Bundle.main.localizations.filter { $0 != "en" && $0 != "Base" }
    XCTAssertFalse(languages.isEmpty)
    let missing = "\u{1}missing"
    for language in languages {
      let path = try XCTUnwrap(
        Bundle.main.path(forResource: language, ofType: "lproj"), "\(language).lproj")
      let bundle = try XCTUnwrap(Bundle(path: path))
      for key in Self.menuStrings {
        XCTAssertNotEqual(
          bundle.localizedString(forKey: key, value: missing, table: nil), missing,
          "\(key) has no \(language) translation")
      }
    }
  }

  func testRecordingCommandsFollowTheRecordingState() {
    XCTAssertTrue(DayflowMenuCommands.canPause(.active))
    XCTAssertFalse(DayflowMenuCommands.canResume(.active))

    // While paused, a new length re-arms the pause without resuming capture.
    for paused in [RecordingControlMode.pausedIndefinite, .pausedTimed(endTime: Date())] {
      XCTAssertTrue(DayflowMenuCommands.canPause(paused))
      XCTAssertTrue(DayflowMenuCommands.canResume(paused))
    }

    XCTAssertFalse(DayflowMenuCommands.canPause(.stopped))
    XCTAssertTrue(DayflowMenuCommands.canResume(.stopped))
  }

  func testPauseLengthsReadAsMenuItems() {
    XCTAssertEqual(DayflowMenuCommands.menuLabel(for: .indefinite), loc("Until Resumed"))
    XCTAssertFalse(DayflowMenuCommands.menuLabel(for: .timed(minutes: 15)).isEmpty)
  }

  func testResetConfirmationDefaultsToCancel() {
    let alert = DayflowMenuCommands.makeResetOnboardingAlert()
    XCTAssertEqual(alert.buttons.count, 2)
    XCTAssertEqual(alert.buttons[0].title, loc("Cancel"))
    XCTAssertEqual(alert.buttons[0].keyEquivalent, "\r")
    XCTAssertEqual(alert.buttons[1].title, loc("Reset and Quit"))
    XCTAssertEqual(alert.buttons[1].keyEquivalent, "")
    XCTAssertTrue(alert.buttons[1].hasDestructiveAction)
  }

  func testResetOnboardingDoesNothingWhenCancelled() {
    var resets = 0
    DayflowMenuCommands.resetOnboardingAfterConfirming(confirm: { false }) { resets += 1 }
    XCTAssertEqual(resets, 0)

    DayflowMenuCommands.resetOnboardingAfterConfirming(confirm: { true }) { resets += 1 }
    XCTAssertEqual(resets, 1)
  }
}
