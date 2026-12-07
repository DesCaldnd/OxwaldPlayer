import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from tool.ml import restore_release_models as models


class ReleaseModelsTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.repo = Path(temporary.name)
        self.directory = self.repo / models.ASSET_PATH
        self.directory.mkdir(parents=True)
        self.name = "example.onnx"
        self.payload = b"original-model"
        self.relative = f"feature-extractors/example/{self.name}"
        self.source_hash = "1" * 64
        source = (f"{models.ESSENTIA}/{self.relative}", self.source_hash)
        self.sources = {self.name: source}
        self.model = {
            "file": self.name,
            "source_url": source[0],
            "source_sha256": source[1],
            "sha256": hashlib.sha256(self.payload).hexdigest(),
            "bytes": len(self.payload),
        }
        self.manifest = {
            **models.PROVENANCE,
            "backbones": [self.model],
            "heads": [],
            "total_bytes": len(self.payload),
        }
        (self.directory / self.name).write_bytes(self.payload)
        self.manifest_pin = self.write_manifest()

    def write_manifest(self):
        data = json.dumps(self.manifest).encode()
        (self.directory / "manifest.json").write_bytes(data)
        return hashlib.sha256(data).hexdigest()

    def verify(self, message=None):
        with patch.object(models, "MANIFEST_SHA256", self.manifest_pin):
            if message:
                with self.assertRaisesRegex(ValueError, message):
                    models.verify_snapshot(self.directory, self.sources)
            else:
                self.assertEqual(models.verify_snapshot(self.directory, self.sources), (1, len(self.payload)))

    def test_exact_snapshot(self):
        self.verify()

    def test_same_size_corruption_rejected(self):
        (self.directory / self.name).write_bytes(b"corrupt!-model")
        self.verify("Model SHA-256 mismatch")

    def test_truncation_rejected(self):
        (self.directory / self.name).write_bytes(self.payload[:-1])
        self.verify("Model size mismatch")

    def test_unexpected_and_missing_files_rejected(self):
        extra = self.directory / "extra.onnx"
        extra.touch()
        self.verify("missing or unexpected files")
        extra.unlink()
        (self.directory / self.name).unlink()
        self.verify("missing or unexpected files")

    def test_changes_to_pinned_source_rejected(self):
        self.sources[self.name] = (self.sources[self.name][0], "2" * 64)
        self.verify("Pinned Essentia source changed")

    def test_license_change_and_manifest_replacement_rejected(self):
        self.manifest["license"] = "Apache-2.0"
        new_pin = self.write_manifest()
        self.verify("Pinned model manifest SHA-256 mismatch")
        self.manifest_pin = new_pin
        self.verify("Unexpected Essentia model license or provenance")

    def test_restore_from_local_git_preserves_marker_and_rejects_bad_snapshot(self):
        git = ["git", "-C", str(self.repo)]
        subprocess.run([*git, "init", "--quiet"], check=True)
        subprocess.run([*git, "add", models.ASSET_PATH], check=True)
        subprocess.run(
            [*git, "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qm", "Fixture"],
            check=True,
        )
        commit = subprocess.check_output([*git, "rev-parse", "HEAD"], text=True).strip()
        sources = self.repo / "tool/ml/model_sources.txt"
        sources.parent.mkdir(parents=True)
        sources.write_text(f"{self.relative}|{self.source_hash}\n", encoding="utf-8")
        for path in self.directory.iterdir():
            path.unlink()
        marker = self.directory / ".gitkeep"
        marker.write_text("marker\n", encoding="utf-8")
        with patch.object(models, "SNAPSHOT", commit):
            with patch.object(models, "MANIFEST_SHA256", self.manifest_pin):
                models.restore(self.repo)
                self.assertEqual(marker.read_text(encoding="utf-8"), "marker\n")
                self.assertEqual((self.directory / self.name).read_bytes(), self.payload)
            with patch.object(models, "MANIFEST_SHA256", "0" * 64):
                with self.assertRaisesRegex(ValueError, "Pinned model manifest SHA-256 mismatch"):
                    models.restore(self.repo)
        self.assertEqual((self.directory / self.name).read_bytes(), self.payload)
        self.assertFalse(any(self.directory.parent.glob(".release-models-*")))
