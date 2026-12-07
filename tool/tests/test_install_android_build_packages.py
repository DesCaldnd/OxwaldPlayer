import os
from pathlib import Path
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "install_android_build_packages.sh"
PACKAGES = "--install platforms;android-35 platforms;android-36 ndk;28.2.13676358 cmake;3.22.1"


class AndroidSdkInstallTest(unittest.TestCase):
    def run_install(self, failures=0, partial=0):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            manager = root / "sdkmanager"
            manager.write_text(
                '#!/bin/sh\n'
                'echo "$*" >> "$ATTEMPTS"\n'
                'count=$(wc -l < "$ATTEMPTS")\n'
                '[ "$count" -gt "$FAILURES" ] || exit 1\n'
                '[ "$count" -gt "$PARTIAL" ] || exit 0\n'
                'cd "$ANDROID_HOME" || exit 1\n'
                'mkdir -p platforms/android-35 platforms/android-36 ndk/28.2.13676358 cmake/3.22.1/bin\n'
                'echo package > platforms/android-35/android.jar\n'
                'echo package > platforms/android-36/android.jar\n'
                'echo ndk > ndk/28.2.13676358/source.properties\n'
                'touch cmake/3.22.1/bin/cmake\n'
                'chmod +x cmake/3.22.1/bin/cmake\n',
                encoding="utf-8",
            )
            sleeper = root / "sleep"
            sleeper.write_text('#!/bin/sh\necho "$1" >> "$BACKOFF"\n', encoding="utf-8")
            manager.chmod(0o755)
            sleeper.chmod(0o755)
            attempts = root / "attempts"
            backoff = root / "backoff"
            env = dict(os.environ, PATH=f"{root}:{os.environ['PATH']}", ANDROID_HOME=str(root),
                       ATTEMPTS=str(attempts), BACKOFF=str(backoff), FAILURES=str(failures), PARTIAL=str(partial))
            result = subprocess.run([SCRIPT], env=env, capture_output=True, text=True)
            return result, [p.read_text().splitlines() if p.exists() else [] for p in (attempts, backoff)]

    def test_retries_transient_error_and_detects_partial_install(self):
        result, (attempts, delay) = self.run_install(failures=1, partial=2)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(attempts, [PACKAGES] * 3)
        self.assertEqual(delay, ["3", "12"])

    def test_fails_after_three_unsuccessful_attempts(self):
        result, (attempts, delay) = self.run_install(failures=4)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(attempts, [PACKAGES] * 3)
        self.assertEqual(delay, ["3", "12"])

    def test_already_provisioned_sdk_needs_only_one_attempt(self):
        result, (attempts, delay) = self.run_install()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(attempts, [PACKAGES])
        self.assertFalse(delay)
