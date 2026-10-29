#!/usr/bin/env python3
"""Generates the log-mel test fixtures of packages/ml (test/fixtures/mel/) from the NumPy reference
front-end (tool/ml/bench_models.py::log_mel), and cross-checks it against Essentia
TensorflowInputMusiCNN and, if built, the native library (native/build-host/liboxw_native.so).

Signals are not stored: they are described by small recipes in fixtures.json and regenerated
bit-identically (up to libm 1-ulp differences) by test/mel_fixtures.dart. Only the reference
log-mel matrices are stored, as raw little-endian float32 [frames x 96].

Usage: /opt/sdk/mlvenv/bin/python packages/ml/tool/gen_mel_fixtures.py [--check-only]
"""
import argparse
import ctypes
import json
import os
import sys

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tool", "ml"))
from bench_models import log_mel  # noqa: E402  (NumPy reference of the Essentia front-end)

SR = 16000
OUT = os.path.join(ROOT, "packages", "ml", "test", "fixtures", "mel")

# name, n_samples, components, clip. Component types (all evaluated in float64, summed in order,
# optionally clipped to +-clip, then rounded to float32):
#   sine [hz, amp]; chirp_lin [f0, f1, amp]; chirp_log [f0, f1, amp]; am [hz, fm, depth, amp];
#   uniform [amp, seed]; gauss [amp, seed]; square [period, amp]; impulses [period, offset, amp]; dc [value]
SIGNALS = [
    ("silence", 16000, [], None),
    ("sine_440", 16000, [["sine", 440.0, 0.5]], None),
    ("sine_1000_loud", 16000, [["sine", 1000.0, 0.9]], None),
    ("sine_60", 16000, [["sine", 60.0, 0.7]], None),
    ("sine_7900", 16000, [["sine", 7900.0, 0.5]], None),
    ("two_tone", 16000, [["sine", 220.0, 0.3], ["sine", 330.0, 0.2]], None),
    ("chirp_lin_3s", 48000, [["chirp_lin", 50.0, 7950.0, 0.6]], None),
    ("chirp_log_2s", 32000, [["chirp_log", 100.0, 6000.0, 0.5]], None),
    ("noise_uniform", 16000, [["uniform", 0.5, 12345]], None),
    ("noise_gauss", 16000, [["gauss", 0.3, 777]], None),
    ("clipped_sine", 16000, [["sine", 200.0, 3.0]], 1.0),
    ("square_320", 16000, [["square", 50, 0.4]], None),
    ("impulse_train", 16000, [["impulses", 100, 0, 1.0]], None),
    ("single_impulse", 4000, [["impulses", 1000000, 0, 1.0]], None),
    ("dc_offset", 8000, [["dc", 0.5]], None),
    ("tiny_100", 100, [["sine", 523.25, 0.8]], None),
    ("one_sample", 1, [["dc", 0.7]], None),
    ("am_tone", 16000, [["am", 1000.0, 4.0, 0.8, 0.6]], None),
    ("quiet_mix", 16000, [["sine", 3000.0, 0.001], ["gauss", 0.0005, 99]], None),
    ("odd_length_mix", 12345, [["sine", 150.0, 0.4], ["chirp_lin", 2000.0, 4000.0, 0.2], ["uniform", 0.05, 5]],
     0.5),
]


class XorShift32:
    """Deterministic PRNG shared with the Dart generator: u in [0, 1) with 24-bit resolution."""

    def __init__(self, seed):
        self.s = (seed & 0xFFFFFFFF) or 0x9E3779B9

    def next(self):
        s = self.s
        s ^= (s << 13) & 0xFFFFFFFF
        s ^= s >> 17
        s ^= (s << 5) & 0xFFFFFFFF
        self.s = s
        return (s >> 8) / 16777216.0


