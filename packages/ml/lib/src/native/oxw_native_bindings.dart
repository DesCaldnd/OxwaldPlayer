// Hand-written dart:ffi bindings for native/include/oxw_native.h (no ffigen).
import 'dart:ffi';

/// Error codes of `liboxw_native` (always negative).
abstract final class OxwError {
  static const int invalidArg = -1;
  static const int overflow = -2;

  /// FM training produced non-finite parameters (model restored).
  static const int diverged = -3;
}

/// Raw C ABI of `liboxw_native`. Sizes are element counts; every "fill" function returns the number
/// of elements it needs and writes only when the given capacity is sufficient.
final class OxwNativeBindings {
  OxwNativeBindings(DynamicLibrary lib)
    : abiVersion = lib.lookupFunction<Int32 Function(), int Function()>('oxw_abi_version'),
      melNumFrames = lib.lookupFunction<Int64 Function(Int64), int Function(int)>('oxw_mel_num_frames'),
      mel = lib
          .lookupFunction<
            Int64 Function(Pointer<Float>, Int64, Pointer<Float>, Int64),
            int Function(Pointer<Float>, int, Pointer<Float>, int)
          >('oxw_mel'),
      numPatches = lib.lookupFunction<Int64 Function(Int64, Int32, Int32), int Function(int, int, int)>(
        'oxw_num_patches',
      ),
      patches = lib
          .lookupFunction<
            Int64 Function(Pointer<Float>, Int64, Int32, Int32, Pointer<Float>, Int64),
            int Function(Pointer<Float>, int, int, int, Pointer<Float>, int)
          >('oxw_patches'),
      resampleNumOut = lib.lookupFunction<Int64 Function(Int64, Int32), int Function(int, int)>('oxw_resample_num_out'),
      resampleTo16kMono = lib
          .lookupFunction<
            Int64 Function(Pointer<Float>, Int64, Int32, Int32, Pointer<Float>, Int64),
            int Function(Pointer<Float>, int, int, int, Pointer<Float>, int)
          >('oxw_resample_to_16k_mono'),
      fragmentOffsets = lib
          .lookupFunction<
            Int32 Function(Int64, Int64, Pointer<Int64>, Int32),
            int Function(int, int, Pointer<Int64>, int)
          >('oxw_fragment_offsets');

  /// ABI version this binding was written for (`OXW_ABI_VERSION`).
  static const int expectedAbiVersion = 1;

  final int Function() abiVersion;
  final int Function(int nSamples) melNumFrames;
  final int Function(Pointer<Float> samples, int n, Pointer<Float> out, int capacity) mel;
  final int Function(int nFrames, int patchFrames, int hopFrames) numPatches;
  final int Function(Pointer<Float> mel, int nFrames, int patchFrames, int hopFrames, Pointer<Float> out, int capacity)
  patches;
  final int Function(int nFrames, int inRate) resampleNumOut;
  final int Function(Pointer<Float> pcm, int nFrames, int channels, int inRate, Pointer<Float> out, int capacity)
  resampleTo16kMono;
  final int Function(int durationMs, int fragmentMs, Pointer<Int64> outPairs, int capacityPairs) fragmentOffsets;
}
