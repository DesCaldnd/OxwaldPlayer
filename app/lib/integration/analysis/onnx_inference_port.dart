import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:oxwald_ml/oxwald_ml.dart';

import 'paths.dart';

/// Execution providers the app asks for. ONNX Runtime falls back to the next one in the list when a provider
/// is not available; [cpu] is always the last resort.
enum OrtExecutionProvider { xnnpack, nnapi, cpu }

/// One loaded model session (thin layer over the plugin, replaced by fakes in tests).
abstract interface class OrtSessionHandle {
  /// Runs the session; returns exactly the tensors named in [outputNames].
  Future<Map<String, Tensor>> run(Map<String, Tensor> inputs, List<String> outputNames);

  Future<void> close();
}

/// Creates sessions from model assets (replaced by fakes in tests).
abstract interface class OrtBackend {
  Future<OrtSessionHandle> createSession(
    String assetKey, {
    required List<OrtExecutionProvider> providers,
    required int intraOpThreads,
  });
}

/// [InferencePort] over an [OrtBackend]: one session per manifest model, loaded from `assets/models/<file>`.
///
/// Providers: XNNPACK first (fast fp32 conv/matmul on ARM), then CPU. If session creation fails with the preferred
/// list, the model is loaded again with [OrtExecutionProvider.cpu] only, so a device whose accelerator misbehaves
/// still analyses (slower). NNAPI is not in the default list: it re-partitions the dynamic-batch EffNet graph and
/// is known to be slower and less stable than XNNPACK for these models; pass it explicitly to experiment.
class OnnxInferencePort implements InferencePort {
  OnnxInferencePort(
    this._backend, {
    this.assetDir = kModelsAssetDir,
    this.providers = const [OrtExecutionProvider.xnnpack, OrtExecutionProvider.cpu],
    this.intraOpThreads = 2,
    this.sessionTimeout = const Duration(seconds: 90),
    this.onEvent,
    this.selfCheck = true,
    this.selfCheckTolerance = 2e-2,
  });

  /// Compare every model loaded on an accelerated provider with CPU on a test batch (see [_selfCheck]).
  final bool selfCheck;

  /// Allowed relative deviation from CPU (fp16 weights + XNNPACK kernels differ slightly).
  final double selfCheckTolerance;

  /// Longest a single session creation (asset extraction + provider setup) may take before it counts as failed
  /// (XNNPACK then falls back to CPU). A hung native call would otherwise stall the whole analysis silently.
  final Duration sessionTimeout;

  /// Progress of model loading for the analysis log («loading effnet», «effnet ready in 840 ms»).
  void Function(String message)? onEvent;

  final OrtBackend _backend;
  final String assetDir;
  final List<OrtExecutionProvider> providers;

  /// Threads per session: docs/ml/MODELS.md recommends 1–2 for background analysis.
  final int intraOpThreads;

  final _sessions = <String, OrtSessionHandle>{};
  final _loading = <String, Future<void>>{};

  /// Providers a model was finally loaded with (`[cpu]` after a fallback).
  final loadedWith = <String, List<OrtExecutionProvider>>{};

  /// Why the preferred providers were rejected, per model id (only for models that fell back to CPU). Without this a
  /// device whose XNNPACK fails would silently run everything on the slower path.
  final fallbackReasons = <String, String>{};

  @override
  Future<void> load(ModelSpec model) {
    if (_sessions.containsKey(model.id)) return Future.value();
    return _loading[model.id] ??= _load(model).whenComplete(() {
      _loading.remove(model.id); // statement body: the removed future must not be returned (it would deadlock)
    });
  }

