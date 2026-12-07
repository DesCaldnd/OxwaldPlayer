"""Regression coverage for the native builder's output path ownership checks."""

from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


BUILDER = (
    Path(__file__).resolve().parents[2]
    / 'third_party/media_kit_libs_android_audio/android/build_libmpv.sh'
)


class MediaKitBuildGuardTest(unittest.TestCase):
    def assert_rejected(self, output, message):
        result = subprocess.run(
            ['bash', str(BUILDER), '/', shutil.which('true'), str(output)],
            text=True,
            capture_output=True,
            check=False,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(message, result.stderr)

    def test_unrelated_nonempty_directory_is_preserved(self):
        with tempfile.TemporaryDirectory() as root:
            output = Path(root) / 'data'
            output.mkdir()
            sentinel = output / 'sentinel'
            sentinel.write_text('leave me alone', encoding='utf-8')
            self.assert_rejected(output, 'unrelated or modified output')
            self.assertEqual(sentinel.read_text(encoding='utf-8'), 'leave me alone')

    def test_empty_gradle_scaffold_is_accepted(self):
        with tempfile.TemporaryDirectory() as root:
            output = Path(root) / 'generated'
            for folder in ('jniLibs', 'assets', 'sources'):
                (output / folder).mkdir(parents=True)
            result = subprocess.run(
                ['bash', str(BUILDER), '/', shutil.which('true'), str(output)],
                text=True,
                capture_output=True,
                check=False,
            )
            self.assertIn('Missing Android NDK', result.stderr)

    def test_linked_directory_is_preserved(self):
        with tempfile.TemporaryDirectory() as root:
            existing = Path(root) / 'data'
            existing.mkdir()
            sentinel = existing / 'sentinel'
            sentinel.write_text('leave me alone', encoding='utf-8')
            link = Path(root) / 'linked'
            link.symlink_to(existing, target_is_directory=True)
            self.assert_rejected(link, 'unsafe or symlinked output path')
            self.assertTrue(link.is_symlink())
            self.assertEqual(sentinel.read_text(encoding='utf-8'), 'leave me alone')

    def test_modified_previous_output_is_preserved(self):
        with tempfile.TemporaryDirectory() as root:
            output = Path(root) / 'generated'
            output.mkdir()
            marker = output / '.oxwald-media-kit-output'
            marker.write_text('OxwaldPlayer media-kit native output v1\n', encoding='utf-8')
            sentinel = output / 'unrelated'
            sentinel.write_text('preserve', encoding='utf-8')
            self.assert_rejected(output, 'unrelated or modified output')
            self.assertEqual(sentinel.read_text(encoding='utf-8'), 'preserve')
