import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from package_release import MACOS_APP, publish_candidate_files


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
