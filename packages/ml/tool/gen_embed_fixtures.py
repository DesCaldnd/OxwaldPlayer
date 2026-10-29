#!/usr/bin/env python3
"""Generates the MoodEmbedder fixtures (packages/ml/test/fixtures/embed/) by running the real ONNX models
(app/assets/models, see docs/ml/MODELS.md) with onnxruntime on deterministic synthetic "tracks", following the
pipeline of lib/src/embed/mood_embedder.dart step by step:

  fragments (as MelFrontend.fragments) -> 16 kHz mono signal per fragment (recipes shared with test/mel_fixtures.dart)
  -> repeat-pad to one MusiCNN patch -> NumPy reference log-mel (tool/ml/bench_models.py::log_mel)
  -> EffNet / MusiCNN on all patches of all fragments in one batch -> per-fragment mean embeddings
  -> heads on the fragment means, outputs averaged over fragments -> positive probability by class name
  -> raw head vector (65), valence/arousal (1..9), normalized mood vector (67), voice/musicality.

Stored per track: per-patch backbone embeddings (raw little-endian float32), head outputs, checksums of the
backbone inputs, and the final vectors; plus a copy of manifest.json (the models themselves are not in git). The Dart test feeds the recorded model outputs back through a fake
InferencePort and checks that the Dart pre/post-processing reproduces the final vectors.

Usage: /opt/sdk/mlvenv/bin/python packages/ml/tool/gen_embed_fixtures.py
"""
import json
import math
import os
import sys

import numpy as np
import onnxruntime as ort

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, HERE)
from gen_mel_fixtures import make_signal  # noqa: E402  (also puts tool/ml on sys.path)
from bench_models import log_mel, patches  # noqa: E402

MODELS = os.path.join(ROOT, "app", "assets", "models")
OUT = os.path.join(ROOT, "packages", "ml", "test", "fixtures", "embed")
SR, HOP, FRAGMENT_MS = 16000, 256, 10000

BINARY = [("mood_happy", "happy"), ("mood_sad", "sad"), ("mood_relaxed", "relaxed"),
          ("mood_aggressive", "aggressive"), ("mood_party", "party"), ("danceability", "danceable"),
          ("mood_acoustic", "acoustic"), ("mood_electronic", "electronic"), ("voice_instrumental", "voice")]
THEME, AV = "mtg_jamendo_moodtheme", "arousal_valence_deam"
MUSICALITY = [4, 5, 7, 3]

# name, duration_ms, one signal recipe (n, components, clip) per planned fragment
TRACKS = [
    ("tones_4s", 4000, [(64000, [["sine", 220.0, 0.3], ["sine", 330.0, 0.2], ["am", 1760.0, 3.0, 0.7, 0.2]], None)]),
    ("short_1500ms", 1500, [(24000, [["chirp_log", 100.0, 6000.0, 0.5], ["impulses", 4000, 0, 0.8]], None)]),
    ("three_fragments_40s", 40000, [
        (160000, [["gauss", 0.3, 777], ["sine", 110.0, 0.2]], 0.9),
        (160000, [["am", 440.0, 2.0, 0.9, 0.4], ["square", 64, 0.15]], None),
        (160000, [["chirp_lin", 80.0, 7000.0, 0.4], ["impulses", 8000, 100, 0.9], ["uniform", 0.05, 4242]], None),
    ]),
]


