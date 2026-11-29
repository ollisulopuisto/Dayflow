"""Portable source guard; native XCTest is the behavioral acceptance."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class ActivationPolicyContract(unittest.TestCase):
    def test_window_in_front_promotes_unconditionally(self):
        for rel, marker in [
            ('Dayflow/Dayflow/System/StatusBarController.swift', 'openDayflow()'),
            ('Dayflow/Dayflow/Core/Notifications/NotificationService.swift', 'activateAppForNotificationTap()'),
            ('Dayflow/Dayflow/Views/UI/DailyBrief/DailyBriefMenuBarNotice.swift', 'private func open(target:'),
        ]:
            source = (ROOT / rel).read_text()
            body = source.split(marker, 1)[1]
            self.assertIn('WindowActivationPolicy.apply(.windowInFront)', body)

    def test_show_paths_no_longer_gate_on_dock_icon_preference(self):
        for rel in [
            'Dayflow/Dayflow/System/StatusBarController.swift',
            'Dayflow/Dayflow/Core/Notifications/NotificationService.swift',
            'Dayflow/Dayflow/Views/UI/DailyBrief/DailyBriefMenuBarNotice.swift',
        ]:
            source = (ROOT / rel).read_text()
            self.assertNotIn('if showDockIcon {', source)
            self.assertNotIn('if showDockIcon &&', source)

    def test_delegate_observes_focus_and_close(self):
        source = (ROOT / 'Dayflow/Dayflow/App/AppDelegate.swift').read_text()
        self.assertIn('NSWindow.didBecomeMainNotification', source)
        self.assertIn('NSApplication.didBecomeActiveNotification', source)
        self.assertIn('NSWindow.willCloseNotification', source)
        self.assertIn('WindowActivationPolicy.apply(.mainWindowClosed)', source)
        self.assertIn('WindowActivationPolicy.apply(.appActivated)', source)

    def test_settings_toggle_goes_through_policy(self):
        source = (ROOT / 'Dayflow/Dayflow/Views/UI/Settings/OtherSettingsViewModel.swift').read_text()
        self.assertIn('WindowActivationPolicy.apply(.dockIconPreferenceChanged(show: showDockIcon))', source)
        self.assertNotIn('NSApp.setActivationPolicy(showDockIcon ? .regular : .accessory)', source)


if __name__ == '__main__':
    unittest.main()