  /// One line for the analysis log: providers in use (`xnnpack×11`) and the reasons of every CPU fallback.
  String describeProviders() {
    final counts = <String, int>{};
    for (final used in loadedWith.values) {
      final key = used.map((p) => p.name).join('+');
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final line = counts.isEmpty ? 'no models' : counts.entries.map((e) => '${e.key}×${e.value}').join(', ');
    if (fallbackReasons.isEmpty) return line;
    final first = fallbackReasons.entries.first;
    return '$line; fell back to CPU: ${fallbackReasons.length} (${first.key}: ${first.value})';
  }

  Future<void> _load(ModelSpec model) async {
    final key = '$assetDir${model.file}';
    var used = providers;
    OrtSessionHandle session;
    final watch = Stopwatch()..start();
    onEvent?.call('loading ${model.id} (${model.file}) with ${used.map((p) => p.name).join('+')}');
    Future<OrtSessionHandle> create() => _backend
        .createSession(key, providers: used, intraOpThreads: intraOpThreads)
        .timeout(
          sessionTimeout,
          onTimeout: () => throw TimeoutException('${model.id} session creation', sessionTimeout),
        );
    try {
      session = await create();
    } catch (e) {
      if (used.length == 1 && used.first == OrtExecutionProvider.cpu) rethrow;
      fallbackReasons[model.id] = '$e';
      used = const [OrtExecutionProvider.cpu];
      onEvent?.call(
        '${model.id}: preferred providers failed after ${watch.elapsedMilliseconds} ms ($e), retrying on CPU',
      );
      session = await create();
    }
    if (selfCheck && !(used.length == 1 && used.first == OrtExecutionProvider.cpu)) {
      final problem = await _selfCheck(model, session, key);
      if (problem != null) {
        fallbackReasons[model.id] = 'self-check: $problem';
        onEvent?.call('${model.id}: ${used.map((p) => p.name).join('+')} failed the self-check ($problem), using CPU');
        try {
          await session.close();
        } catch (_) {
          // best effort
        }
        used = const [OrtExecutionProvider.cpu];
        session = await create();
      }
    }
    onEvent?.call('${model.id} ready in ${watch.elapsedMilliseconds} ms (${used.map((p) => p.name).join('+')})');
    _sessions[model.id] = session;
    loadedWith[model.id] = used;
  }

  /// Runs a deterministic batch of 2 rows through [session] and through a temporary CPU session and compares them.
  /// Accelerated providers (XNNPACK) have been seen on devices to return the wrong batch size for dynamic-batch
  /// graphs (MusiCNN returned [1, 200] for 15 patches); a silent numeric deviation would be worse, so both shape and
  /// values are checked. Returns a description of the problem, or null when the session agrees with CPU.
  Future<String?> _selfCheck(ModelSpec model, OrtSessionHandle session, String key) async {
    final spec = model.input;
    if (spec.shape.isEmpty || spec.shape.skip(1).any((d) => d == null)) return null; // unknown row shape
    final rowLen = spec.rowLength;
    final data = Float32List(2 * rowLen);
    for (var i = 0; i < data.length; i++) {
      data[i] = (0.5 + 0.5 * math.sin(i * 0.37 + (i ~/ rowLen) * 1.3)).toDouble();
    }
    final input = {
      spec.name: Tensor(data, [2, ...spec.shape.skip(1).cast<int>()]),
    };
    final outName = model.embeddingOutput ?? model.output;
    OrtSessionHandle? cpu;
    try {
      final fast = (await session.run(input, [outName]).timeout(sessionTimeout))[outName];
      if (fast == null) return 'no "$outName" output';
      if (fast.rows != 2) return '$outName has shape ${fast.shape} for a batch of 2';
      cpu = await _backend
          .createSession(key, providers: const [OrtExecutionProvider.cpu], intraOpThreads: intraOpThreads)
          .timeout(sessionTimeout);
      final ref = (await cpu.run(input, [outName]).timeout(sessionTimeout))[outName];
      if (ref == null || ref.data.length != fast.data.length) return 'CPU reference has a different shape';
      var maxDiff = 0.0, maxAbs = 0.0;
      for (var i = 0; i < ref.data.length; i++) {
        maxDiff = math.max(maxDiff, (ref.data[i] - fast.data[i]).abs());
        maxAbs = math.max(maxAbs, ref.data[i].abs());
      }
      if (maxDiff > selfCheckTolerance * (1 + maxAbs)) {
        return 'max |Δ| ${maxDiff.toStringAsFixed(4)} vs CPU';
      }
      return null;
    } catch (e) {
      return 'error $e';
    } finally {
      try {
        await cpu?.close();
      } catch (_) {
        // best effort
      }
    }
  }

  @override
  Future<Map<String, Tensor>> run(String modelId, Map<String, Tensor> inputs, {List<String>? outputs}) async {
    final session = _sessions[modelId];
    if (session == null) throw StateError('model "$modelId" is not loaded');
    final names = outputs;
    if (names == null || names.isEmpty) {
      throw ArgumentError('OnnxInferencePort.run needs explicit outputs (the plugin does not list them)');
    }
    final res = await session.run(inputs, names);
    for (final n in names) {
      if (!res.containsKey(n)) throw StateError('$modelId did not return "$n" (got ${res.keys.toList()})');
    }
    return {for (final n in names) n: res[n]!};
  }

  @override
  Future<void> close() async {
    final all = _sessions.values.toList();
    _sessions.clear();
    loadedWith.clear();
    fallbackReasons.clear();
    for (final s in all) {
      try {
        await s.close();
      } catch (_) {
        // closing is best effort
      }
    }
  }
}

/// Plugin names of [providers] (`XNNPACK`, `NNAPI`, `CPU`).
List<OrtProvider> pluginProviders(List<OrtExecutionProvider> providers) => [
  for (final p in providers)
    switch (p) {
      OrtExecutionProvider.xnnpack => OrtProvider.XNNPACK,
      OrtExecutionProvider.nnapi => OrtProvider.NNAPI,
      OrtExecutionProvider.cpu => OrtProvider.CPU,
    },
];

/// Float32 [Tensor] from a flat list returned by the plugin (`asFlattenedList`); validates the element count.
Tensor tensorFromFlat(List<dynamic> flat, List<int> shape) {
  final data = Float32List(flat.length);
  for (var i = 0; i < flat.length; i++) {
    data[i] = (flat[i] as num).toDouble();
  }
  return Tensor(data, shape);
}

/// Creates the plugin session from an asset; injectable for tests.
typedef OrtSessionFactory = Future<OrtSession> Function(String assetKey, OrtSessionOptions options);

Future<OrtSession> _createFromAsset(String assetKey, OrtSessionOptions options) =>
    OnnxRuntime().createSessionFromAsset(assetKey, options: options);

/// [OrtBackend] over `flutter_onnxruntime` (ONNX Runtime Android 1.28, CPU / XNNPACK / NNAPI EPs). The only class of
/// the analysis stack that touches the plugin.
class FlutterOrtBackend implements OrtBackend {
  FlutterOrtBackend({OrtSessionFactory? factory}) : _factory = factory ?? _createFromAsset;

