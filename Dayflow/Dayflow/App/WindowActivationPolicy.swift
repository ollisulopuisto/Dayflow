import AppKit

/// Menu-bar mode (Dock icon hidden) runs Dayflow as an accessory app, and accessory apps
/// never own the menu bar. Focusing the main window from a window switcher (or clicking it)
/// then leaves the previous app's menus in place, usually Finder's, with Dayflow's own menu
/// and shortcuts unreachable. While the main window is on screen the app must be .regular;
/// when the last main window closes we honor the saved Dock-icon preference again.
enum WindowActivationPolicy {
  enum Event {
    /// The main window is being shown or just became main: Dayflow needs its menu bar.
    case windowInFront
    /// The app activated without a show path running, e.g. a window switcher raised it.
    case appActivated
    /// A main-style window closed; check remaining windows before demoting.
    case mainWindowClosed
    /// The user toggled Settings > "Show Dock icon".
    case dockIconPreferenceChanged(show: Bool)
  }

  /// Pure decision, kept separate from AppKit state so tests don't need a live NSApp.
  static func targetPolicy(
    for event: Event,
    current: NSApplication.ActivationPolicy,
    showsDockIcon: Bool,
    isMainWindowOnScreen: Bool
  ) -> NSApplication.ActivationPolicy? {
    switch event {
    case .windowInFront:
      return current == .regular ? nil : .regular
    case .appActivated:
      guard isMainWindowOnScreen, current != .regular else { return nil }
      return .regular
    case .mainWindowClosed, .dockIconPreferenceChanged(show: false):
      guard !showsDockIcon, !isMainWindowOnScreen, current == .regular else { return nil }
      return .accessory
    case .dockIconPreferenceChanged(show: true):
      return current == .regular ? nil : .regular
    }
  }

  @MainActor
  static func apply(_ event: Event) {
    guard
      let target = targetPolicy(
        for: event,
        current: NSApp.activationPolicy(),
        showsDockIcon: showsDockIcon,
        isMainWindowOnScreen: AppVisibility.isMainWindowOnScreen
      )
    else { return }
    NSApp.setActivationPolicy(target)
  }

  @MainActor
  static var showsDockIcon: Bool {
    UserDefaults.standard.object(forKey: "showDockIcon") as? Bool ?? true
  }
}
