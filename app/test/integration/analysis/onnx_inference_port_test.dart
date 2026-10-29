import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:flutter_onnxruntime/src/flutter_onnxruntime_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/analysis/onnx_inference_port.dart';
import 'package:oxwald_ml/oxwald_ml.dart';

ModelSpec spec(String id, String file) => ModelSpec(
  id: id,
  file: file,
  version: '1',
  sha256: 'x',
  input: const TensorSpec('in', [null, 4]),
  outputs: const [
    TensorSpec('out', [null, 2]),
  ],
  kind: OutputKind.regression,
);

class FakeSession implements OrtSessionHandle {
  FakeSession(this.key, this.providers);
  final String key;
  final List<OrtExecutionProvider> providers;
  var closed = false;
  var failClose = false;
  Map<String, Tensor> Function(Map<String, Tensor>, List<String>)? onRun;

  @override
  Future<Map<String, Tensor>> run(Map<String, Tensor> inputs, List<String> outputNames) async =>
      onRun?.call(inputs, outputNames) ??
      {
        for (final n in outputNames) n: Tensor(Float32List(2), [1, 2]),
      };

  @override
  Future<void> close() async {
    closed = true;
    if (failClose) throw StateError('close failed');
  }
}

class FakeBackend implements OrtBackend {
  final created = <FakeSession>[];
  final failFor = <List<OrtExecutionProvider>>[];
  var delay = Duration.zero;
  Object? failAlways;

  /// Provider lists whose session creation never completes (a hung native call).
  final hangFor = <List<OrtExecutionProvider>>[];

  @override
  Future<OrtSessionHandle> createSession(
    String assetKey, {
    required List<OrtExecutionProvider> providers,
    required int intraOpThreads,
  }) async {
    await Future<void>.delayed(delay);
    if (hangFor.any((f) => f.length == providers.length && f.first == providers.first)) {
      await Completer<void>().future;
    }
    if (failAlways != null) throw failAlways!;
    if (failFor.any((f) => f.length == providers.length && f.first == providers.first)) {
      throw StateError('xnnpack unsupported');
    }
    final s = FakeSession(assetKey, providers);
    created.add(s);
    return s;
  }
}

class FakePlatform extends FlutterOnnxruntimePlatform {
  final released = <String>[];
  final created = <List<Object?>>[];
  final data = <String, List<num>>{};
  Map<String, List<Object?>> outputs = {};
  var nextId = 0;
  Object? failRun;

  @override
  Future<Map<String, dynamic>> createOrtValue(String sourceType, dynamic data, List<int> shape) async {
    created.add([sourceType, data, shape]);
    return {'valueId': 'in${nextId++}', 'dataType': 'float32', 'shape': shape};
  }

  @override
  Future<Map<String, List<Object?>>> runInference(
    String sessionId,
    Map<String, OrtValue> inputs, {
    Map<String, dynamic>? runOptions,
  }) async {
    if (failRun != null) throw failRun!;
    return outputs;
  }

  @override
  Future<Map<String, dynamic>> getOrtValueData(String valueId) async => {'data': data[valueId]};

  @override
  Future<void> releaseOrtValue(String valueId) async => released.add(valueId);

  @override
  Future<void> closeSession(String sessionId) async => released.add('session:$sessionId');
}

