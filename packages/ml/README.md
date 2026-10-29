# oxwald_ml

On-device ML for OxwaldPlayer. Currently: the log-mel front-end of the mood models
(spec §7.1 steps 1–2, exact preprocessing in `docs/ml/MODELS.md`).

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