def fragments(d, f=FRAGMENT_MS):
    """Same as fragmentOffsets() in lib/src/mel/dart_mel_frontend.dart."""
    def centred(num, den):
        return min(max(d // den * num + (d % den) * num // den - f // 2, 0), d - f)
    if d <= 0:
        return []
    if d < f:
        return [(0, d)]
    if d < 2 * f:
        return [(centred(1, 2), f)]
    if d < 3 * f:
        return [(centred(1, 4), f), (centred(3, 4), f)]
    return [(centred(k, 4), f) for k in (1, 2, 3)]


def min_samples(frames):
    return max(1, (frames - 1) * HOP - (HOP - 1))


def f32(x):
    return [float(v) for v in np.asarray(x, dtype=np.float32).ravel()]


def main():
    manifest = json.load(open(os.path.join(MODELS, "manifest.json"), encoding="utf-8"))
    specs = {m["id"]: m for m in manifest["backbones"] + manifest["heads"]}
    opts = ort.SessionOptions()
    opts.intra_op_num_threads = 1
    sess = {i: ort.InferenceSession(os.path.join(MODELS, specs[i]["file"]), opts, providers=["CPUExecutionProvider"])
            for i in ["effnet", "musicnn"] + [b for b, _ in BINARY] + [THEME, AV]}
    pe = (specs["effnet"]["patch_frames"], specs["effnet"]["patch_hop_frames"])
    pm = (specs["musicnn"]["patch_frames"], specs["musicnn"]["patch_hop_frames"])
    os.makedirs(OUT, exist_ok=True)
    tracks = []
    for name, duration, recipes in TRACKS:
        frags = fragments(duration)
        assert len(frags) == len(recipes), name
        eff_in, mnc_in = [], []
        for n, comps, clip in recipes:
            x = make_signal(n, comps, clip)
            x = np.resize(x, max(len(x), min_samples(max(pe[0], pm[0]))))  # np.resize tiles = repetition padding
            mel = log_mel(x)
            eff_in.append(patches(mel, *pe))
            mnc_in.append(patches(mel, *pm))

        def backbone(bid, ins):
            batch = np.concatenate(ins).astype(np.float32)
            out = specs[bid]["embedding_output"]
            emb = sess[bid].run([out], {specs[bid]["input"]["name"]: batch})[0].astype(np.float32)
            means, row = [], 0
            for p in ins:
                means.append((emb[row:row + len(p)].astype(np.float64).sum(0) / len(p)).astype(np.float32))
                row += len(p)
            b64 = batch.astype(np.float64)
            return emb, np.stack(means), {"shape": list(batch.shape), "sum": float(b64.sum()),
                                          "sumsq": float((b64 * b64).sum()), "first": f32(batch.ravel()[:8])}

        eff_emb, eff_means, eff_chk = backbone("effnet", eff_in)
        mnc_emb, mnc_means, mnc_chk = backbone("musicnn", mnc_in)
        head_out = {}

        def head(hid, inp):
            o = sess[hid].run([specs[hid]["output"]["name"]], {specs[hid]["input"]["name"]: inp})[0]
            head_out[hid] = o.astype(np.float32)
            return o.astype(np.float32).astype(np.float64).mean(0)

        raw = np.zeros(65)
        for i, (hid, pos) in enumerate(BINARY):
            raw[i] = head(hid, eff_means)[specs[hid]["classes"].index(pos)]
        raw[9:] = head(THEME, eff_means)
        av = head(AV, mnc_means)
        valence = float(np.float32(av[specs[AV]["classes"].index("valence")]))
        arousal = float(np.float32(av[specs[AV]["classes"].index("arousal")]))
        raw = raw.astype(np.float32).astype(np.float64)

        def av01(v):
            return min(max((v - 5) / 4, -1.0), 1.0)
        mood = [2 * p - 1 for p in raw[:9]]
        mood += [0.4 * min(max(math.log10(56 * max(p, 1e-6)) / 1.5, -1.0), 1.0) for p in raw[9:]]
        mood += [1.5 * av01(valence), 1.5 * av01(arousal)]
        musicality = max(raw[i] for i in MUSICALITY)
        backbone_vec = (eff_means.astype(np.float64).sum(0) / len(eff_means)).astype(np.float32)

        fname = f"{name}.f32"
        np.concatenate([eff_emb.ravel(), mnc_emb.ravel(), backbone_vec]).astype("<f4").tofile(os.path.join(OUT, fname))
        tracks.append({
            "name": name, "duration_ms": duration, "fragments": [list(f) for f in frags],
            "signals": [{"n": n, "components": c, "clip": cl} for n, c, cl in recipes],
            "file": fname, "effnet_rows": int(len(eff_emb)), "musicnn_rows": int(len(mnc_emb)),
            "effnet_input": eff_chk, "musicnn_input": mnc_chk,
            "effnet_means_sum": float(eff_means.astype(np.float64).sum()),
            "musicnn_means_sum": float(mnc_means.astype(np.float64).sum()),
            "head_outputs": {k: {"shape": list(v.shape), "data": f32(v)} for k, v in head_out.items()},
            "expected": {"head_probs": [float(v) for v in raw], "valence": valence, "arousal": arousal,
                         "mood": mood, "voice_score": float(raw[8]), "musicality": float(musicality)},
        })
        print(f"{name:20s} fragments={frags} effnet patches={len(eff_emb)} musicnn patches={len(mnc_emb)} "
              f"voice={raw[8]:.3f} musicality={musicality:.3f} valence={valence:.2f} arousal={arousal:.2f}")
    # The models are not in git; the tests need the manifest they were generated with.
    with open(os.path.join(OUT, "manifest.json"), "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, indent=1, ensure_ascii=False)
        fh.write("\n")
    with open(os.path.join(OUT, "fixtures.json"), "w", encoding="utf-8") as fh:
        json.dump({"generated_by": "packages/ml/tool/gen_embed_fixtures.py", "onnxruntime": ort.__version__,
                   "tracks": tracks}, fh, indent=1)
        fh.write("\n")


if __name__ == "__main__":
    main()