void main() {
  onnxDiagnosticsTests();
  selfCheckTests();
  group('OnnxInferencePort', () {
    late FakeBackend backend;
    late OnnxInferencePort port;

    setUp(() {
      backend = FakeBackend();
      port = OnnxInferencePort(backend, selfCheck: false);
    });

    test('loads a model from assets/models/<file> once, with XNNPACK then CPU', () async {
      await port.load(spec('effnet', 'discogs-effnet-bsdynamic-1.onnx'));
      await port.load(spec('effnet', 'discogs-effnet-bsdynamic-1.onnx'));
      expect(backend.created, hasLength(1));
      expect(backend.created.single.key, 'assets/models/discogs-effnet-bsdynamic-1.onnx');
      expect(backend.created.single.providers, [OrtExecutionProvider.xnnpack, OrtExecutionProvider.cpu]);
      expect(port.loadedWith['effnet'], [OrtExecutionProvider.xnnpack, OrtExecutionProvider.cpu]);
    });

    test('concurrent loads of one model share a single session', () async {
      backend.delay = const Duration(milliseconds: 5);
      final m = spec('effnet', 'a.onnx');
      await Future.wait([port.load(m), port.load(m)]);
      expect(backend.created, hasLength(1));
    });

    test('falls back to CPU only when the preferred providers fail', () async {
      backend.failFor.add([OrtExecutionProvider.xnnpack, OrtExecutionProvider.cpu]);
      await port.load(spec('m', 'm.onnx'));
      expect(backend.created.single.providers, [OrtExecutionProvider.cpu]);
      expect(port.loadedWith['m'], [OrtExecutionProvider.cpu]);
    });

    test('a CPU-only failure is not retried and can be retried later', () async {
      final cpuOnly = OnnxInferencePort(backend, selfCheck: false, providers: const [OrtExecutionProvider.cpu]);
      backend.failAlways = StateError('bad model');
      await expectLater(cpuOnly.load(spec('m', 'm.onnx')), throwsStateError);
      backend.failAlways = null;
      await cpuOnly.load(spec('m', 'm.onnx'));
      expect(backend.created, hasLength(1));
    });

    test('a failure with the fallback also failing is thrown', () async {
      backend.failAlways = StateError('corrupt');
      await expectLater(port.load(spec('m', 'm.onnx')), throwsStateError);
      expect(backend.created, isEmpty);
    });

    test('run returns exactly the requested outputs', () async {
      final m = spec('m', 'm.onnx');
      await port.load(m);
      backend.created.single.onRun = (inputs, names) {
        expect(inputs.keys, ['in']);
        return {
          'out': Tensor(Float32List.fromList([1, 2]), [1, 2]),
          'extra': Tensor(Float32List(1), [1, 1]),
        };
      };
      final res = await port.run(
        'm',
        {
          'in': Tensor(Float32List(4), [1, 4]),
        },
        outputs: ['out'],
      );
      expect(res.keys, ['out']);
      expect(res['out']!.data, [1, 2]);
    });

    test('run errors: unknown model, missing outputs argument, missing output tensor', () async {
      await expectLater(port.run('nope', {}, outputs: ['out']), throwsStateError);
      await port.load(spec('m', 'm.onnx'));
      await expectLater(port.run('m', {}), throwsArgumentError);
      await expectLater(port.run('m', {}, outputs: const []), throwsArgumentError);
      backend.created.single.onRun = (_, _) => {};
      await expectLater(port.run('m', {}, outputs: ['out']), throwsStateError);
    });

    test('close releases every session, ignoring failures, and allows reloading', () async {
      await port.load(spec('a', 'a.onnx'));
      await port.load(spec('b', 'b.onnx'));
      backend.created.first.failClose = true;
      await port.close();
      expect(backend.created.every((s) => s.closed), isTrue);
      expect(port.loadedWith, isEmpty);
      await expectLater(port.run('a', {}, outputs: ['out']), throwsStateError);
      await port.load(spec('a', 'a.onnx'));
      expect(backend.created, hasLength(3));
    });
  });

  test('pluginProviders maps the execution providers', () {
    expect(pluginProviders(OrtExecutionProvider.values), [OrtProvider.XNNPACK, OrtProvider.NNAPI, OrtProvider.CPU]);
  });

  test('tensorFromFlat converts numbers and validates the shape', () {
    final t = tensorFromFlat([1, 2.5, 3, 4], [2, 2]);
    expect(t.data, [1, 2.5, 3, 4]);
    expect(t.shape, [2, 2]);
    expect(() => tensorFromFlat([1, 2, 3], [2, 2]), throwsArgumentError);
  });

  group('FlutterOrtBackend', () {
    late FakePlatform platform;
    late FlutterOnnxruntimePlatform original;
    OrtSessionOptions? seenOptions;
    String? seenKey;

    setUp(() {
      original = FlutterOnnxruntimePlatform.instance;
      platform = FakePlatform();
      FlutterOnnxruntimePlatform.instance = platform;
      seenOptions = null;
    });
    tearDown(() => FlutterOnnxruntimePlatform.instance = original);

    FlutterOrtBackend backend() => FlutterOrtBackend(
      factory: (key, options) async {
        seenKey = key;
        seenOptions = options;
        return OrtSession.fromMap({
          'sessionId': 's1',
          'inputNames': ['in'],
          'outputNames': ['out'],
        });
      },
    );

    test('creates sessions with the thread and provider options', () async {
      await backend().createSession(
        'assets/models/x.onnx',
        providers: const [OrtExecutionProvider.xnnpack, OrtExecutionProvider.cpu],
        intraOpThreads: 2,
      );
      expect(seenKey, 'assets/models/x.onnx');
      expect(seenOptions!.toMap(), {
        'intraOpNumThreads': 2,
        'interOpNumThreads': 1,
        'providers': ['XNNPACK', 'CPU'],
      });
    });

    test('run feeds float32 tensors, reads the requested outputs and releases every native value', () async {
      final session = await backend().createSession(
        'k',
        providers: const [OrtExecutionProvider.cpu],
        intraOpThreads: 1,
      );
      platform.outputs = {
        'out': [
          'o1',
          'float32',
          [1, 2],
        ],
        'activations': [
          'o2',
          'float32',
          [1, 3],
        ],
      };
      platform.data['o1'] = [0.25, 0.75];
      final res = await session.run(
        {
          'in': Tensor(Float32List.fromList([1, 2, 3, 4]), [1, 4]),
        },
        ['out', 'missing'],
      );
      expect(res.keys, ['out']);
      expect(res['out']!.shape, [1, 2]);
      expect(res['out']!.data, [0.25, 0.75]);
      expect(platform.created.single[0], 'float32');
      expect(platform.created.single[2], [1, 4]);
      expect(platform.released, unorderedEquals(['in0', 'o1', 'o2']));
    });

    test('inputs are released when inference fails; close closes the session', () async {
      final session = await backend().createSession(
        'k',
        providers: const [OrtExecutionProvider.cpu],
        intraOpThreads: 1,
      );
      platform.failRun = StateError('ort error');
      await expectLater(
        session.run(
          {
            'in': Tensor(Float32List(4), [1, 4]),
          },
          ['out'],
        ),
        throwsStateError,
      );
      expect(platform.released, ['in0']);
      await session.close();
      expect(platform.released.last, 'session:s1');
    });
  });
}