  final OrtSessionFactory _factory;

  @override
  Future<OrtSessionHandle> createSession(
    String assetKey, {
    required List<OrtExecutionProvider> providers,
    required int intraOpThreads,
  }) async {
    final session = await _factory(
      assetKey,
      OrtSessionOptions(intraOpNumThreads: intraOpThreads, interOpNumThreads: 1, providers: pluginProviders(providers)),
    );
    return _FlutterOrtSession(session);
  }
}

class _FlutterOrtSession implements OrtSessionHandle {
  _FlutterOrtSession(this._session);

  final OrtSession _session;

  @override
  Future<Map<String, Tensor>> run(Map<String, Tensor> inputs, List<String> outputNames) async {
    final values = <OrtValue>[];
    Map<String, OrtValue>? outs;
    try {
      final named = <String, OrtValue>{};
      for (final e in inputs.entries) {
        final v = await OrtValue.fromList(e.value.data, e.value.shape);
        values.add(v);
        named[e.key] = v;
      }
      outs = await _session.run(named);
      final res = <String, Tensor>{};
      for (final n in outputNames) {
        final v = outs[n];
        if (v == null) continue;
        res[n] = tensorFromFlat(await v.asFlattenedList(), v.shape);
      }
      return res;
    } finally {
      // Native tensors are not garbage collected: always release inputs and all outputs.
      for (final v in [...values, ...?outs?.values]) {
        try {
          await v.dispose();
        } catch (_) {}
      }
    }
  }

  @override
  Future<void> close() => _session.close();
}
