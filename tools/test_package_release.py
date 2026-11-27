import tempfile
import unittest
from pathlib import Path
import plistlib
from unittest.mock import patch

from package_release import MACOS_APP, macos_app_running, publish_candidate_files, publish_macos_candidate


class PublishCandidateTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.output = Path(temporary.name) / "build"
        self.stage = self.output / "staging"
        self.stage.mkdir(parents=True)
        self.names = ("Wilderness Hunt 0.8.0 Manifest.json", MACOS_APP)
        for folder, text in ((self.output, "old"), (self.stage, "new")):
            bundle = folder / MACOS_APP
            bundle.mkdir()
            (bundle / "version").write_text(text, encoding="utf-8")
            (folder / self.names[0]).write_text(text, encoding="utf-8")

    def assert_outputs(self, expected):
        self.assertEqual((self.output / MACOS_APP / "version").read_text(encoding="utf-8"), expected)
        self.assertEqual((self.output / self.names[0]).read_text(encoding="utf-8"), expected)
        self.assertEqual(list(self.output.glob("*.app")), [self.output / MACOS_APP])
        self.assertEqual(list(self.output.glob(".wilderness-replaced-*")), [])

    def test_replaces_existing_bundle_and_manifest(self):
        publish_candidate_files(self.stage, self.output, self.names, replace_existing=True)
        self.assert_outputs("new")

    def test_restores_existing_outputs_if_installing_bundle_fails(self):
        rename = Path.rename

        def fail_bundle(source, target):
            if source == self.stage / MACOS_APP and target == self.output / MACOS_APP:
                raise OSError("injected bundle install failure")
            return rename(source, target)

        with patch.object(Path, "rename", fail_bundle):
            with self.assertRaisesRegex(OSError, "injected bundle install failure"):
                publish_candidate_files(self.stage, self.output, self.names, replace_existing=True)
        self.assert_outputs("old")
        self.assertTrue((self.stage / MACOS_APP / "version").is_file())

    def test_archives_candidate_while_the_installed_bundle_is_running(self):
        with patch("package_release.macos_app_running", return_value=True):
            self.assertFalse(publish_macos_candidate(self.stage, self.output, (self.names[0],)))
        self.assertEqual((self.output / MACOS_APP / "version").read_text(), "old")
        self.assertEqual((self.output / self.names[0]).read_text(), "new")
        self.assertTrue((self.stage / MACOS_APP / "version").is_file())

    def test_busy_install_leaves_both_bundles_intact(self):
        with patch("package_release.macos_app_running", return_value=True):
            self.assertFalse(publish_macos_candidate(self.stage, self.output))
        self.assert_outputs("old")
        self.assertTrue((self.stage / MACOS_APP / "version").is_file())

    def test_process_path_does_not_match_another_bundle_with_the_same_executable_name(self):
        bundle = self.output / MACOS_APP
        contents = bundle / "Contents"
        contents.mkdir()
        with (contents / "Info.plist").open("wb") as stream:
            plistlib.dump({"CFBundleExecutable": "洪荒猎场"}, stream)
        own = contents / "MacOS" / "洪荒猎场"
        other = self.stage / MACOS_APP / "Contents" / "MacOS" / own.name
        with patch("package_release.source_output", return_value=f"{other}\n"):
            self.assertFalse(macos_app_running(bundle))
        with patch("package_release.source_output", return_value=f"{other}\n{own}\n"):
            self.assertTrue(macos_app_running(bundle))