void onnxDiagnosticsTests() {
  group('OnnxInferencePort diagnostics', () {
    late FakeBackend backend;

    setUp(() => backend = FakeBackend());

    test('remembers why XNNPACK was rejected and describes the providers for the log', () async {
      final port = OnnxInferencePort(backend, selfCheck: false);
      backend.failFor.add([OrtExecutionProvider.xnnpack, OrtExecutionProvider.cpu]);
      await port.load(spec('effnet', 'e.onnx'));
      expect(port.fallbackReasons['effnet'], contains('xnnpack unsupported'));
      expect(port.describeProviders(), allOf(contains('cpu×1'), contains('fell back to CPU: 1'), contains('effnet')));

      backend.failFor.clear();
      await port.load(spec('musicnn', 'm.onnx'));
      expect(port.describeProviders(), contains('xnnpack+cpu×1'));
      await port.close();
      expect(port.fallbackReasons, isEmpty);
      expect(port.describeProviders(), 'no models');
    });

    test('reports every model load and its time through onEvent', () async {
      final events = <String>[];
      final port = OnnxInferencePort(backend, selfCheck: false, onEvent: events.add);
      await port.load(spec('effnet', 'e.onnx'));
      expect(events.first, contains('loading effnet'));
      expect(events.last, allOf(contains('effnet ready in'), contains('xnnpack+cpu')));
    });

    test('a session creation that never returns times out and falls back to CPU', () async {
      final events = <String>[];
      final port = OnnxInferencePort(
        backend,
        selfCheck: false,
        sessionTimeout: const Duration(milliseconds: 30),
        onEvent: events.add,
      );
      backend.hangFor.add([OrtExecutionProvider.xnnpack, OrtExecutionProvider.cpu]);
      await port.load(spec('m', 'm.onnx'));
      expect(port.loadedWith['m'], [OrtExecutionProvider.cpu]);
      expect(port.fallbackReasons['m'], contains('TimeoutException'));
      expect(events.any((e) => e.contains('retrying on CPU')), isTrue);
    });

    test('a CPU session that hangs fails the load instead of blocking forever', () async {
      final port = OnnxInferencePort(backend, selfCheck: false, sessionTimeout: const Duration(milliseconds: 30));
      backend.hangFor.add([OrtExecutionProvider.xnnpack, OrtExecutionProvider.cpu]);
      backend.hangFor.add([OrtExecutionProvider.cpu]);
      await expectLater(port.load(spec('m', 'm.onnx')), throwsA(isA<TimeoutException>()));
    });
  });
}

ModelSpec _backboneSpec() => const ModelSpec(
  id: 'musicnn',
  file: 'msd-musicnn-1.onnx',
  version: '1',
  sha256: 'x',
  input: TensorSpec('melspectrogram', [null, 3, 2]),
  outputs: [
    TensorSpec('embeddings', [null, 4]),
  ],
  kind: OutputKind.backbone,
  embeddingOutput: 'embeddings',
);

