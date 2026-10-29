# oxwald_ml

On-device ML for OxwaldPlayer: the log-mel front-end of the mood models (spec §7.1 steps 1–2, exact
preprocessing in `docs/ml/MODELS.md`) and the factorization machine `ctx(c)` (spec §8.4, see below).

## API

```dart
final fe = MelFrontend.create();              // native (liboxw_native) if loadable, else pure Dart
for (final f in fe.fragments(durationMs)) {   // 3 × 10 s at 25/50/75 % (fewer for short tracks)
  final pcm16k = fe.toMono16k(decodedPcm, sampleRate: 44100, channels: 2);
  final mel = fe.logMel(pcm16k);              // Float32List [frames × 96]
  final effnet = fe.patches(mel, PatchSpec.effnet);   // [n × 128 × 96]
  final musicnn = fe.patches(mel, PatchSpec.musicnn); // [n × 187 × 96]
}
```

- `NativeMelFrontend` — C++ in `native/` (C ABI `native/include/oxw_native.h`), hand-written
  `dart:ffi` bindings in `lib/src/native/` (no ffigen).
- `DartMelFrontend` — pure-Dart implementation of the same algorithms (reference for tests and fallback
  when the library is missing). Both agree to ~1e-6 and match the NumPy reference to < 1e-5.

## Mood embedder (§7.1)

```dart
final embedder = MoodEmbedder(decoder: pcmPort, inference: onnxPort, manifest: ModelManifest.parse(json));
switch (await embedder.embed(path, durationMs)) {
  case EmbedSuccess(:final embedding): db.put(embedding.toBlobs() /* f16 */, embedding.valence, ...);
  case EmbedFailure(:final reason): log(reason);
}
final vectors = embedding.withStyle(projector /* null until fitted */).toVectors(); // reco TrackVectors
final projector = StyleProjector.fitFromBackbones(libraryBackbones); // PCA 1280 → 64, toBytes()/fromBytes()
```

- Ports: `PcmDecoderPort` (MediaCodec on Android) and `InferencePort` (flutter_onnxruntime); tests use fakes.
- Pipeline: 3 × 10 s fragments → 16 kHz mono (repeat-padded to ≥ 1 MusiCNN patch) → log-mel → EffNet and MusiCNN on
  all patches in one batch each → mean embedding per fragment → heads on the fragment means, averaged over fragments.
  A fragment that fails to decode is skipped; if all fail (or inference fails) the result is `EmbedFailure`.
- Binary heads give P(positive class) looked up by class *name* (orders differ). Mood vector layout and the fixed
  normalization: `MoodVector` (65 raw probabilities are stored; the 67-d normalized vector is derived on read).
- Audiobook signals: `voiceScore` = P(voice), `musicality` = max P(party, danceable, electronic, aggressive).
- Real-model check: `tool/gen_embed_fixtures.py` (onnxruntime in `/opt/sdk/mlvenv`) writes `test/fixtures/embed`;
  `test/embed/embed_fixture_test.dart` replays the recorded outputs and must match the Python vectors to 1e-5.

## Context model `ctx(c)` — factorization machine (§8.4)

Probability that the user finishes a track in the current context. Degree-2 FM, rank 16, logistic link, all
pairwise interactions (so "track embedding × context" is learned, plus context × context and track × track),
trained on device once a day on charging from play events: finished = 1, quick skip = 0.

```dart
final model = ContextModel.create();                       // native FM if liboxw_native loads, else DartFm
final trainer = model.newTrainer(balanceClasses: true);    // 20 % deterministic validation split
for (final e in playEvents) {
  trainer.add(ContextFeatures.encode(e.context), trackVector(e.trackId), label: e.finished ? 1 : 0);
}
final report = model.retrain(trainer);  // fresh FM, SGD; report: epoch losses, train/val log-loss and AUC
model.ctxScore(trackVector, contextVector);   // in [0, 1]; 0.5 while untrained
model.trainedOnEvents;                        // reco scales w3 by it (≈ 0 below ~300 events)
store(model.toBytes());  /* … */  ContextModel.fromBytes(bytes);
```

### Feature layout (`FmFeatureLayout`)

| indices | block |
|---|---|
| 0–43 | context vector, `ContextFeatures.encode` layout **v2** (packages/context): one-hots + hour / day-of-year sin, cos |
| 44–75 | track style/mood embedding reduced to 32 dims (dense, supplied by the caller) |
| 76– (optional) | `trackBuckets` one-hot buckets of the hashed track id (splitmix64(id) mod buckets), default 0 = off |

