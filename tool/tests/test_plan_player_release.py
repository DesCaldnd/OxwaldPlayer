import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from tool import plan_player_release as release


SHA = "a" * 40
PREVIOUS = "b" * 40
VERSION = (0, 3, 1)
BUILD = 4112


class PlanReleaseTest(unittest.TestCase):
    def test_reads_only_the_declared_version(self):
        self.assertEqual(release.configuration("name: app\nversion: 0.3.1+4112\n"), (VERSION, BUILD))
        for malformed in ("version: 0.3.1", "version: 0.3.1-beta+4112", "version: 0.3.1+4112\nversion: x"):
            with self.subTest(malformed=malformed), self.assertRaises(ValueError):
                release.configuration(malformed)

    def test_exact_merge_belongs_to_main(self):
        pull = {
            "merged_at": "2026-12-07T10:00:00Z", "merge_commit_sha": SHA,
            "base": {"ref": "main", "repo": {"id": release.REPOSITORY_ID}},
        }
        self.assertTrue(release.is_reviewed_merge([pull], SHA))
        self.assertFalse(release.is_reviewed_merge([pull], PREVIOUS))
        self.assertFalse(release.is_reviewed_merge([{**pull, "merged_at": None}], SHA))
        self.assertFalse(release.is_reviewed_merge([
            {**pull, "base": {"ref": "feature", "repo": {"id": release.REPOSITORY_ID}}},
        ], SHA))

    def test_first_stable_release_upgrades_legacy_and_local_apks(self):
        self.assertEqual(release.plan(VERSION, BUILD, "release", SHA, SHA), "package")
        for version, build in (((0, 3, 0), BUILD), (VERSION, 4111)):
            with self.subTest(version=version, build=build), self.assertRaisesRegex(ValueError, "first stable"):
                release.plan(version, build, "release", SHA, SHA)
        self.assertEqual(release.plan((0, 2, 0), 2, "prerelease", SHA, SHA), "package")

    def test_push_skips_unchanged_version_and_stale_new_release(self):
        self.assertEqual(release.plan((0, 2, 0), 2, "release", SHA, SHA, previous=((0, 2, 0), 2)), "skip")
        self.assertEqual(release.plan(VERSION, BUILD, "release", SHA, PREVIOUS), "skip")

    def test_new_release_requires_higher_semver_and_build(self):
        for version, build in (((0, 3, 2), 4112), (VERSION, 4113)):
            with self.subTest(version=version, build=build), self.assertRaisesRegex(ValueError, "increase both"):
                release.plan(version, build, "release", SHA, SHA, latest=(VERSION, BUILD))
        self.assertEqual(release.plan((0, 3, 2), 4113, "release", SHA, SHA, latest=(VERSION, BUILD)), "package")

    def test_public_retry_is_exact_source_and_release_type(self):
        self.assertEqual(release.plan(VERSION, BUILD, "release", SHA, PREVIOUS, published=(SHA, False)), "existing")
        for published in ((PREVIOUS, False), (SHA, True)):
            with self.subTest(published=published), self.assertRaisesRegex(ValueError, "already published"):
                release.plan(VERSION, BUILD, "release", SHA, SHA, published=published)

    def test_push_without_merged_pr_never_reaches_version_or_release_planning(self):
        with tempfile.TemporaryDirectory() as directory:
            event = Path(directory) / "push.json"
            event.write_text(json.dumps({"before": PREVIOUS, "after": SHA}), encoding="utf-8")
            with patch.dict(release.os.environ, {"GITHUB_EVENT_PATH": str(event)}), patch.object(
                release, "gh", return_value=[],
            ) as github:
                with self.assertRaisesRegex(ValueError, "merged PR"):
                    release.release_plan(SHA, operation="release", event="push", expected_revision="")
                github.assert_called_once_with(f"commits/{SHA}/pulls")

    def test_probe_needs_no_version_or_github_access(self):
        with patch.object(release, "gh", side_effect=AssertionError):
            self.assertEqual(release.release_plan(SHA, operation="probe", event="workflow_dispatch",
                                                  expected_revision=SHA), {"mode": "probe", "operation": "probe"})
            with self.assertRaisesRegex(ValueError, "match"):
                release.release_plan(SHA, operation="probe", event="workflow_dispatch", expected_revision=PREVIOUS)