def component(c, n):
    t = np.arange(n, dtype=np.float64) / SR
    kind = c[0]
    if kind == "sine":
        return c[2] * np.sin(2 * np.pi * c[1] * t)
    if kind == "chirp_lin":
        dur = n / SR
        return c[3] * np.sin(2 * np.pi * (c[1] * t + (c[2] - c[1]) * t * t / (2 * dur)))
    if kind == "chirp_log":
        dur = n / SR
        k = np.log(c[2] / c[1])
        return c[3] * np.sin(2 * np.pi * c[1] * dur / k * (np.exp(t * k / dur) - 1.0))
    if kind == "am":
        return c[4] * np.sin(2 * np.pi * c[1] * t) * (1.0 + c[3] * np.sin(2 * np.pi * c[2] * t)) / (1.0 + c[3])
    if kind == "uniform":
        r = XorShift32(c[2])
        return np.array([c[1] * (2.0 * r.next() - 1.0) for _ in range(n)])
    if kind == "gauss":
        r = XorShift32(c[2])
        return np.array([c[1] * (r.next() + r.next() + r.next() + r.next() - 2.0) for _ in range(n)])
    if kind == "square":
        i = np.arange(n)
        return np.where(i % c[1] < c[1] // 2, c[2], -c[2])
    if kind == "impulses":
        i = np.arange(n)
        return np.where(i % c[1] == c[2], c[3], 0.0)
    if kind == "dc":
        return np.full(n, float(c[1]))
    raise ValueError(kind)


def make_signal(n, comps, clip):
    x = np.zeros(n, dtype=np.float64)
    for c in comps:
        x = x + component(c, n)
    if clip is not None:
        x = np.clip(x, -clip, clip)
    return x.astype(np.float32)


def essentia_mel(x):
    import essentia.standard as es
    tf = es.TensorflowInputMusiCNN()
    pool = []
    # FrameGenerator == FrameCutter(frameSize=512, hopSize=256) defaults (first frame centred on 0).
    for frame in es.FrameGenerator(x, frameSize=512, hopSize=256):
        pool.append(tf(frame))
    return np.array(pool, dtype=np.float32)


def load_native():
    path = os.environ.get("OXW_NATIVE_LIB") or os.path.join(ROOT, "native", "build-host", "liboxw_native.so")
    if not os.path.exists(path):
        return None
    lib = ctypes.CDLL(path)
    f = ctypes.POINTER(ctypes.c_float)
    lib.oxw_mel.argtypes = [f, ctypes.c_int64, f, ctypes.c_int64]
    lib.oxw_mel.restype = ctypes.c_int64
    lib.oxw_resample_to_16k_mono.argtypes = [f, ctypes.c_int64, ctypes.c_int32, ctypes.c_int32, f, ctypes.c_int64]
    lib.oxw_resample_to_16k_mono.restype = ctypes.c_int64

    def mel(x):
        x = np.ascontiguousarray(x, dtype=np.float32)
        need = lib.oxw_mel(x.ctypes.data_as(f), len(x), None, 0)
        out = np.zeros(need, dtype=np.float32)
        lib.oxw_mel(x.ctypes.data_as(f), len(x), out.ctypes.data_as(f), need)
        return out.reshape(-1, 96)

    def resample(x, channels, rate):
        x = np.ascontiguousarray(x, dtype=np.float32)
        frames = len(x) // channels
        need = lib.oxw_resample_to_16k_mono(x.ctypes.data_as(f), frames, channels, rate, None, 0)
        out = np.zeros(need, dtype=np.float32)
        lib.oxw_resample_to_16k_mono(x.ctypes.data_as(f), frames, channels, rate, out.ctypes.data_as(f), need)
        return out

    return mel, resample


def musicish(seconds, sr, seed=3):
    """Synthetic 'real-ish' music: harmonic notes with decay envelopes, bass, noise hi-hats."""
    rng = np.random.default_rng(seed)
    n = int(seconds * sr)
    t = np.arange(n) / sr
    x = np.zeros(n)
    for k in range(int(seconds * 4)):
        start = int(k * sr / 4)
        f0 = 110.0 * 2 ** (rng.integers(0, 24) / 12)
        seg = t[: n - start]
        env = np.exp(-seg * 3.0)
        note = sum(0.3 / h * np.sin(2 * np.pi * f0 * h * seg) for h in range(1, 8) if f0 * h < sr / 2)
        x[start:] += env * note
        hat = rng.standard_normal(min(800, n - start)) * np.exp(-np.arange(min(800, n - start)) / 150.0) * 0.2
        x[start:start + len(hat)] += hat
    return (x / np.max(np.abs(x)) * 0.8).astype(np.float32)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check-only", action="store_true", help="do not write fixtures")
    a = ap.parse_args()
    native = load_native()
    os.makedirs(OUT, exist_ok=True)
    entries = []
    worst_ess = worst_nat = 0.0
    for idx, (name, n, comps, clip) in enumerate(SIGNALS):
        x = make_signal(n, comps, clip)
        ref = log_mel(x)
        ess = essentia_mel(x)
        d_ess = float(np.max(np.abs(ess - ref))) if ess.shape == ref.shape else float("nan")
        line = f"{name:16s} n={n:6d} frames={ref.shape[0]:4d} range=[{ref.min():.3f},{ref.max():.3f}] " \
               f"|essentia-numpy|={d_ess:.2e}"
        if native:
            d_nat = float(np.max(np.abs(native[0](x) - ref)))
            worst_nat = max(worst_nat, d_nat)
            line += f" |native-numpy|={d_nat:.2e}"
        worst_ess = max(worst_ess, d_ess)
        print(line)
        fname = f"{idx:02d}_{name}.f32"
        if not a.check_only:
            ref.astype("<f4").tofile(os.path.join(OUT, fname))
        x64 = x.astype(np.float64)
        entries.append({
            "name": name, "n": n, "components": comps, "clip": clip, "frames": int(ref.shape[0]), "file": fname,
            "input_sum": float(x64.sum()), "input_sumsq": float((x64 * x64).sum()),
            "essentia_max_abs_diff": d_ess,
        })
    print(f"worst |essentia-numpy| = {worst_ess:.2e}" + (f", worst |native-numpy| = {worst_nat:.2e}" if native else ""))
    if not a.check_only:
        with open(os.path.join(OUT, "fixtures.json"), "w", encoding="utf-8") as fh:
            json.dump({"sample_rate": SR, "bands": 96, "signals": entries}, fh, indent=1)
            fh.write("\n")

    # Real-ish music: front-end vs Essentia directly, and our resampler vs Essentia's Resample.
    import essentia.standard as es
    for secs in (10.0,):
        x = musicish(secs, SR)
        ref, ess = log_mel(x), essentia_mel(x)
        msg = f"music-ish {secs:.0f}s @16k: |essentia-numpy|={np.max(np.abs(ess - ref)):.2e}"
        if native:
            msg += f" |native-essentia|={np.max(np.abs(native[0](x) - ess)):.2e}"
        print(msg)
    if native:
        x44 = musicish(10.0, 44100, seed=5)
        ours = native[1](x44, 1, 44100)
        for q, label in ((1, "SINC_MEDIUM, MonoLoader default"), (0, "SINC_BEST")):
            theirs = es.Resample(inputSampleRate=44100, outputSampleRate=16000, quality=q)(x44)
            m = min(len(ours), len(theirs))
            d = np.abs(log_mel(ours[:m]) - log_mel(theirs[:m]))
            print(f"resample 44.1k->16k vs essentia Resample(quality={q}, {label}): log-mel max|d|={d.max():.2e} "
                  f"(bands<94: {d[:, :94].max():.2e}), mean {d.mean():.2e}")

if __name__ == "__main__":
    main()
