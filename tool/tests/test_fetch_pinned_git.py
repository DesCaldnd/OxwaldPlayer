import os
from pathlib import Path
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "fetch_pinned_git.sh"
REPO = "https://github.com/FFmpeg/FFmpeg.git"
SHA = "a" * 40


class PinnedGitFetchTest(unittest.TestCase):
    def run_fetch(self, failures=0, fetched=SHA, url=REPO, revision=SHA):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            git = root / "git"
            git.write_text(
                '#!/bin/sh\n'
                'if [ "$3" = fetch ]; then\n'
                '  printf "%s %s\\n" "$6" "$7" >> "$ATTEMPTS"\n'
                '  [ "$(wc -l < "$ATTEMPTS")" -gt "$FAILURES" ]\n'
                'else\n'
                '  printf "%s\\n" "$FETCHED"\n'
                'fi\n',
                encoding="utf-8",
            )
            sleeper = root / "sleep"
            sleeper.write_text('#!/bin/sh\nprintf "%s\\n" "$1" >> "$BACKOFF"\n', encoding="utf-8")
            git.chmod(0o755)
            sleeper.chmod(0o755)
            attempts = root / "attempts"
            backoff = root / "backoff"
            env = dict(os.environ, PATH=f"{root}:{os.environ['PATH']}", ATTEMPTS=str(attempts),
                       BACKOFF=str(backoff), FAILURES=str(failures), FETCHED=fetched)
            result = subprocess.run([SCRIPT, root, url, revision], env=env, capture_output=True, text=True)
            return result, [p.read_text().splitlines() if p.exists() else [] for p in (attempts, backoff)]

    def test_transient_git_failures_retry_only_the_same_pin(self):
        result, (attempts, backoff) = self.run_fetch(failures=2)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(attempts, [f"{REPO} {SHA}"] * 3)
        self.assertEqual(backoff, ["3", "12"])

    def test_permanent_failure_stops_after_three_attempts(self):
        result, (attempts, backoff) = self.run_fetch(failures=5)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(len(attempts), 3)
        self.assertEqual(backoff, ["3", "12"])

    def test_successful_fetch_with_wrong_sha_is_rejected_without_retry(self):
        result, (attempts, backoff) = self.run_fetch(fetched="b" * 40)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Unexpected source revision", result.stderr)
        self.assertEqual(len(attempts), 1)
        self.assertFalse(backoff)

    def test_no_arbitrary_url_or_mutable_branch(self):
        for url, revision in (("https://example.com/FFmpeg/FFmpeg.git", SHA), (REPO, "main")):
            with self.subTest(url=url, revision=revision):
                result, (attempts, _) = self.run_fetch(url=url, revision=revision)
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse(attempts)
