import AppKit
import SwiftUI

/// The menu bar, laid out by the Selkeä menu rules: the Mac's standard menus in
/// Apple's order, the app's own menus (Go, Recording) between View and Window,
/// every command in exactly one place, items disabled rather than hidden, and
/// at most one level of submenus. `MenuBarLayoutTests` pins the order.
struct DayflowMenuCommands: Commands {
  @ObservedObject var appState: AppState
  @ObservedObject var pauseManager: PauseManager
  let updaterManager: UpdaterManager
  @Environment(\.openWindow) private var openWindow

  var body: some Commands {
    // Menus exist from launch, also when no window does; see MainWindowController.
    let _ = MainWindowController.shared.register { openWindow(id: "main") }

    // MARK: App menu: About, Check for Updates…, Settings…, Hide, Quit.

    CommandGroup(after: .appInfo) {
      Button("Check for Updates…") {
        updaterManager.checkForUpdates(showUI: true)
      }
      .disabled(!updaterManager.canCheckForUpdates)
    }

    CommandGroup(replacing: .appSettings) {
      Button("Settings…") {
        NSApp.activate(ignoringOtherApps: true)
        NotificationCenter.default.post(name: .navigateToSettings, object: nil)
      }
      .keyboardShortcut(
        AppShortcutRegistry.settings.key, modifiers: AppShortcutRegistry.settings.modifiers)
    }

    // Native Command-H hides without stopping capture or changing quit policy.
    CommandGroup(replacing: .appVisibility) {
      Button("Hide Dayflow") { AppShortcutRegistry.hideApplication() }
        .keyboardShortcut(
          AppShortcutRegistry.hide.key, modifiers: AppShortcutRegistry.hide.modifiers)
      Button("Hide Others") { NSApp.hideOtherApplications(nil) }
        .keyboardShortcut(
          AppShortcutRegistry.hideOthers.key, modifiers: AppShortcutRegistry.hideOthers.modifiers)
      Button("Show All") { NSApp.unhideAllApplications(nil) }
    }

    CommandGroup(replacing: .appTermination) {
      Button("Quit Dayflow") {
        Task { @MainActor in AppDelegate.quitCompletely() }
      }
      .keyboardShortcut(AppShortcutRegistry.quit.key, modifiers: AppShortcutRegistry.quit.modifiers)
    }

    // MARK: File: Dayflow has one window and no file commands, so no New Window.
    // SwiftUI drops the then-empty File menu.

    CommandGroup(replacing: .newItem) {}

    // MARK: Edit

    CommandGroup(after: .textEditing) {
      Button("Search Timeline") {
        NotificationCenter.default.post(name: .timelineFocusSearch, object: nil)
      }
      .keyboardShortcut(AppShortcutRegistry.search.key, modifiers: AppShortcutRegistry.search.modifiers)
    }

    // MARK: View: which section, then how close. One group, so the order is fixed.

    CommandGroup(before: .sidebar) {
      ForEach(1...6, id: \.self) { number in
        if let icon = SidebarIcon.forCommandNumber(number) {
          Button(icon.displayName) {
            NSApp.activate(ignoringOtherApps: true)
            NotificationCenter.default.post(
              name: .navigateToSection, object: nil, userInfo: ["number": number])
          }
          .keyboardShortcut(
            AppShortcutRegistry.section(number).key,
            modifiers: AppShortcutRegistry.section(number).modifiers)
        }
      }

      Divider()

      Button("Zoom In Timeline") {
        NSApp.activate(ignoringOtherApps: true)
        NotificationCenter.default.post(name: .timelineZoomStep, object: nil, userInfo: ["delta": 1])
      }
      .keyboardShortcut(AppShortcutRegistry.zoomIn.key, modifiers: AppShortcutRegistry.zoomIn.modifiers)

      Button("Zoom Out Timeline") {
        NSApp.activate(ignoringOtherApps: true)
        NotificationCenter.default.post(
          name: .timelineZoomStep, object: nil, userInfo: ["delta": -1])
      }
      .keyboardShortcut(AppShortcutRegistry.zoomOut.key, modifiers: AppShortcutRegistry.zoomOut.modifiers)

      Divider()
    }

    // MARK: Go: moving through time.

    CommandMenu("Go") {
      Button("Go to Today") {
        NotificationCenter.default.post(name: .timelineNavigateToday, object: nil)
      }
      .keyboardShortcut(AppShortcutRegistry.today.key, modifiers: AppShortcutRegistry.today.modifiers)

      Divider()

      Button("Previous Day, Week or Month") {
        NotificationCenter.default.post(
          name: .timelineNavigateStep, object: nil, userInfo: ["delta": -1])
      }
      .keyboardShortcut(
        AppShortcutRegistry.previousPeriod.key,
        modifiers: AppShortcutRegistry.previousPeriod.modifiers)

      Button("Next Day, Week or Month") {
        NotificationCenter.default.post(
          name: .timelineNavigateStep, object: nil, userInfo: ["delta": 1])
      }
      .keyboardShortcut(
        AppShortcutRegistry.nextPeriod.key, modifiers: AppShortcutRegistry.nextPeriod.modifiers)
    }

    // MARK: Recording: the same commands as the menu bar icon's menu.

    CommandMenu("Recording") {
      let mode = RecordingControl.currentMode(appState: appState, pauseManager: pauseManager)

      // While paused, picking a length re-arms the pause without resuming capture.
      Menu("Pause Dayflow") {
        ForEach(PausePresets.durations, id: \.analyticsValue) { duration in
          Button(Self.menuLabel(for: duration)) {
            PauseManager.shared.pause(for: duration, source: .mainApp)
          }
        }
      }
      .disabled(!Self.canPause(mode))

      Button("Resume Dayflow") {
        if PauseManager.shared.isPaused {
          PauseManager.shared.resume(source: .userClickedMainApp)
        } else {
          RecordingControl.start(reason: "user_main_app_menu")
        }
      }
      .disabled(!Self.canResume(mode))

      Divider()

      Button("Open Recordings") {
        NSWorkspace.shared.open(StorageManager.shared.recordingsRoot)
      }
    }

    // MARK: Help: the system search field comes first on its own.

    CommandGroup(after: .help) {
      Button("View Release Notes") {
        NSApp.activate(ignoringOtherApps: true)
        NotificationCenter.default.post(name: .showWhatsNew, object: nil)
      }
      .keyboardShortcut(
        AppShortcutRegistry.releaseNotes.key, modifiers: AppShortcutRegistry.releaseNotes.modifiers)

      Divider()

      Button("Reset Onboarding…") {
        Self.resetOnboardingAfterConfirming()
      }
    }
  }

