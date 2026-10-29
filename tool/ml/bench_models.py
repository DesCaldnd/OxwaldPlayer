#!/usr/bin/env python3
"""Measures ONNX Runtime CPU latency of the mood pipeline for one 10 s fragment and
serves as a NumPy reference of the Essentia TensorflowInputMusiCNN front end.

Usage: bench_models.py --models app/assets/models [--seconds 10] [--runs 20]
"""
import argparse
import json
import os
import time

import numpy as np
import onnxruntime as ort

SR, FRAME, HOP, BANDS = 16000, 512, 256, 96


def hz2mel_slaney(hz):
    hz = np.asarray(hz, dtype=np.float64)
    logstep = np.log(6.4) / 27.0
    return np.where(hz < 1000.0, hz * 3.0 / 200.0, 15.0 + np.log(np.maximum(hz, 1e-9) / 1000.0) / logstep)


def mel2hz_slaney(mel):
    mel = np.asarray(mel, dtype=np.float64)
    logstep = np.log(6.4) / 27.0
    return np.where(mel < 15.0, mel * 200.0 / 3.0, 1000.0 * np.exp(logstep * (mel - 15.0)))


def mel_filterbank():
    """Essentia MelBands(inputSize=257, numberBands=96, sampleRate=16000, highFrequencyBound=8000,
    warpingFormula=slaneyMel, weighting=linear, normalize=unit_tri) -> [96, 257]."""
    n_bins = FRAME // 2 + 1
    edges = mel2hz_slaney(np.linspace(hz2mel_slaney(0.0), hz2mel_slaney(SR / 2), BANDS + 2))
    scale = (SR / 2) / (n_bins - 1)
    fb = np.zeros((BANDS, n_bins))
    for i in range(BANDS):
        lo, c, hi = edges[i], edges[i + 1], edges[i + 2]
        for j in range(int(np.ceil(lo / scale)), int(np.floor(hi / scale)) + 1):
            f = j * scale
            fb[i, j] = (f - lo) / (c - lo) if f < c else (hi - f) / (hi - c)
        fb[i] /= (hi - lo) / 2.0  # unit_tri
    return fb.astype(np.float32)


FB = mel_filterbank()
WINDOW = (0.5 - 0.5 * np.cos(2 * np.pi * np.arange(FRAME) / (FRAME - 1))).astype(np.float32)


def log_mel(signal):
    """16 kHz mono float signal -> [n_frames, 96] (Essentia TensorflowInputMusiCNN)."""
    n = len(signal)
    n_frames = int(np.ceil((n + FRAME / 2) / HOP))  # = Essentia FrameCutter output count
    padded = np.zeros(FRAME // 2 + (n_frames - 1) * HOP + FRAME, dtype=np.float32)
    padded[FRAME // 2:FRAME // 2 + n] = signal  # first frame centred on sample 0
    idx = np.arange(FRAME)[None, :] + HOP * np.arange(n_frames)[:, None]
    mag = np.abs(np.fft.rfft(padded[idx] * WINDOW, axis=1)).astype(np.float32)
    return np.log10(1.0 + 10000.0 * (mag ** 2) @ FB.T).astype(np.float32)


def patches(mel, size, hop):
    n = 1 + (mel.shape[0] - size) // hop  # lastPatchMode=discard
    return np.stack([mel[i * hop:i * hop + size] for i in range(n)])


def median_ms(fn, runs):
    fn()  # warm-up
    t = []
    for _ in range(runs):
        s = time.perf_counter()
        fn()
        t.append((time.perf_counter() - s) * 1000)
    return float(np.median(t))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--models", required=True)
    ap.add_argument("--seconds", type=float, default=10.0)
    ap.add_argument("--runs", type=int, default=20)
    a = ap.parse_args()
    man = json.load(open(os.path.join(a.models, "manifest.json"), encoding="utf-8"))
    bb = {b["id"]: b for b in man["backbones"]}

    rng = np.random.default_rng(1)
    t = np.arange(int(a.seconds * SR)) / SR
    sig = (0.3 * np.sin(2 * np.pi * 220 * t) + 0.2 * np.sin(2 * np.pi * 330 * t)
           + 0.05 * rng.standard_normal(t.size)).astype(np.float32)

    mel_ms = median_ms(lambda: log_mel(sig), a.runs)
    mel = log_mel(sig)
    pe = patches(mel, bb["effnet"]["patch_frames"], bb["effnet"]["patch_hop_frames"])
    pm = patches(mel, bb["musicnn"]["patch_frames"], bb["musicnn"]["patch_hop_frames"])
    print(f"fragment {a.seconds:.0f}s -> {mel.shape[0]} frames; effnet patches {pe.shape}, musicnn patches {pm.shape}")
    print(f"numpy log-mel: {mel_ms:.1f} ms")

    for threads in (1, 4):
        so = ort.SessionOptions()
        so.intra_op_num_threads = threads
        so.inter_op_num_threads = 1
        sess = lambda f: ort.InferenceSession(os.path.join(a.models, f), so, providers=["CPUExecutionProvider"])
        t0 = time.perf_counter()
        se, sm = sess(bb["effnet"]["file"]), sess(bb["musicnn"]["file"])
        heads = [(h, sess(h["file"])) for h in man["heads"]]
        load_ms = (time.perf_counter() - t0) * 1000
        emb_e = se.run(["embeddings"], {"melspectrogram": pe})[0].mean(0, keepdims=True)
        emb_m = sm.run(["embeddings"], {"melspectrogram": pm})[0].mean(0, keepdims=True)

        def run_heads():
            for h, s in heads:
                s.run(None, {h["input"]["name"]: emb_e if h["backbone"] == "effnet" else emb_m})

        r = {
            "effnet": median_ms(lambda: se.run(["embeddings"], {"melspectrogram": pe}), a.runs),
            "effnet_1patch": median_ms(lambda: se.run(["embeddings"], {"melspectrogram": pe[:1]}), a.runs),
            "musicnn": median_ms(lambda: sm.run(["embeddings"], {"melspectrogram": pm}), a.runs),
            "heads_all": median_ms(run_heads, a.runs),
        }
        total = mel_ms + r["effnet"] + r["musicnn"] + r["heads_all"]
        print(f"threads={threads}: load {load_ms:.0f} ms | effnet x{len(pe)} {r['effnet']:.1f} ms "
              f"({r['effnet_1patch']:.1f} ms/1 patch) | musicnn x{len(pm)} {r['musicnn']:.1f} ms | "
              f"{len(heads)} heads {r['heads_all']:.2f} ms | total incl. mel {total:.1f} ms")
    for h, s in heads:
        x = emb_e if h["backbone"] == "effnet" else emb_m
        out = s.run(None, {h["input"]["name"]: x})[0][0]
        top = np.argsort(out)[::-1][:3] if len(out) > 2 else range(len(out))
        print(f"  {h['id']:26s} " + ", ".join(f"{h['classes'][i]}={out[i]:.3f}" for i in top))


if __name__ == "__main__":
    main()