Zeros are dropped, so a sample has ~12 context + 32 track nonzeros (+1 bucket). A context layout change (new
version of `ContextFeatures`) requires retraining — play events store raw context values, so this is just the next
daily retrain. **Input scale matters for plain SGD**: give the track embedding a per-dimension std of ≲ 0.5 (e.g.
PCA components divided by their overall std); `sum x²` per sample should stay ≲ 20.

### Model and training (identical in C++ and Dart)

- `y(x) = w0 + Σ wᵢxᵢ + ½ Σ_f [(Σᵢ v_if xᵢ)² − Σᵢ v_if² xᵢ²]` — O(k·nnz); `p = sigmoid(y)` (stable form).
- Init: `w0 = w = 0`, `V ~ U[−initScale, initScale]` (default 0.05) from splitmix64(seed).
- SGD on the weighted log-loss (constant `lr`, default 0.01; L2 `l2W`, `l2V` default 1e-4, applied lazily to the
  features present in a sample and scaled by its weight, so weight-0 samples are no-ops; `w0` unregularized);
  `epochs` (default 5) passes per call, each over a Fisher–Yates shuffle from splitmix64(hyperparameter seed).
  FTRL was not used: with ≤ 100k events/day and dense embeddings, SGD is simpler and adequate.
- Divergence (non-finite parameters) restores the model and throws `FmDivergedException`.
- Class balancing (`FmTrainer(balanceClasses: true)`) reweights the training split so both classes have equal total
  weight (total preserved); metrics on the training split use the samples' own weights.

### Backends

- `NativeFm` — `oxw_fm_*` in `native/src/fm.cpp` (C ABI in `native/include/oxw_native.h`, handle + caller-owned
  buffers, negative error codes, `OXW_E_DIVERGED = -3`), compiled with `-ffp-contract=off` so all ABIs give the same
  model. Freed by `dispose()` or a `NativeFinalizer`.
- `DartFm` — the reference: same PRNG, shuffle, accumulation and update order. After training with the same seed and
  sample order it matches the native model **bitwise** on the host (tests require < 1e-5).
- Serialized format (`serialize()` / `FactorizationMachine.deserialize`) is shared: 64-byte little-endian header
  `"OXFM"`, version 1, n, k, lr, l2W, l2V, epochs, seed, trainedRows; then `[w0, w[n], V[n][k]]` as f64.
  `ContextModel.toBytes()` prepends a 40-byte `"OXCM"` header (layout, `trainedOnEvents`, initScale).

Host timing, 50k samples × 5 epochs, 45 nnz/row, rank 16: native ≈ 0.4 s, Dart AOT ≈ 0.7 s (JIT ≈ 0.8 s).
Benchmarks: `dart run tool/bench_fm.dart` (from `packages/ml`) or `native/build-host/oxw_fm_bench`.

## Native library

`tool/build_native.sh` builds `liboxw_native.so`:

| target | output |
|---|---|
| host (`--host`) | `native/build-host/liboxw_native.so`, then runs the C++ unit tests via `ctest` |
| Android (`--android [abi…]`, default arm64-v8a armeabi-v7a x86_64) | `app/android/app/src/main/jniLibs/<abi>/liboxw_native.so` (stripped) |

The Android Gradle plugin packages `jniLibs/` automatically; on Android the library is opened as
`DynamicLibrary.open('liboxw_native.so')`. On the host it is looked up in `$OXW_NATIVE_LIB`, then in
`native/build-host/` of the current directory or any parent.

## Tests and coverage

**Build the host library before running tests**, otherwise all native tests are skipped (and coverage
drops):

```
tool/build_native.sh --host
tool/coverage.sh packages/ml
```

Fixtures (`test/fixtures/mel/`): 20 deterministic signals (sines, chirps, noise, clipped, square,
impulses, DC, silence, 1-sample and odd lengths). Only the NumPy reference log-mels are stored (float32);
the signals are regenerated from recipes in `fixtures.json`. Regenerate / cross-check against Essentia:

```
/opt/sdk/mlvenv/bin/python packages/ml/tool/gen_mel_fixtures.py [--check-only]
```

Benchmark (host): `dart run tool/bench_mel.dart` (from `packages/ml`) or `native/build-host/oxw_native_bench`.
