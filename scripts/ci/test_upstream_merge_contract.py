"""Fork invariants that an upstream release merge must preserve."""
import pathlib
import re
import plistlib
import subprocess
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


def first_numbered_heading(changelog):
    """Return the first numbered release heading, skipping an Unreleased section."""
    match = re.search(r'^## \[(\d[^\]]*)\]', changelog, re.MULTILINE)
    return match.group(1) if match else None


class UpstreamMergeContractTests(unittest.TestCase):
    def test_changelog_version_skips_unreleased_heading(self):
        sample = '# Changelog\n\n## [Unreleased]\n\n## [2.9.1] - 2026-11-21\n\n## [2.9.0] - 2026-11-11\n'
        self.assertEqual(first_numbered_heading(sample), '2.9.1')
        self.assertEqual(first_numbered_heading('## [Unreleased]\n## [3.0.0]\n'), '3.0.0')
        self.assertIsNone(first_numbered_heading('## [Unreleased]\n'))

    def test_release_metadata_and_update_feed(self):
        info = plistlib.loads((ROOT / 'Dayflow/Dayflow/Info.plist').read_bytes())
        latest_version = first_numbered_heading((ROOT / 'CHANGELOG.md').read_text())
        self.assertEqual(info['CFBundleShortVersionString'], latest_version)
        self.assertTrue(info['CFBundleVersion'].isdigit())
        self.assertNotIn('SUFeedURL', info)
        self.assertFalse(info['SUEnableAutomaticChecks'])
        self.assertFalse(info['SUAutomaticallyUpdate'])
        project = (ROOT / 'Dayflow/Dayflow.xcodeproj/project.pbxproj').read_text()
        self.assertEqual(project.count(f"CURRENT_PROJECT_VERSION = {info['CFBundleVersion']};"), 6)
        self.assertEqual(project.count(f"MARKETING_VERSION = {info['CFBundleShortVersionString']};"), 6)
        self.assertIn('ONLY_ACTIVE_ARCH = NO;', project)

    def test_bundled_release_notes_match_repository(self):
        self.assertEqual((ROOT / 'Dayflow/Dayflow/CHANGELOG.md').read_bytes(),
                         (ROOT / 'CHANGELOG.md').read_bytes())

    def test_recording_keeps_both_cleanup_paths(self):
        source = (ROOT / 'Dayflow/Dayflow/Core/Recording/ScreenRecorder.swift').read_text()
        self.assertIn('FrameStore.shared.releaseReadResources()', source)
        self.assertIn('AccessibilityRecorder.shared.start()', source)
        self.assertIn('AccessibilityRecorder.shared.stop()', source)
        self.assertIn('AccessibilityLogStore.shared.close()', source)

    def test_fork_timeline_regressions_remain_in_place(self):
        paths = [
            'Dayflow/Dayflow/Views/UI/CanvasTimelineDataView.swift',
            'Dayflow/Dayflow/Views/UI/MainView/WeekTimelineGridView.swift',
        ]
        for path in paths:
            source = (ROOT / path).read_text()
            self.assertIn('TimelineCardWindow', source, path)
            self.assertIn('TimelineSearch', source, path)
            self.assertIn('TimelineScrollWindow', source, path)
            self.assertIn('weeklyHoursCover', source, path)
        types = (ROOT / 'Dayflow/Dayflow/Views/UI/CanvasTimelineTypes.swift').read_text()
        self.assertIn('enum TimelineCardWindow', types)
        self.assertIn('struct TimelineScrollWindow', types)
        self.assertIn('final class TimelineFooterCover', types)

    def test_reveal_mask_uses_fractional_gradient_stops(self):
        source = (ROOT / 'Dayflow/Dayflow/Views/UI/DailyBrief/Docket/DocketEffects.swift').read_text()
        for numerator in (26, 65, 104):
            self.assertIn(f'location: {numerator}.0 / 130.0', source)
            self.assertNotIn(f'location: {numerator} / 130', source)

    def test_sync_preserves_privacy_and_capture_guards(self):
        app = (ROOT / 'Dayflow/Dayflow/App/AppDelegate.swift').read_text()
        self.assertIn('PrivacyShield.shared.start()', app)
        self.assertNotIn('SupportChatSession.shared.start()', app)
        self.assertNotIn('startFlowWaitlistMonitoring()', app)
        recorder = (ROOT / 'Dayflow/Dayflow/Core/Recording/ScreenRecorder.swift').read_text()
        self.assertIn('BrowserPrivacy.redactionLabel()', recorder)
        self.assertIn('await blockedBrowserWindow()', recorder)
        self.assertIn('if let masker = PrivacyShieldMaskerBox.shared.current()', recorder)
        self.assertIn('VTCreateCGImageFromCVPixelBuffer', recorder)
        self.assertIn('try await maskSecrets(in: image, using: masker)', recorder)
        self.assertNotIn('return placeholder ?? image', recorder)
        self.assertEqual(recorder.count('guard _captureGeneration == generation'), 2)
        self.assertIn('placeholder, capturedAt: captureTime, idleSecondsAtCapture: idleSecondsAtCapture,\n          generation: generation)', recorder)

    def test_docket_consent_captures_selected_thread_before_handoff(self):
        source = (ROOT / 'Dayflow/Dayflow/Core/DailyBrief/DailyBriefStore.swift').read_text()
        handoff = source[source.index('  func handOffDocket('):source.index('  private func finishDocketRun(')]
        self.assertLess(handoff.index('let agent = thread?.1 ?? pickedApp ?? docketAgent'),
                        handoff.index('try await ProviderConsentGate.requireCLI(tool)'))
        self.assertLess(handoff.index('try await ProviderConsentGate.requireCLI(tool)'),
                        handoff.index('performHandOffDocket(item'))
        self.assertIn('threadID: thread?.0, briefPickedApp:', handoff)
        self.assertIn('thread == nil ? docketHandoffMethod : .paste', handoff)
        self.assertIn('!agent.isInstalled || agent.threadLink(thread: thread.0, folder: nil) == nil', handoff)
        self.assertLess(handoff.index('alert.runModal()'), handoff.index('try await ProviderConsentGate.requireCLI(tool)'))
        self.assertIn('agent.threadLink(thread: threadID, folder: folder)', handoff)

    def test_paid_plan_and_account_code_stays_out(self):
        """The fork is free software without accounts; an upstream merge must not bring them back."""
        app = ROOT / 'Dayflow/Dayflow'
        banned = re.compile(
            r'Dayflow Pro\b|Dayflow Plus\b|DayflowPro|DayflowAuthManager|DayflowBackendProvider'
            r'|SettingsAccountSection|SettingsReferralProgram|openAccountSettings|(?i:stripe (?:billing|checkout))'
            r'|entitlements\.plan')
        found = []
        for path in [*app.rglob('*.swift'), app / 'Localizable.xcstrings']:
            for number, line in enumerate(path.read_text().splitlines(), 1):
                if banned.search(line):
                    found.append(f'{path.relative_to(ROOT)}:{number}: {line.strip()[:120]}')
        self.assertEqual(found, [])
        providers = (app / 'Core/AI/LLMTypes.swift').read_text()
        provider_ids = providers[providers.index('enum LLMProviderID'):]
        self.assertNotIn('case dayflow', provider_ids)

    def test_security_fixes_survive_a_merge(self):
        """Upstream has none of these; a merge must not quietly undo them."""
        app = ROOT / 'Dayflow/Dayflow'
        for path in app.rglob('*.swift'):
            for number, line in enumerate(path.read_text().splitlines(), 1):
                if '--dangerously-skip-permissions' in line and not line.strip().startswith('//'):
                    self.fail(f'{path.relative_to(ROOT)}:{number} gives an AI tool every permission')
        playback = (app / 'Views/UI/Agents/AgentPlaybackView.swift').read_text()
        self.assertRegex(playback, r'static let pinnedVersion = "\d+\.\d+\.\d+"')
        self.assertIn('agentplayback@\\(Self.pinnedVersion)', playback)
        workflows = ROOT / '.github/workflows'
        for path in workflows.glob('*.yml'):
            for action in re.findall(r'uses:\s*(\S+)', path.read_text()):
                self.assertRegex(action, r'@[0-9a-f]{40}$', f'{path.name}: pin {action} to a commit')
        self.assertNotIn('contents: write', (workflows / 'build-macos.yml').read_text())
        rebuild = (workflows / 'upstream-rebuild.yml').read_text()
        build_job, publish_job = rebuild.split('\n  publish:\n')
        self.assertIn('xcodebuild', build_job)
        self.assertNotIn('contents: write', build_job)
        self.assertNotIn('xcodebuild', publish_job)
        # Pictures and icons named by a model must not load by themselves.
        for path in app.rglob('*.swift'):
            source = path.read_text()
            views = len(re.findall(r'^\s*Markdown\(', source, re.MULTILINE))
            for provider in ('.markdownImageProvider(', '.markdownInlineImageProvider('):
                self.assertEqual(source.count(provider), views, f'{path.name}: {provider}')
        icons = (app / 'Core/Net/FaviconService.swift').read_text()
        self.assertNotIn('/favicon.ico', icons)

    def test_flow_media_stays_out(self):
        """The fork has no Flow, and its videos and pictures added 60 MB to every download."""
        app = ROOT / 'Dayflow/Dayflow'
        media = [path for path in [*app.glob('Videos/*'), *app.glob('Assets.xcassets/**/*.imageset')]
                 if re.match(r'flow', path.name, re.IGNORECASE)]
        self.assertEqual([path.name for path in media], [])

    def test_every_named_image_exists(self):
        """A missing picture draws nothing and only logs a warning, so nobody would notice."""
        app = ROOT / 'Dayflow/Dayflow'
        available = {path.stem for path in app.glob('Assets.xcassets/**/*.imageset')}
        missing = []
        for path in app.rglob('*.swift'):
            for name in re.findall(r'\b(?:Image\(|NSImage\(named: )"([\w-]+)"', path.read_text()):
                if name not in available:
                    missing.append(f'{path.relative_to(ROOT)}: {name}')
        self.assertEqual(missing, [])

    def test_no_unresolved_conflicts(self):
        result = subprocess.run(['git', 'diff', '--check', 'HEAD'], cwd=ROOT, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == '__main__':
    unittest.main()
