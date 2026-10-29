import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../mel/dart_mel_frontend.dart' show checkPcmArgs, melFrames;
import '../mel/mel_frontend.dart';
import 'native_library.dart';
import 'oxw_native_bindings.dart';

/// [MelFrontend] backed by `liboxw_native` (C++, dart:ffi). Buffers are copied into native memory
/// for each call and freed afterwards; the library itself keeps no per-call state (thread-safe).
final class NativeMelFrontend implements MelFrontend {
  NativeMelFrontend(DynamicLibrary lib) : this.fromBindings(OxwNativeBindings(lib));

  NativeMelFrontend.fromBindings(this.bindings) {
    final v = bindings.abiVersion();
    if (v != OxwNativeBindings.expectedAbiVersion) {
      throw StateError('liboxw_native ABI $v, expected ${OxwNativeBindings.expectedAbiVersion}');
    }
  }

  /// Loads the library from the standard locations (see [nativeLibraryCandidates]); `null` if not found.
  static NativeMelFrontend? tryLoad({String? path, Map<String, String>? environment, String? startDir}) {
    final lib = tryOpenNativeLibrary(nativeLibraryCandidates(path: path, environment: environment, startDir: startDir));
    return lib == null ? null : NativeMelFrontend(lib);
  }

  final OxwNativeBindings bindings;

  @override
  String get backend => 'native';

  @override
  int frameCount(int samples) => _check(bindings.melNumFrames(samples), 'samples');

  @override
  Float32List logMel(Float32List samples) => using((arena) {
    final input = _copyIn(arena, samples);
    final need = _check(bindings.mel(input, samples.length, nullptr, 0), 'samples');
    final out = arena<Float>(need);
    _check(bindings.mel(input, samples.length, out, need), 'samples');
    return Float32List.fromList(out.asTypedList(need));
  });

  @override
  int patchCount(int frames, PatchSpec spec) => _check(bindings.numPatches(frames, spec.frames, spec.hop), 'frames');

  @override
  Float32List patches(Float32List mel, PatchSpec spec) => using((arena) {
    final frames = melFrames(mel);
    final input = _copyIn(arena, mel);
    final need = _check(bindings.patches(input, frames, spec.frames, spec.hop, nullptr, 0), 'mel');
    if (need == 0) return Float32List(0);
    final out = arena<Float>(need);
    _check(bindings.patches(input, frames, spec.frames, spec.hop, out, need), 'mel');
    return Float32List.fromList(out.asTypedList(need));
  });

  @override
  Float32List toMono16k(Float32List interleaved, {required int sampleRate, int channels = 1}) => using((arena) {
    checkPcmArgs(interleaved, sampleRate, channels);
    final frames = interleaved.length ~/ channels;
    final input = _copyIn(arena, interleaved);
    final need = _check(bindings.resampleTo16kMono(input, frames, channels, sampleRate, nullptr, 0), 'pcm');
    if (need == 0) return Float32List(0);
    final out = arena<Float>(need);
    _check(bindings.resampleTo16kMono(input, frames, channels, sampleRate, out, need), 'pcm');
    return Float32List.fromList(out.asTypedList(need));
  });

  @override
  List<AudioFragment> fragments(int durationMs, {int fragmentMs = MelFrontend.fragmentMs}) => using((arena) {
    final out = arena<Int64>(6);
    final n = _check(bindings.fragmentOffsets(durationMs, fragmentMs, out, 3), 'fragmentMs');
    return [for (var k = 0; k < n; k++) AudioFragment(out[2 * k], out[2 * k + 1])];
  });

  static Pointer<Float> _copyIn(Arena arena, Float32List data) {
    // Allocate at least one element so the pointer is never null (the C side rejects null + n > 0).
    final p = arena<Float>(data.isEmpty ? 1 : data.length);
    p.asTypedList(data.length).setAll(0, data);
    return p;
  }

  static int _check(int result, String what) {
    if (result >= 0) return result;
    if (result == OxwError.overflow) throw ArgumentError('liboxw_native: size overflow ($what)');
    throw ArgumentError('liboxw_native: invalid argument ($what), code $result');
  }
}
