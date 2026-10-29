#!/usr/bin/env python3
"""Converts verified Essentia ONNX models for the APK and writes manifest.json.

Conversion = "fp16 weight storage": every float32 initializer is stored as float16 and
followed by a Cast->float32 node. ONNX Runtime constant-folds those casts at session init,
so inference runs in plain fp32 (no fp16 kernels required on the phone) while the file is
half the size. Dynamic int8 quantization was evaluated and rejected for EffNet (conv
activations quantized dynamically destroy the embedding: cosine ~0.5) — see docs/ml/MODELS.md.

Usage: prepare_models.py --src <dir with original .onnx/.json> --out app/assets/models
"""
import argparse
import hashlib
import json
import os

import numpy as np
import onnx
import onnxruntime as ort
from onnx import TensorProto, helper, numpy_helper

LICENSE = "CC BY-NC-SA 4.0"
BASE = "https://essentia.upf.edu/models"

PREPROCESSING = {
    "reference": "Essentia TensorflowInputMusiCNN (src/algorithms/spectral/tensorflowinputmusicnn.cpp)",
    "sample_rate": 16000,
    "channels": "mono (average channels), resampled to 16 kHz",
    "frame_size": 512,
    "hop_size": 256,
    "framing": "Essentia FrameCutter defaults: first frame centred on sample 0 (256 zeros "
               "prepended), frame k covers samples [256*k - 256, 256*k + 256), frames are emitted while their "
               "start < n_samples, tail zero-padded; n_frames = ceil((n_samples + 256) / 256)",
    "window": "hann, symmetric, w[i] = 0.5 - 0.5*cos(2*pi*i/511), not normalized (zero-phase "
              "rotation is used by Essentia but does not change the magnitude spectrum)",
    "fft_size": 512,
    "spectrum": "magnitude |X[k]|, k = 0..256 (257 bins), no 1/N scaling",
    "mel": {
        "bands": 96, "f_min": 0.0, "f_max": 8000.0, "scale": "slaney (linear < 1 kHz, log above)",
        "weighting": "linear (triangles in Hz)", "normalize": "unit_tri (each triangle divided by (f[i+2]-f[i])/2)",
        "type": "power: band = sum_k w[k] * |X[k]|^2",
        "librosa_equivalent": "librosa.filters.mel(sr=16000, n_fft=512, n_mels=96, fmin=0, fmax=8000, htk=False, norm='slaney')",
    },
    "compression": "log10(1 + 10000 * band)",
    "tensor_layout": "[patch, time_frame, mel_band] (row = one 512-sample frame)",
    "no_normalization": "no mean/std normalization is applied after the log",
}

BACKBONES = {
    "effnet": dict(src="discogs-effnet-bsdynamic-1", remote="feature-extractors/discogs-effnet",
                   patch_frames=128, patch_hop=62,
                   pooling="mean of the 1280-d embeddings over all patches of the fragment"),
    "musicnn": dict(src="msd-musicnn-1", remote="feature-extractors/musicnn",
                    patch_frames=187, patch_hop=93,
                    pooling="mean of the 200-d embeddings over all patches of the fragment"),
}

HEADS = [  # id, file stem, remote dir, backbone, role
    ("mood_happy", "mood_happy-discogs-effnet-1", "mood_happy", "effnet", None),
    ("mood_sad", "mood_sad-discogs-effnet-1", "mood_sad", "effnet", None),
    ("mood_relaxed", "mood_relaxed-discogs-effnet-1", "mood_relaxed", "effnet", None),
    ("mood_aggressive", "mood_aggressive-discogs-effnet-1", "mood_aggressive", "effnet", None),
    ("mood_party", "mood_party-discogs-effnet-1", "mood_party", "effnet", None),
    ("danceability", "danceability-discogs-effnet-1", "danceability", "effnet", None),
    ("mood_acoustic", "mood_acoustic-discogs-effnet-1", "mood_acoustic", "effnet", None),
    ("mood_electronic", "mood_electronic-discogs-effnet-1", "mood_electronic", "effnet", None),
    ("voice_instrumental", "voice_instrumental-discogs-effnet-1", "voice_instrumental", "effnet", None),
    ("mtg_jamendo_moodtheme", "mtg_jamendo_moodtheme-discogs-effnet-1", "mtg_jamendo_moodtheme", "effnet", None),
    ("arousal_valence_deam", "deam-msd-musicnn-2", "deam", "musicnn", "primary arousal/valence"),
    ("arousal_valence_emomusic", "emomusic-msd-musicnn-2", "emomusic", "musicnn", "alternative arousal/valence"),
]


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def to_fp16_weights(src, dst, min_elems=16):
    m = onnx.load(src)
    g = m.graph
    inits, casts = [], []
    for init in g.initializer:
        if init.data_type == TensorProto.FLOAT and int(np.prod(init.dims)) >= min_elems:
            t = numpy_helper.from_array(numpy_helper.to_array(init).astype(np.float16), init.name + "__fp16")
            inits.append(t)
            casts.append(helper.make_node("Cast", [t.name], [init.name], to=TensorProto.FLOAT,
                                          name=init.name + "__cast"))
        else:
            inits.append(init)
    del g.initializer[:]
    g.initializer.extend(inits)
    nodes = list(g.node)
    del g.node[:]
    g.node.extend(casts + nodes)
    m.doc_string = (m.doc_string + " | fp16 weight storage by OxwaldPlayer tool/ml/prepare_models.py").strip(" |")
    onnx.checker.check_model(m)
    onnx.save(m, dst)


