import shutil
import tempfile
import unittest
from pathlib import Path

from scripts.prepare_release import ASSETS, prepare


class PrepareReleaseTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        repo = Path(__file__).resolve().parents[1]
        for name in ("Dockerfile", "docker-compose.yaml", "README.md", "release-assets.sha256"):
            shutil.copyfile(repo / name, self.root / name)

    def release(self, tag="v98.1.4", binary="v98.1.4"):
        return {
            "tag_name": tag,
            "draft": False,
            "prerelease": False,
            "assets": [
                {"name": f"velociraptor-{binary}-{suffix}", "digest": "sha256:" + str(i) * 64}
                for i, suffix in enumerate(ASSETS, 1)
            ],
        }

    def test_prepares_stable_release(self):
        result = prepare(self.root, self.release(), "v98.1.3")
        self.assertEqual(result, {"tag": "v98.1.4", "binary_version": "v98.1.4", "publish": "true"})
        self.assertIn("ARG VELOCIRAPTOR_VERSION=v98.1.4", (self.root / "Dockerfile").read_text())
        self.assertIn("graype28/velociraptor:v98.1.4", (self.root / "docker-compose.yaml").read_text())
        self.assertIn("/releases/tag/v98.1.4", (self.root / "README.md").read_text())
        self.assertEqual(len((self.root / "release-assets.sha256").read_text().splitlines()), 4)

    def test_existing_or_older_release_is_a_noop(self):
        self.assertIsNone(prepare(self.root, self.release(), "v98.1.4"))
        self.assertIsNone(prepare(self.root, self.release(), "v98.1.5"))

    def test_draft_and_prerelease_are_skipped(self):
        for field in ("draft", "prerelease"):
            with self.subTest(field=field):
                release = self.release()
                release[field] = True
                self.assertIsNone(prepare(self.root, release, "v98.1.3"))

    def test_verification_mode_builds_existing_tag_but_disables_publishing(self):
        self.assertEqual(prepare(self.root, self.release(), "v98.1.4", True)["publish"], "false")

    def test_missing_digest_does_not_modify_source(self):
        before = (self.root / "Dockerfile").read_text()
        release = self.release()
        release["assets"][0]["digest"] = None
        with self.assertRaisesRegex(ValueError, "no verified SHA-256"):
            prepare(self.root, release, "v98.1.3")
        self.assertEqual((self.root / "Dockerfile").read_text(), before)

    def test_incomplete_asset_set_is_rejected(self):
        release = self.release()
        release["assets"].pop()
        with self.assertRaisesRegex(ValueError, "four required AMD64 assets"):
            prepare(self.root, release, "v98.1.3")

    def test_major_minor_tag_with_patch_version_in_binary_names(self):
        result = prepare(self.root, self.release("v98.2", "v98.2.0"), "v98.1.4")
        self.assertEqual(result["tag"], "v98.2")
        self.assertEqual(result["binary_version"], "v98.2.0")
        dockerfile = (self.root / "Dockerfile").read_text()
        self.assertIn("ARG VELOCIRAPTOR_RELEASE=v98.2\n", dockerfile)
        self.assertIn("ARG VELOCIRAPTOR_VERSION=v98.2.0\n", dockerfile)


if __name__ == "__main__":
    unittest.main()
