#!/usr/bin/env python3
"""Restore the verified Essentia assets previously distributed in Player."""

import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile


REPOSITORY = "https://github.com/DesCaldnd/OxwaldPlayer.git"
SNAPSHOT = "bbd32b3c08f74f6504ca897e89541f0d5521c725"
MANIFEST_SHA256 = "4bdb290df46767060a541bcd738bab5a11957d8f4ce580a4e6c3741196e37b0c"
ASSET_PATH = "app/assets/models"
ESSENTIA = "https://essentia.upf.edu/models"
PROVENANCE = {
    "schema_version": 1,
    "source": ESSENTIA,
    "license": "CC BY-NC-SA 4.0",
    "license_url": f"{ESSENTIA}/LICENSE",
    "attribution": "Essentia models by the Music Technology Group, Universitat Pompeu Fabra",
}


def verify_snapshot(directory, sources):
    raw_manifest = (directory / "manifest.json").read_bytes()
    if hashlib.sha256(raw_manifest).hexdigest() != MANIFEST_SHA256:
        raise ValueError("Pinned model manifest SHA-256 mismatch")
    manifest = json.loads(raw_manifest)
    if any(manifest.get(key) != value for key, value in PROVENANCE.items()):
        raise ValueError("Unexpected Essentia model license or provenance")

    records = manifest["backbones"] + manifest["heads"]
    names = {model["file"] for model in records}
    if names != sources.keys() or len(records) != len(sources):
        raise ValueError("Model manifest does not match the current pinned ONNX sources")
    if {path.name for path in directory.iterdir()} != names | {"manifest.json"}:
        raise ValueError("Model snapshot contains missing or unexpected files")

    total = 0
    for model in records:
        name = model["file"]
        if (model["source_url"], model["source_sha256"]) != sources[name]:
            raise ValueError(f"Pinned Essentia source changed for {name}")
        path = directory / name
        if path.stat().st_size != model["bytes"]:
            raise ValueError(f"Model size mismatch: {name}")
        with path.open("rb") as payload:
            digest = hashlib.file_digest(payload, "sha256").hexdigest()
        if digest != model["sha256"]:
            raise ValueError(f"Model SHA-256 mismatch: {name}")
        total += model["bytes"]
    if total != manifest["total_bytes"]:
        raise ValueError("Model snapshot total size mismatch")
    return len(records), total


def restore(repo):
    git = ["git", "-C", str(repo)]
    if subprocess.run(
        [*git, "cat-file", "-e", f"{SNAPSHOT}^{{commit}}"], stderr=subprocess.DEVNULL
    ).returncode:
        subprocess.run(
            [*git, "fetch", "--depth=1", "--no-tags", "--no-write-fetch-head", REPOSITORY, SNAPSHOT],
            check=True,
        )

    sources = {}
    for line in (repo / "tool/ml/model_sources.txt").read_text(encoding="utf-8").splitlines():
        relative, digest = line.split("|")
        if relative.endswith(".onnx"):
            name = Path(relative).name
            if name in sources:
                raise ValueError(f"Duplicate pinned ONNX source: {name}")
            sources[name] = (f"{ESSENTIA}/{relative}", digest)

    tree = subprocess.check_output([*git, "ls-tree", "-z", f"{SNAPSHOT}:{ASSET_PATH}"])
    names = set()
    for entry in tree.rstrip(b"\0").split(b"\0"):
        metadata, name = entry.split(b"\t", 1)
        if not metadata.startswith(b"100644 blob "):
            raise ValueError("Model snapshot must contain only regular data files")
        names.add(name.decode("ascii"))
    if names != sources.keys() | {"manifest.json"}:
        raise ValueError("Pinned Git snapshot does not match the current model source list")

    destination = repo / ASSET_PATH
    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.is_symlink() or (
        destination.exists()
        and any(
            path.is_symlink() or not path.is_file() or path.name not in names | {".gitkeep"}
            for path in destination.iterdir()
        )
    ):
        raise ValueError(f"Unexpected files in model output directory: {destination}")

    with tempfile.TemporaryDirectory(prefix=".release-models-", dir=destination.parent) as temp:
        stage = Path(temp) / "verified"
        stage.mkdir()
        for name in sorted(names):
            with (stage / name).open("wb") as payload:
                subprocess.run([*git, "show", f"{SNAPSHOT}:{ASSET_PATH}/{name}"], stdout=payload, check=True)
        count, total = verify_snapshot(stage, sources)

        keep = destination / ".gitkeep"
        if keep.exists():
            shutil.copyfile(keep, stage / keep.name)
        previous = Path(temp) / "previous"
        if destination.exists():
            destination.rename(previous)
        try:
            stage.rename(destination)
        except OSError:
            if previous.exists():
                previous.rename(destination)
            raise
    return count, total


if __name__ == "__main__":
    try:
        count, total = restore(Path(__file__).resolve().parents[2])
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        raise SystemExit(str(error)) from error
    print(f"Verified {count} Essentia models ({total} bytes) from {SNAPSHOT}")
