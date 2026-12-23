"""Tests for the fork's Sparkle feed. The keys are the public RFC 8032 test vectors."""
import base64
import contextlib
import io
import pathlib
import plistlib
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import sparkle_feed as feed

ROOT = pathlib.Path(__file__).resolve().parents[2]
SEED = bytes.fromhex("c5aa8df43f9f837bedb7442f31dcb7b166d38535076f094b85ce3a2e0b4458f7")
PUBLIC = bytes.fromhex("fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025")
MESSAGE = bytes.fromhex("af82")
SIGNATURE = bytes.fromhex(
    "6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac"
    "18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a")
URL = feed.DOWNLOAD_PREFIX + "macos-v2.9.9-manual.64.1/Dayflow.dmg"
NOTES = "https://github.com/ollisulopuisto/Dayflow/releases/tag/macos-v2.9.9-manual.64.1"


def key_environment(value):
    return mock.patch.dict("os.environ", {"SPARKLE_PRIVATE_KEY": value})


class Ed25519Tests(unittest.TestCase):
    def test_public_key_matches_rfc_8032(self):
        self.assertEqual(feed.public_key(SEED), PUBLIC)
        self.assertEqual(
            feed.public_key(bytes.fromhex(
                "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60")).hex(),
            "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a")

    def test_verify_accepts_only_the_signed_bytes(self):
        self.assertTrue(feed.verify(PUBLIC, MESSAGE, SIGNATURE))
        self.assertFalse(feed.verify(PUBLIC, MESSAGE + b"x", SIGNATURE))
        self.assertFalse(feed.verify(feed.public_key(bytes(32)), MESSAGE, SIGNATURE))
        self.assertFalse(feed.verify(PUBLIC, MESSAGE, bytes(64)))


class StampTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.plist = pathlib.Path(directory.name) / "Info.plist"
        self.plist.write_bytes((ROOT / "Dayflow/Dayflow/Info.plist").read_bytes())
        self.before = plistlib.loads(self.plist.read_bytes())

    def test_build_with_a_key_gets_the_fork_feed_and_its_public_key(self):
        with key_environment(base64.b64encode(SEED).decode() + "\n"):
            self.assertTrue(feed.stamp(self.plist, "182.64.1"))
        info = plistlib.loads(self.plist.read_bytes())
        self.assertEqual(info["CFBundleVersion"], "182.64.1")
        self.assertEqual(info["SUFeedURL"], feed.FEED_URL)
        self.assertEqual(base64.b64decode(info["SUPublicEDKey"]), PUBLIC)
        self.assertNotEqual(info["SUPublicEDKey"], self.before["SUPublicEDKey"])
        self.assertTrue(info["SUEnableAutomaticChecks"])
        self.assertTrue(info["SUAutomaticallyUpdate"])

    def test_build_without_a_key_gets_no_feed(self):
        with key_environment(""):
            self.assertFalse(feed.stamp(self.plist, "182.64.1"))
        self.assertEqual(
            plistlib.loads(self.plist.read_bytes()), {**self.before, "CFBundleVersion": "182.64.1"})

    def test_bad_key_stops_without_printing_it(self):
        output = io.StringIO()
        with key_environment("not-the-right-secret"), self.assertRaises(SystemExit) as stop, \
                contextlib.redirect_stdout(output), contextlib.redirect_stderr(output):
            feed.main(["check-key"])
        self.assertNotIn("not-the-right-secret", str(stop.exception) + output.getvalue())

    def test_build_numbers_only_go_up(self):
        numbers = ["182", feed.build_number("182", 64, 1), feed.build_number("182", 64, 2),
                   feed.build_number("182", 100, 1), "183", feed.build_number("183", 101, 1)]
        self.assertEqual(sorted(numbers, key=feed.version_key), numbers)


class AppcastTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.directory = pathlib.Path(directory.name)
        self.dmg = self.directory / "Dayflow.dmg"
        self.dmg.write_bytes(MESSAGE)
        self.plist = self.write_plist("182.64.1")

    def write_plist(self, build, **changes):
        path = self.directory / "App-Info.plist"
        path.write_bytes(plistlib.dumps({
            "CFBundleShortVersionString": "2.9.9", "CFBundleVersion": build,
            "LSMinimumSystemVersion": "14.0", "SUFeedURL": feed.FEED_URL,
            "SUPublicEDKey": base64.b64encode(PUBLIC).decode(), **changes}))
        return path

    def make(self, **changes):
        arguments = {
            "app_plist": self.plist, "dmg_path": self.dmg,
            "signature": base64.b64encode(SIGNATURE).decode(), "url": URL, "notes_url": NOTES}
        return feed.appcast(**{**arguments, **changes})

    def test_feed_describes_the_built_app(self):
        root = ET.fromstring(self.make())
        enclosure = root.find("channel/item/enclosure")
        sparkle = "{" + feed.SPARKLE_NS + "}"
        self.assertEqual(enclosure.get("url"), URL)
        self.assertEqual(enclosure.get("length"), str(len(MESSAGE)))
        self.assertEqual(enclosure.get(sparkle + "version"), "182.64.1")
        self.assertEqual(enclosure.get(sparkle + "shortVersionString"), "2.9.9")
        self.assertEqual(base64.b64decode(enclosure.get(sparkle + "edSignature")), SIGNATURE)
        self.assertEqual(root.findtext(f"channel/item/{sparkle}minimumSystemVersion"), "14.0")

    def test_wrong_signature_is_refused(self):
        self.dmg.write_bytes(b"tampered")
        with self.assertRaisesRegex(SystemExit, "does not match"):
            self.make()

    def test_app_with_another_feed_is_refused(self):
        self.write_plist("182.64.1", SUFeedURL="https://dayflow.so/appcast.xml")
        with self.assertRaisesRegex(SystemExit, "fork's update feed"):
            self.make()

    def test_draft_and_foreign_downloads_are_refused(self):
        for url in (feed.DOWNLOAD_PREFIX + "untagged-abc/Dayflow.dmg",
                    "https://github.com/JerryZLiu/Dayflow/releases/download/v3/Dayflow.dmg"):
            with self.assertRaisesRegex(SystemExit, "Not a public release"):
                self.make(url=url)

    def test_feed_never_goes_back_to_an_older_or_equal_build(self):
        previous = self.directory / "previous.xml"
        previous.write_bytes(self.make())
        for build in ("182.64.1", "182.9.1", "182"):
            self.write_plist(build)
            with self.assertRaisesRegex(SystemExit, "not newer"):
                self.make(previous=previous)
        self.write_plist("182.65.1")
        self.assertIn(b"182.65.1", self.make(previous=previous))


class ReleaseNotesTests(unittest.TestCase):
    CHANGELOG = "# Changelog\n\n## [Unreleased]\n\n### Added\n- New\n\n## [2.9.9] - 2026-11-25\n- Nine\n\n## [2.9] - 2026-01-01\n- Last\n"

    def test_manual_build_shows_unreleased_changes(self):
        self.assertEqual(
            feed.release_notes(self.CHANGELOG, "2.9.9", unreleased=True), "### Added\n- New")

    def test_manual_build_right_after_a_release_shows_that_version(self):
        empty = self.CHANGELOG.replace("### Added\n- New\n", "")
        self.assertEqual(feed.release_notes(empty, "2.9.9", unreleased=True), "- Nine")

    def test_tag_shows_exactly_its_own_version(self):
        self.assertEqual(feed.release_notes(self.CHANGELOG, "2.9.9"), "- Nine")
        self.assertEqual(feed.release_notes(self.CHANGELOG, "2.9"), "- Last")
        self.assertIn("See CHANGELOG.md", feed.release_notes(self.CHANGELOG, "9.9.9"))


class ReleaseWorkflowTests(unittest.TestCase):
    def setUp(self):
        self.text = (ROOT / ".github/workflows/release.yml").read_text()

    def test_publishing_is_opt_in(self):
        self.assertRegex(self.text, r"publish:\n(?:\s+.*\n)*?\s+default: false")

    def test_notes_are_looked_up_by_version_not_by_tag(self):
        self.assertIn('NOTES_ARGS=(--version "$RELEASE_VERSION")', self.text)
        self.assertNotIn("TAG_NUM", self.text)

    def test_feed_goes_live_after_the_public_download_is_checked(self):
        order = [self.text.index(needle) for needle in (
            "sparkle_feed.py stamp", "xcodebuild \"${XCODE_ARGS[@]}\" build",
            "- name: Launch check", "stapler staple", "gh release create \"$TAG\"", "cmp \"$RUNNER_TEMP/public.dmg\"",
            "gh release upload appcast")]
        self.assertEqual(order, sorted(order))


if __name__ == "__main__":
    unittest.main()
