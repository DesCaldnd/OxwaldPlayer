import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../native/native_library.dart';
import '../native/oxw_native_bindings.dart';
import 'factorization_machine.dart';
import 'fm_bindings.dart';

/// [FactorizationMachine] backed by `oxw_fm_*` of `liboxw_native` (C++, dart:ffi). Batches are copied into
/// native memory per call. The handle is freed by [dispose] or, failing that, by a native finalizer.
final class NativeFm implements FactorizationMachine, Finalizable {
  NativeFm._(this.bindings, this._ptr) {
    _finalizer(bindings).attach(this, _ptr.cast(), detach: this);
  }

  /// New model (see [FactorizationMachine.create]); throws [ArgumentError] for invalid dimensions.
  factory NativeFm(FmNativeBindings bindings, int nFeatures, {int rank = 16, double initScale = 0.05, int seed = 0}) {
    FmFormat.checkShape(nFeatures, rank, initScale);
    return NativeFm._(bindings, bindings.create(nFeatures, rank, initScale, seed));
  }

  /// Model from serialized bytes; throws [FormatException] when the library rejects them.
  factory NativeFm.deserialize(FmNativeBindings bindings, Uint8List bytes) {
    final ptr = using((arena) {
      final data = arena<Uint8>(bytes.isEmpty ? 1 : bytes.length);
      data.asTypedList(bytes.length).setAll(0, bytes);
      return bindings.deserialize(data, bytes.length);
    });
    if (ptr == nullptr) throw const FormatException('FM model: rejected by liboxw_native');
    return NativeFm._(bindings, ptr);
  }

  /// Bindings from the standard library locations ([nativeLibraryCandidates]); `null` when the library is missing
  /// or predates the FM API. Cached after the first successful default lookup.
  static FmNativeBindings? tryLoadBindings({String? path, Map<String, String>? environment, String? startDir}) {
    final useCache = path == null && environment == null && startDir == null;
    if (useCache && _cached != null) return _cached;
    final lib = tryOpenNativeLibrary(nativeLibraryCandidates(path: path, environment: environment, startDir: startDir));
    if (lib == null) return null;
    final FmNativeBindings b;
    try {
      b = FmNativeBindings(lib);
    } on ArgumentError {
      return null; // old library without oxw_fm_*
    }
    if (useCache) _cached = b;
    return b;
  }

  static FmNativeBindings? _cached;

  /// Native model, or `null` when the library is unavailable.
  static NativeFm? tryCreate(int nFeatures, {int rank = 16, double initScale = 0.05, int seed = 0}) {
    final b = tryLoadBindings();
    return b == null ? null : NativeFm(b, nFeatures, rank: rank, initScale: initScale, seed: seed);
  }

  /// Native model from bytes, or `null` when the library is unavailable (throws [FormatException] if malformed).
  static NativeFm? tryDeserialize(Uint8List bytes) {
    final b = tryLoadBindings();
    return b == null ? null : NativeFm.deserialize(b, bytes);
  }

  static final Map<FmNativeBindings, NativeFinalizer> _finalizers = {};

  static NativeFinalizer _finalizer(FmNativeBindings b) =>
      _finalizers.putIfAbsent(b, () => NativeFinalizer(b.freePtr.cast()));

  final FmNativeBindings bindings;
  Pointer<OxwFm> _ptr;

  Pointer<OxwFm> get _handle {
    if (_ptr == nullptr) throw StateError('NativeFm used after dispose()');
    return _ptr;
  }

  @override
  String get backend => 'native';

  @override
  int get nFeatures => bindings.nFeatures(_handle);

  @override
  int get rank => bindings.rank(_handle);

  @override
  int get trainedRows => bindings.trainedRows(_handle);

  @override
  FmHyperParams get hyperParams => using((arena) {
    final lr = arena<Double>(), l2W = arena<Double>(), l2V = arena<Double>();
    final epochs = arena<Int32>();
    final seed = arena<Uint64>();
    bindings.getHyperparams(_handle, lr, l2W, l2V, epochs, seed);
    return FmHyperParams(
      learningRate: lr.value,
      l2W: l2W.value,
      l2V: l2V.value,
      epochs: epochs.value,
      seed: seed.value,
    );
  });

