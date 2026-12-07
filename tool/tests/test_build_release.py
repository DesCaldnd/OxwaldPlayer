"""Exercise the normal release script against reproducible APK badging fixtures."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


RELEASE_SCRIPT = Path(__file__).resolve().parents[1] / 'build_release.sh'
SIGNER_DIGEST = '0' * 64
APK_NAMES = ('app-release.apk', 'app-armeabi-v7a-release.apk', 'app-arm64-v8a-release.apk', 'app-x86_64-release.apk')


class BuildReleaseIdentityTest(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        (self.root / 'tool').mkdir()
        self.script = self.root / 'tool/build_release.sh'
        shutil.copyfile(RELEASE_SCRIPT, self.script)
        self._command('tool/check_apk_jni.sh', 'true')
        self._command('bin/flutter', 'true')
        self._command('sdk/build-tools/36.0.0/apksigner', f"printf 'Signer #1 certificate SHA-256 digest: {SIGNER_DIGEST}\\n'")
        self._command('sdk/build-tools/36.0.0/aapt', 'test "$1 $2" = "dump badging" || exit 1\ncat "$3"')
        (self.root / 'app/android').mkdir(parents=True)
        (self.root / 'app/android/key.properties').touch()
        self.apk_dir = self.root / 'app/build/app/outputs/flutter-apk'
        self.apk_dir.mkdir(parents=True)
        for name in APK_NAMES:
            self._apk(name)

    def _command(self, name, contents):
        dest = self.root / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text('#!/bin/sh\n' + contents + '\n')
        dest.chmod(0o755)

    def _apk(self, name, package='com.oxwald.player', build=4111, version='0.3.0'):
        (self.apk_dir / name).write_text(
            f"package: name='{package}' versionCode='{build}' versionName='{version}' compileSdkVersion='36'\n"
        )

    def _release(self):
        return subprocess.run(
            ['bash', str(self.script)],
            env={
                **os.environ,
                'PATH': f"{self.root / 'bin'}:{os.environ['PATH']}",
                'ANDROID_HOME': str(self.root / 'sdk'),
                'BUILD_NUMBER': '4111',
                'BUILD_NAME': '0.3.0',
                'APK_CERT_SHA256': SIGNER_DIGEST,
                'OXWALD_PLAYER_RELEASE_ED25519': '',
            },
            capture_output=True,
            text=True,
        )

    def test_equal_package_and_version_publish_all_four_apks(self):
        result = self._release()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(sorted(p.name for p in (self.root / 'dist').iterdir()), sorted(APK_NAMES))

    def test_abi_build_offset_blocks_copying_any_apk(self):
        self._apk('app-x86_64-release.apk', build=8111)
        result = self._release()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Package or version mismatch in', result.stderr)
        self.assertIn('8111', result.stderr)
        self.assertFalse((self.root / 'dist').exists())

    def test_wrong_package_or_version_name_blocks_copying(self):
        for identity in ({'package': 'com.oxwald.player.debug'}, {'version': '0.3.1'}):
            with self.subTest(**identity):
                self._apk('app-arm64-v8a-release.apk', **identity)
                result = self._release()
                self.assertNotEqual(result.returncode, 0)
                self.assertIn('Package or version mismatch in', result.stderr)
                self.assertFalse((self.root / 'dist').exists())

    def test_universal_must_match_requested_build(self):
        self._apk('app-release.apk', build=4110)
        result = self._release()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Unexpected package or version in', result.stderr)
        self.assertFalse((self.root / 'dist').exists())


if __name__ == '__main__':
    unittest.main()