def io_spec(path):
    s = ort.InferenceSession(path, providers=["CPUExecutionProvider"])
    fix = lambda shape: [d if isinstance(d, int) else "n" for d in shape]
    ins = [{"name": i.name, "shape": fix(i.shape), "type": "float32"} for i in s.get_inputs()]
    outs = [{"name": o.name, "shape": fix(o.shape), "type": "float32"} for o in s.get_outputs()]
    return s, ins, outs


def max_diff(a_path, b_path, rng):
    sa, ins, _ = io_spec(a_path)
    sb = ort.InferenceSession(b_path, providers=["CPUExecutionProvider"])
    shape = [4 if d == "n" else d for d in ins[0]["shape"]]
    # mel patches: log-mel range ~[0, 4]; embeddings: roughly N(0, 0.3)
    x = (rng.uniform(0, 3, shape) if len(shape) == 3 else rng.normal(0, 0.3, shape)).astype(np.float32)
    ra = sa.run(None, {ins[0]["name"]: x})
    rb = sb.run(None, {ins[0]["name"]: x})
    return {o.name: float(np.abs(p - q).max()) for o, p, q in zip(sa.get_outputs(), ra, rb)}


def final_op(path):
    m = onnx.load(path, load_external_data=False)
    producers = {o: n.op_type for n in m.graph.node for o in n.output}
    return [producers.get(o.name, "?") for o in m.graph.output]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    rng = np.random.default_rng(0)

    def convert(stem):
        src = os.path.join(a.src, stem + ".onnx")
        dst = os.path.join(a.out, stem + ".onnx")
        to_fp16_weights(src, dst)
        meta = json.load(open(os.path.join(a.src, stem + ".json"), encoding="utf-8"))
        return src, dst, meta

    manifest = {
        "schema_version": 1,
        "generated_by": "tool/fetch_models.sh",
        "source": BASE,
        "license": LICENSE,
        "license_url": BASE + "/LICENSE",
        "attribution": "Essentia models by the Music Technology Group, Universitat Pompeu Fabra",
        "storage": "fp16 weights + Cast to fp32 (folded at load); compute and I/O are float32",
        "runtime": "onnxruntime (CPU EP), opset 11/13",
        "preprocessing": PREPROCESSING,
        "backbones": [],
        "heads": [],
    }

    for bid, b in BACKBONES.items():
        src, dst, meta = convert(b["src"])
        _, ins, outs = io_spec(dst)
        names = {o["name"] for o in outs}
        assert {"activations", "embeddings"} <= names, outs
        manifest["backbones"].append({
            "id": bid,
            "name": meta["name"],
            "version": meta["version"],
            "file": os.path.basename(dst),
            "bytes": os.path.getsize(dst),
            "sha256": sha256(dst),
            "source_url": f"{BASE}/{b['remote']}/{b['src']}.onnx",
            "source_sha256": sha256(src),
            "source_bytes": os.path.getsize(src),
            "input": ins[0],
            "outputs": outs,
            "embedding_output": "embeddings",
            "embedding_dim": next(o["shape"][1] for o in outs if o["name"] == "embeddings"),
            "patch_frames": b["patch_frames"],
            "patch_hop_frames": b["patch_hop"],
            "last_patch": "discard (Essentia default); fragments shorter than one patch must be zero/repeat-padded",
            "pooling": b["pooling"],
            "activation_labels": meta["classes"],
            "conversion_max_abs_diff": max_diff(src, dst, rng),
        })

    for hid, stem, remote, backbone, role in HEADS:
        src, dst, meta = convert(stem)
        _, ins, outs = io_spec(dst)
        op = final_op(dst)[0]
        kind = {"Softmax": "softmax", "Sigmoid": "multilabel_sigmoid"}.get(op, "regression")
        entry = {
            "id": hid,
            "name": meta["name"],
            "version": meta["version"],
            "backbone": backbone,
            "file": os.path.basename(dst),
            "bytes": os.path.getsize(dst),
            "sha256": sha256(dst),
            "source_url": f"{BASE}/classification-heads/{remote}/{stem}.onnx",
            "source_sha256": sha256(src),
            "source_bytes": os.path.getsize(src),
            "input": ins[0],
            "output": outs[0],
            "output_kind": kind,
            "classes": meta["classes"],
            "conversion_max_abs_diff": max_diff(src, dst, rng),
        }
        if kind == "regression":
            entry["output_range"] = [1.0, 9.0]
            entry["note"] = "outputs (valence, arousal) in this order, trained on a 1..9 scale"
        if role:
            entry["role"] = role
        manifest["heads"].append(entry)

    total = sum(m["bytes"] for m in manifest["backbones"] + manifest["heads"])
    manifest["total_bytes"] = total
    with open(os.path.join(a.out, "manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2, ensure_ascii=False)
        f.write("\n")
    worst = max(v for m in manifest["backbones"] + manifest["heads"] for v in m["conversion_max_abs_diff"].values())
    print(f"wrote {len(manifest['backbones'])} backbones + {len(manifest['heads'])} heads, "
          f"{total / 1e6:.2f} MB, worst fp16-storage max|diff| = {worst:.4g}")


if __name__ == "__main__":
    main()