  @override
  set hyperParams(FmHyperParams h) {
    h.validate();
    _check(bindings.setHyperparams(_handle, h.learningRate, h.l2W, h.l2V, h.epochs, h.seed), 'hyperParams');
  }

  @override
  List<double> train(FmBatch batch) => using((arena) {
    final c = _CsrIn(arena, batch, withLabels: true);
    final epochs = hyperParams.epochs;
    final losses = arena<Double>(epochs == 0 ? 1 : epochs);
    final rc = bindings.train(
      _handle,
      batch.length,
      c.rowPtr,
      c.indices,
      c.values,
      c.labels,
      c.weights,
      losses,
      epochs,
    );
    if (rc == OxwError.diverged) throw const FmDivergedException();
    _check(rc, 'batch');
    return List<double>.of(losses.asTypedList(epochs));
  });

  @override
  Float64List predict(FmBatch batch) => using((arena) {
    final c = _CsrIn(arena, batch, withLabels: false);
    final out = arena<Double>(batch.isEmpty ? 1 : batch.length);
    _check(bindings.predict(_handle, batch.length, c.rowPtr, c.indices, c.values, out, batch.length), 'batch');
    return Float64List.fromList(out.asTypedList(batch.length));
  });

  @override
  double logit(FmRow row) => using((arena) {
    final idx = arena<Int32>(row.length + 1), val = arena<Float>(row.length + 1);
    idx.asTypedList(row.length).setAll(0, row.indices);
    val.asTypedList(row.length).setAll(0, row.values);
    final out = arena<Double>();
    _check(bindings.logit(_handle, row.length, idx, val, out), 'row');
    return out.value;
  });

  @override
  double predictRow(FmRow row) => fmSigmoid(logit(row));

  @override
  Float64List get params => using((arena) {
    final n = bindings.numParams(_handle);
    final out = arena<Double>(n);
    bindings.getParams(_handle, out, n);
    return Float64List.fromList(out.asTypedList(n));
  });

  @override
  set params(Float64List value) => using((arena) {
    final p = arena<Double>(value.isEmpty ? 1 : value.length);
    p.asTypedList(value.length).setAll(0, value);
    _check(bindings.setParams(_handle, p, value.length), 'params');
  });

  @override
  Uint8List serialize() => using((arena) {
    final need = bindings.serialize(_handle, nullptr, 0);
    final out = arena<Uint8>(need);
    bindings.serialize(_handle, out, need);
    return Uint8List.fromList(out.asTypedList(need));
  });

  @override
  void dispose() {
    if (_ptr == nullptr) return;
    _finalizer(bindings).detach(this);
    bindings.free(_ptr);
    _ptr = nullptr;
  }

  static void _check(int rc, String what) {
    if (rc < 0) throw ArgumentError('liboxw_native: invalid $what (code $rc)');
  }
}

/// A batch copied into native memory (allocations of at least one element so pointers are never null).
final class _CsrIn {
  _CsrIn(Arena arena, FmBatch b, {required bool withLabels})
    : rowPtr = arena<Int64>(b.rowPtr.length),
      indices = arena<Int32>(b.indices.isEmpty ? 1 : b.indices.length),
      values = arena<Float>(b.values.isEmpty ? 1 : b.values.length),
      labels = withLabels ? arena<Float>(b.isEmpty ? 1 : b.length) : nullptr,
      weights = withLabels ? arena<Float>(b.isEmpty ? 1 : b.length) : nullptr {
    rowPtr.asTypedList(b.rowPtr.length).setAll(0, b.rowPtr);
    indices.asTypedList(b.indices.length).setAll(0, b.indices);
    values.asTypedList(b.values.length).setAll(0, b.values);
    if (withLabels) {
      labels.asTypedList(b.length).setAll(0, b.labels);
      weights.asTypedList(b.length).setAll(0, b.weights);
    }
  }

  final Pointer<Int64> rowPtr;
  final Pointer<Int32> indices;
  final Pointer<Float> values;
  final Pointer<Float> labels;
  final Pointer<Float> weights;
}
