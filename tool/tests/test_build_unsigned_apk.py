"""Reject signing inputs and signed or damaged CI artifacts."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "build_unsigned_apk.sh"


class BuildUnsignedApkTest(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        (self.root / "tool").mkdir()
        (self.root / "app/android").mkdir(parents=True)
        self.script = self.root / "tool/build_unsigned_apk.sh"
        shutil.copyfile(SCRIPT, self.script)
        self.command("bin/flutter", 'test "$ORG_GRADLE_PROJECT_oxwaldUnsignedRelease" = true')
        self.command("tool/check_apk_jni.sh", "true")
        self.tools = "sdk/build-tools/36.0.0"
        self.command(f"{self.tools}/zipalign", "true")

    def command(self, name, body):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(f"#!/bin/sh\n{body}\n")
        path.chmod(0o755)

    def build(self, verifier):
        self.command(f"{self.tools}/apksigner", verifier)
        return subprocess.run(
            ["bash", str(self.script)],
            capture_output=True,
            text=True,
            env={
                **os.environ,
                "PATH": f"{self.root / 'bin'}:{os.environ['PATH']}",
                "ANDROID_HOME": str(self.root / "sdk"),
            },
        )

    def test_only_expected_unsigned_diagnostic_succeeds(self):
        result = self.build("printf 'DOES NOT VERIFY\\nERROR: Missing META-INF/MANIFEST.MF\\n'; exit 1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Verified unsigned Android APK", result.stdout)

    def test_reject_signed_and_damaged_artifacts(self):
        for verifier, error in (("exit 0", "Expected an unsigned Android APK"),
                                ("echo Invalid APK; exit 1", "Invalid APK")):
            with self.subTest(error=error):
                result = self.build(verifier)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(error, result.stderr)

    def test_signing_properties_rejected_before_build(self):
        (self.root / "app/android/key.properties").touch()
        self.command("bin/flutter", "echo unexpected-build")
        result = self.build("exit 1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("without android/key.properties", result.stderr)
        self.assertNotIn("unexpected-build", result.stdout)