/// Echo-like model: each output row = sum of its input row repeated 4 times (+ [bias] for accelerated sessions).
Map<String, Tensor> Function(Map<String, Tensor>, List<String>) _echo({double bias = 0, bool collapse = false}) =>
    (inputs, names) {
      final t = inputs.values.first;
      final rows = collapse ? 1 : t.rows;
      final out = Float32List(rows * 4);
      for (var r = 0; r < rows; r++) {
        final s = t.row(r).fold<double>(0, (a, v) => a + v);
        out.fillRange(r * 4, r * 4 + 4, s + bias);
      }
      return {
        for (final n in names) n: Tensor(out, [rows, 4]),
      };
    };

class _CheckBackend extends FakeBackend {
  _CheckBackend({this.fastBias = 0, this.collapse = false, this.fastThrows = false});
  final double fastBias;
  final bool collapse;
  final bool fastThrows;

  @override
  Future<OrtSessionHandle> createSession(
    String assetKey, {
    required List<OrtExecutionProvider> providers,
    required int intraOpThreads,
  }) async {
    final s = await super.createSession(assetKey, providers: providers, intraOpThreads: intraOpThreads) as FakeSession;
    final cpu = providers.length == 1 && providers.first == OrtExecutionProvider.cpu;
    if (cpu) {
      s.onRun = _echo();
    } else if (fastThrows) {
      s.onRun = (_, _) => throw StateError('xnnpack run failed');
    } else {
      s.onRun = _echo(bias: fastBias, collapse: collapse);
    }
    return s;
  }
}

void selfCheckTests() {
  group('OnnxInferencePort self-check', () {
    test('a provider that agrees with CPU is kept; the temporary CPU session is closed', () async {
      final backend = _CheckBackend();
      final events = <String>[];
      final port = OnnxInferencePort(backend, onEvent: events.add);
      await port.load(_backboneSpec());
      expect(port.loadedWith['musicnn'], [OrtExecutionProvider.xnnpack, OrtExecutionProvider.cpu]);
      expect(port.fallbackReasons, isEmpty);
      expect(backend.created, hasLength(2));
      expect(backend.created.last.closed, isTrue);
      expect(events.last, contains('ready in'));
    });

    test('a collapsed batch (XNNPACK MusiCNN on device) switches the model to CPU', () async {
      final backend = _CheckBackend(collapse: true);
      final events = <String>[];
      final port = OnnxInferencePort(backend, onEvent: events.add);
      await port.load(_backboneSpec());
      expect(port.loadedWith['musicnn'], [OrtExecutionProvider.cpu]);
      expect(port.fallbackReasons['musicnn'], contains('for a batch of 2'));
      expect(backend.created.first.closed, isTrue);
      expect(events.any((e) => e.contains('failed the self-check')), isTrue);
      final out = await port.run(
        'musicnn',
        {
          'melspectrogram': Tensor(Float32List(12)..fillRange(0, 12, 1), [2, 3, 2]),
        },
        outputs: ['embeddings'],
      );
      expect(out['embeddings']!.shape, [2, 4]);
    });

    test('numeric deviation from CPU switches to CPU; small deviations are tolerated', () async {
      final far = OnnxInferencePort(_CheckBackend(fastBias: 1));
      await far.load(_backboneSpec());
      expect(far.loadedWith['musicnn'], [OrtExecutionProvider.cpu]);
      expect(far.fallbackReasons['musicnn'], contains('vs CPU'));

      final near = OnnxInferencePort(_CheckBackend(fastBias: 1e-4));
      await near.load(_backboneSpec());
      expect(near.loadedWith['musicnn'], [OrtExecutionProvider.xnnpack, OrtExecutionProvider.cpu]);
    });

    test('a provider that throws while running the check is replaced by CPU', () async {
      final port = OnnxInferencePort(_CheckBackend(fastThrows: true));
      await port.load(_backboneSpec());
      expect(port.loadedWith['musicnn'], [OrtExecutionProvider.cpu]);
      expect(port.fallbackReasons['musicnn'], contains('error'));
    });

    test('no check for CPU-only ports or inputs with dynamic inner dimensions', () async {
      final backend = _CheckBackend(collapse: true);
      final cpuOnly = OnnxInferencePort(backend, providers: const [OrtExecutionProvider.cpu]);
      await cpuOnly.load(_backboneSpec());
      expect(backend.created, hasLength(1));

      final dyn = OnnxInferencePort(_CheckBackend(collapse: true));
      await dyn.load(
        const ModelSpec(
          id: 'd',
          file: 'd.onnx',
          version: '1',
          sha256: 'x',
          input: TensorSpec('in', [null, null]),
          outputs: [
            TensorSpec('out', [null, 4]),
          ],
          kind: OutputKind.backbone,
        ),
      );
      expect(dyn.loadedWith['d'], [OrtExecutionProvider.xnnpack, OrtExecutionProvider.cpu]);
    });
  });
}