  /// "15 minutes", "1 hour", "Until Resumed": the pause length as a menu item.
  static func menuLabel(for duration: PauseDuration) -> String {
    switch duration {
    case .timed(let minutes):
      return Duration.seconds(minutes * 60)
        .formatted(.units(allowed: [.hours, .minutes], width: .wide))
    case .indefinite:
      return String(localized: "Until Resumed")
    }
  }

  /// Resetting onboarding cannot be undone and quits the app, so it asks first.
  @MainActor static func resetOnboardingAfterConfirming(
    confirm: () -> Bool = confirmResetOnboarding,
    reset: () -> Void = resetOnboarding
  ) {
    guard confirm() else { return }
    reset()
  }

  /// Pause works while recording and while paused (to change the length). A stopped
  /// recorder is not paused, so the timer would start capture the person had turned off.
  static func canPause(_ mode: RecordingControlMode) -> Bool {
    mode != .stopped
  }

  static func canResume(_ mode: RecordingControlMode) -> Bool {
    mode != .active
  }

  /// Cancel is the default button (Return) and the reset has no key, so a stray
  /// Return cannot reset. Escape is mapped to Cancel in `confirmResetOnboarding`.
  @MainActor static func makeResetOnboardingAlert() -> NSAlert {
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = String(localized: "Reset onboarding?")
    alert.informativeText = String(
      localized:
        "Dayflow quits and shows onboarding the next time you open it. Your recordings and timeline are kept."
    )
    let cancel = alert.addButton(withTitle: String(localized: "Cancel"))
    cancel.keyEquivalent = "\r"
    let reset = alert.addButton(withTitle: String(localized: "Reset and Quit"))
    reset.keyEquivalent = ""
    reset.hasDestructiveAction = true
    return alert
  }

  @MainActor static func confirmResetOnboarding() -> Bool {
    let alert = makeResetOnboardingAlert()
    // AppKit gives Escape only to a button titled with its own English "Cancel",
    // so map it here to keep it working under every interface language.
    let escape = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      guard event.keyCode == 53, event.window === alert.window else { return event }
      alert.buttons.first?.performClick(nil)
      return nil
    }
    defer { escape.map(NSEvent.removeMonitor) }
    NSApp.activate(ignoringOtherApps: true)
    return alert.runModal() == .alertSecondButtonReturn
  }

  @MainActor static func resetOnboarding() {
    UserDefaults.standard.set(false, forKey: "didOnboard")
    // Start again from the first onboarding step.
    UserDefaults.standard.set(0, forKey: "onboardingStep")
    UserDefaults.standard.removeObject(forKey: "onboardingHasPaidAI")
    UserDefaults.standard.removeObject(forKey: CategoryStore.StoreKeys.onboardingSelectedRole)
    UserDefaults.standard.removeObject(
      forKey: CategoryStore.StoreKeys.onboardingAppliedCategoryPreset)
    UserDefaults.standard.removeObject(
      forKey: CategoryStore.StoreKeys.onboardingCategoriesCustomized)
    UserDefaults.standard.removeObject(forKey: "onboardingSelectedProviderID")
    AppDelegate.permitTermination(reason: "reset_onboarding")
    NSApp.terminate(nil)
  }
}
