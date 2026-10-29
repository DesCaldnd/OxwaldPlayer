import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:oxwald_ml/src/fm/dart_fm.dart' show SplitMix64;
import 'package:test/test.dart';

import 'fm_synth.dart';

/// Build it with `tool/build_native.sh --host`.
final FmNativeBindings? nativeFm = NativeFm.tryLoadBindings();
final String? skipNative = nativeFm == null ? 'liboxw_native not built (run tool/build_native.sh --host)' : null;

typedef Factory = FactorizationMachine Function(int n, {int rank, double initScale, int seed});

final Map<String, Factory> backends = {
  'dart': (n, {rank = 16, initScale = 0.05, seed = 0}) => DartFm(n, rank: rank, initScale: initScale, seed: seed),
  'native': (n, {rank = 16, initScale = 0.05, seed = 0}) =>
      NativeFm(nativeFm!, n, rank: rank, initScale: initScale, seed: seed),
};

const layout = FmFeatureLayout();

void main() {
  group('math helpers', () {
    test('stable sigmoid and log-loss', () {
      expect(fmSigmoid(0), 0.5);
      expect(fmSigmoid(800), 1.0);
      expect(fmSigmoid(-800), lessThan(1e-300));
      expect(fmSigmoid(-2), closeTo(1 / (1 + math.exp(2)), 1e-15));
      expect(fmLog1p(0), 0);
      expect(fmLog1p(1e-20), 1e-20);
      expect(fmLog1p(1), closeTo(math.ln2, 1e-15));
      expect(fmLogLoss(0, 1), closeTo(math.ln2, 1e-15));
      expect(fmLogLoss(800, 0), closeTo(800, 1e-9));
      expect(fmLogLoss(-800, 1), closeTo(800, 1e-9));
      expect(fmLogLoss(2, 0.25), closeTo(-(0.25 * math.log(fmSigmoid(2)) + 0.75 * math.log(1 - fmSigmoid(2))), 1e-12));
    });

    test('splitmix64 matches the reference sequence', () {
      // First outputs for seed 0 (Vigna's reference implementation).
      final r = SplitMix64(0);
      expect(r.next(), 0xE220A8397B1DCDAF);
      expect(r.next(), 0x6E789E6AA1B965F4);
      final u = SplitMix64(1).uniform();
      expect(u, inInclusiveRange(0, 1));
    });

    test('logLoss and rocAuc', () {
      expect(rocAuc([0.1, 0.4, 0.35, 0.8], [0, 0, 1, 1]), 0.75);
      expect(rocAuc([0.5, 0.5], [0, 1]), 0.5);
      expect(rocAuc([0.1, 0.2], [1, 1]).isNaN, isTrue);
      expect(() => rocAuc([0.1], [1, 0]), throwsArgumentError);
      expect(logLoss([0.5, 0.5], [0, 1]), closeTo(math.ln2, 1e-12));
      expect(logLoss([1.0, 0.0], [0, 1]), inInclusiveRange(34, 35)); // clamped to [1e-15, 1 - 1e-15]
      expect(logLoss([0.9, 0.2], [1, 0], [3, 1]), closeTo((-3 * math.log(0.9) - math.log(0.8)) / 4, 1e-12));
      expect(logLoss([], []).isNaN, isTrue);
      expect(() => logLoss([0.5], [1, 0]), throwsArgumentError);
      expect(() => logLoss([0.5], [1], [1, 2]), throwsArgumentError);
    });
  });

  group('FmHyperParams', () {
    test('defaults, copyWith, equality, validation', () {
      const h = FmHyperParams();
      expect(h.learningRate, 0.01);
      expect(h.epochs, 5);
      final c = h.copyWith(learningRate: 0.1, l2W: 1, l2V: 2, epochs: 3, seed: -1);
      expect(c, const FmHyperParams(learningRate: 0.1, l2W: 1, l2V: 2, epochs: 3, seed: -1));
      expect(c.hashCode, const FmHyperParams(learningRate: 0.1, l2W: 1, l2V: 2, epochs: 3, seed: -1).hashCode);
      expect(c == h, isFalse);
      expect(h.copyWith(), h);
      expect(c.toString(), contains('lr: 0.1'));
      h.validate();
      for (final bad in [
        h.copyWith(learningRate: 0),
        h.copyWith(learningRate: double.nan),
        h.copyWith(l2W: -1),
        h.copyWith(l2V: double.infinity),
        h.copyWith(epochs: -1),
        h.copyWith(epochs: 10001),
      ]) {
        expect(bad.validate, throwsArgumentError, reason: '$bad');
      }
    });
  });

  group('FmBatch', () {
    test('builder, rows, select, unlabeled', () {
      final b = FmBatchBuilder()
        ..add(FmRow.of([0, 2], [1, 0.5]), label: 1, weight: 2)
        ..add(FmRow.of([], []))
        ..add(FmRow.of([5], [-1]), label: 0.25);
      final batch = b.build();
      expect(batch.length, 3);
      expect(batch.isEmpty, isFalse);
      expect(batch.rowPtr, [0, 2, 2, 3]);
      expect(batch.row(0).indices, [0, 2]);
      expect(batch.row(1).length, 0);
      expect(batch.minFeatures, 6);
      final sel = batch.select([2, 0]);
      expect(sel.labels, [0.25, 1]);
      expect(sel.weights, [1, 2]);
      expect(batch.select([0], weights: Float32List.fromList([7])).weights, [7]);
      final u = FmBatch.unlabeled([
        FmRow.of([1], [1]),
      ]);
      expect(u.labels, [0]);
      expect(FmBatchBuilder().build().minFeatures, 0);
    });

    test('validation', () {
      Int64List rp(List<int> x) => Int64List.fromList(x);
      Int32List ix(List<int> x) => Int32List.fromList(x);
      Float32List f(List<double> x) => Float32List.fromList(x);
      expect(() => FmRow(ix([1]), f([])), throwsArgumentError);
      expect(() => FmBatch(rp([0]), ix([]), f([]), f([1]), f([1])), throwsArgumentError); // rowPtr length
      expect(() => FmBatch(rp([1, 1]), ix([]), f([]), f([1]), f([1])), throwsArgumentError); // rowPtr[0]
      expect(() => FmBatch(rp([0, 1, 0]), ix([0]), f([1]), f([1, 1]), f([1, 1])), throwsArgumentError);
      expect(() => FmBatch(rp([0, 1]), ix([0]), f([1]), f([2]), f([1])), throwsArgumentError); // label
      expect(() => FmBatch(rp([0, 1]), ix([0]), f([1]), f([double.nan]), f([1])), throwsArgumentError);
      expect(() => FmBatch(rp([0, 1]), ix([0]), f([1]), f([1]), f([-1])), throwsArgumentError); // weight
      expect(() => FmBatch(rp([0, 2]), ix([0]), f([1]), f([1]), f([1])), throwsArgumentError); // nnz
      expect(() => FmBatch(rp([0, 1]), ix([0]), f([double.infinity]), f([1]), f([1])), throwsArgumentError);
      expect(() => FmBatch(rp([0, 1]), ix([-1]), f([1]), f([1]), f([1])), throwsArgumentError);
    });
  });

  for (final name in backends.keys) {
    final make = backends[name]!;
    final skip = name == 'native' ? skipNative : null;
    group('$name FM', () {
      test('shape, defaults, params get/set and the FM formula', () {
        final fm = make(3, rank: 2, initScale: 0.1, seed: 5);
        addTearDown(fm.dispose);
        expect(fm.backend, name);
        expect(fm.nFeatures, 3);
        expect(fm.rank, 2);
        expect(fm.trainedRows, 0);
        expect(fm.hyperParams, const FmHyperParams(seed: 5));
        final init = fm.params;
        expect(init.length, 10);
        expect(init.sublist(0, 4), [0, 0, 0, 0]);
        expect(init.sublist(4).every((v) => v.abs() <= 0.1 && v != 0), isTrue);
        final p = Float64List.fromList([0.1, 0.2, -0.3, 0.4, 0.5, -0.6, 0.7, 0.8, -0.9, 1.0]);
        fm.params = p;
        expect(fm.params, p);
        final row = FmRow.of([0, 1, 2], [1, 2, -0.5]);
        var naive = p[0];
        for (var i = 0; i < 3; i++) {
          naive += p[1 + i] * row.values[i];
          for (var j = i + 1; j < 3; j++) {
            naive += (p[4 + 2 * i] * p[4 + 2 * j] + p[5 + 2 * i] * p[5 + 2 * j]) * row.values[i] * row.values[j];
          }
        }
        expect(fm.logit(row), closeTo(naive, 1e-12));
        expect(fm.predictRow(row), closeTo(fmSigmoid(naive), 1e-12));
        expect(fm.logit(FmRow.of([], [])), 0.1);
        expect(fm.predict(FmBatch.unlabeled([row, FmRow.of([], [])])), [fm.predictRow(row), fmSigmoid(0.1)]);
        expect(fm.predict(FmBatchBuilder().build()), isEmpty);
        expect(() => fm.params = Float64List(9), throwsArgumentError);
        expect(() => fm.params = Float64List(10)..[3] = double.nan, throwsArgumentError);
        expect(() => fm.logit(FmRow.of([3], [1])), throwsArgumentError);
        expect(() => fm.logit(FmRow.of([0], [double.nan])), throwsArgumentError);
        expect(
          () => fm.predict(
            FmBatch.unlabeled([
              FmRow.of([3], [1]),
            ]),
          ),
          throwsArgumentError,
        );
        expect(
          () => fm.train(
            FmBatch.unlabeled([
              FmRow.of([3], [1]),
            ]),
          ),
          throwsArgumentError,
        );
        expect(() => fm.hyperParams = const FmHyperParams(epochs: -1), throwsArgumentError);
        fm.hyperParams = const FmHyperParams(learningRate: 0.2, l2W: 0, l2V: 0.5, epochs: 2, seed: -7);
        expect(fm.hyperParams, const FmHyperParams(learningRate: 0.2, l2W: 0, l2V: 0.5, epochs: 2, seed: -7));
      });

      test('invalid shapes', () {
        expect(() => make(0), throwsArgumentError);
        expect(() => make(10, rank: -1), throwsArgumentError);
        expect(() => make(10, rank: 257), throwsArgumentError);
        expect(() => make(FmFormat.maxFeatures + 1, rank: 0), throwsArgumentError);
        expect(() => make(FmFormat.maxFeatures, rank: 64), throwsArgumentError);
        expect(() => make(10, initScale: -1), throwsArgumentError);
      });

      test('learns a context × track interaction to AUC > 0.9', () {
        final train = synthBatch(synthEvents(8000, 1));
        final test = synthBatch(synthEvents(2000, 2));
        final fm = make(layout.nFeatures, seed: 7)..hyperParams = const FmHyperParams(epochs: 5, seed: 3);
        addTearDown(fm.dispose);
        final losses = fm.train(train);
        expect(losses, hasLength(5));
        expect(losses.last, lessThan(losses.first));
        final auc = rocAuc(fm.predict(test), test.labels);
        printOnFailure('$name AUC $auc losses $losses');
        expect(auc, greaterThan(0.9));
        expect(fm.trainedRows, 8000);
      });

      test('deterministic with seed; empty batch and zero epochs', () {
        final b = synthBatch(synthEvents(500, 3));
        Float64List run(int initSeed, int shuffleSeed) {
          final fm = make(layout.nFeatures, rank: 4, seed: initSeed)
            ..hyperParams = FmHyperParams(epochs: 2, seed: shuffleSeed);
          fm.train(b);
          final p = fm.params;
          fm.dispose();
          return p;
        }

        expect(run(1, 2), run(1, 2));
        expect(run(1, 2), isNot(run(1, 3)));
        expect(run(1, 2), isNot(run(4, 2)));
        final fm = make(layout.nFeatures, rank: 4);
        addTearDown(fm.dispose);
        final before = fm.params;
        expect(fm.train(FmBatchBuilder().build()), [0, 0, 0, 0, 0]);
        expect(fm.params, before);
        fm.hyperParams = const FmHyperParams(epochs: 0);
        expect(fm.train(b), isEmpty);
        expect(fm.params, before);
        expect(fm.trainedRows, 500);
      });

      test('sample weights: weight 0 is a no-op; soft labels', () {
        final events = synthEvents(300, 4);
        final zero = FmBatchBuilder(), soft = FmBatchBuilder();
        for (final e in events) {
          zero.add(layout.encode(e.context, e.track), label: e.label, weight: 0);
          soft.add(layout.encode(e.context, e.track), label: 0.25);
        }
        final fm = make(layout.nFeatures, rank: 4);
        addTearDown(fm.dispose);
        final before = fm.params;
        expect(fm.train(zero.build()).first, 0);
        expect(fm.params, before);
        fm.train(soft.build());
        final p = fm.predict(soft.build());
        expect(p.reduce((a, b) => a + b) / p.length, closeTo(0.25, 0.05));
      });

      test('divergence restores the model', () {
        final b = synthBatch(synthEvents(1000, 21));
        final fm = make(layout.nFeatures, initScale: 0.5, seed: 1)
          ..hyperParams = const FmHyperParams(learningRate: 5, l2W: 0, l2V: 0, epochs: 20, seed: 1);
        addTearDown(fm.dispose);
        final before = fm.params;
        expect(() => fm.train(b), throwsA(isA<FmDivergedException>()));
        expect(fm.params, before);
        expect(fm.trainedRows, 0);
        expect(const FmDivergedException().toString(), contains('diverged'));
      });

      test('serialization round trip is exact and loads in both backends', () {
        final b = synthBatch(synthEvents(400, 5));
        final fm = make(layout.nFeatures, seed: 9)
          ..hyperParams = const FmHyperParams(learningRate: 0.03, l2W: 2e-4, l2V: 3e-4, epochs: 2, seed: -15);
        addTearDown(fm.dispose);
        fm.train(b);
        final bytes = fm.serialize();
        expect(bytes.length, FmFormat.headerBytes + 8 * FmFormat.numParams(layout.nFeatures, 16));
        expect(String.fromCharCodes(bytes.sublist(0, 4)), 'OXFM');
        final copies = [
          DartFm.deserialize(bytes),
          if (nativeFm != null) NativeFm.deserialize(nativeFm!, bytes),
          FactorizationMachine.deserialize(bytes, preferNative: false),
        ];
        for (final c in copies) {
          expect(c.params, fm.params, reason: c.backend);
          expect(c.hyperParams, fm.hyperParams);
          expect(c.trainedRows, 400);
          expect(c.serialize(), bytes);
          expect(c.predict(b), fm.predict(b));
          c.train(b);
          c.dispose();
        }
      });

      test('malformed bytes are rejected', () {
        final fm = make(4, rank: 2);
        addTearDown(fm.dispose);
        final good = fm.serialize();
        Uint8List patched(void Function(ByteData d) f) {
          final c = Uint8List.fromList(good);
          f(ByteData.sublistView(c));
          return c;
        }

        final bad = <Uint8List>[
          Uint8List(10),
          Uint8List.sublistView(good, 0, good.length - 1),
          patched((d) => d.setUint8(0, 0x58)),
          patched((d) => d.setUint32(4, 2, Endian.little)),
          patched((d) => d.setInt32(12, 3, Endian.little)), // rank -> size mismatch
          patched((d) => d.setInt32(8, 0, Endian.little)),
          patched((d) => d.setFloat64(16, double.nan, Endian.little)),
          patched((d) => d.setInt32(40, -1, Endian.little)),
          patched((d) => d.setUint64(56, -1, Endian.little)),
          patched((d) => d.setFloat64(FmFormat.headerBytes + 8, double.infinity, Endian.little)),
        ];
        for (final (i, bytes) in bad.indexed) {
          expect(() => DartFm.deserialize(bytes), throwsFormatException, reason: 'dart #$i');
          if (nativeFm != null) {
            expect(() => NativeFm.deserialize(nativeFm!, bytes), throwsFormatException, reason: 'native #$i');
          }
        }
        if (nativeFm != null) expect(() => NativeFm.deserialize(nativeFm!, Uint8List(0)), throwsFormatException);
      });
    }, skip: skip);
  }

  group('native vs Dart', () {
    test('identical training within 1e-5 (same seed and sample order)', () {
      const bucketLayout = FmFeatureLayout(trackBuckets: 64);
      final train = synthBatch(synthEvents(5000, 31, noise: 0.1), layout: bucketLayout);
      final test = synthBatch(synthEvents(1000, 32), layout: bucketLayout);
      const h = FmHyperParams(learningRate: 0.01, l2W: 1e-4, l2V: 1e-4, epochs: 5, seed: 99);
      final d = DartFm(bucketLayout.nFeatures, seed: 11)..hyperParams = h;
      final n = NativeFm(nativeFm!, bucketLayout.nFeatures, seed: 11)..hyperParams = h;
      addTearDown(n.dispose);
      expect(n.params, d.params); // same init, bitwise
      final ld = d.train(train), ln = n.train(train);
      final paramDiff = fmMaxDiff(d.params, n.params);
      final predDiff = fmMaxDiff(d.predict(test), n.predict(test));
      final lossDiff = fmMaxDiff(ld, ln);
      // ignore: avoid_print
      print('native vs dart after 5000 x 5: params $paramDiff, predictions $predDiff, epoch losses $lossDiff');
      expect(paramDiff, lessThan(1e-5));
      expect(predDiff, lessThan(1e-5));
      expect(lossDiff, lessThan(1e-9));
      expect(rocAuc(n.predict(test), test.labels), greaterThan(0.9));
    });

    test('use after dispose, double dispose', () {
      final n = NativeFm(nativeFm!, 4, rank: 2);
      n.dispose();
      n.dispose();
      expect(() => n.nFeatures, throwsStateError);
    });
  }, skip: skipNative);

  group('loading', () {
    test('FactorizationMachine.create picks the backend', () {
      final d = FactorizationMachine.create(
        10,
        rank: 2,
        preferNative: false,
        hyperParams: const FmHyperParams(epochs: 1),
      );
      expect(d.backend, 'dart');
      expect(d.hyperParams.epochs, 1);
      final n = FactorizationMachine.create(10, rank: 2);
      expect(n.backend, nativeFm == null ? 'dart' : 'native');
      expect(n.hyperParams, const FmHyperParams());
      expect(FactorizationMachine.deserialize(d.serialize()).backend, n.backend);
      n.dispose();
      d.dispose();
    });

    test('missing or old library gives null bindings', () {
      expect(NativeFm.tryLoadBindings(path: '/nonexistent/liboxw_native.so'), isNull);
      // A loadable library without the oxw_fm_* symbols.
      final libm = [
        '/lib/x86_64-linux-gnu/libm.so.6',
        '/usr/lib/x86_64-linux-gnu/libm.so.6',
        '/lib64/libm.so.6',
      ].firstWhere((p) => File(p).existsSync(), orElse: () => '');
      if (libm.isNotEmpty) expect(NativeFm.tryLoadBindings(path: libm), isNull);
    });

    test('explicit path loads (not cached)', () {
      final env = {'OXW_NATIVE_LIB': ''};
      final b = NativeFm.tryLoadBindings(environment: env);
      expect(b, isNotNull);
      expect(NativeFm.tryLoadBindings(), same(NativeFm.tryLoadBindings()));
    }, skip: skipNative);
  });

  group('FmFeatureLayout and FmTrainer', () {
    test('encode drops zeros and appends the track bucket', () {
      const l = FmFeatureLayout(contextDims: 3, trackDims: 2, trackBuckets: 10);
      expect(l.nFeatures, 15);
      expect(l.trackOffset, 3);
      expect(l.bucketOffset, 5);
      final row = l.encode([1, 0, 0.5], [0, -2], trackId: 42);
      expect(row.indices.sublist(0, 3), [0, 2, 4]);
      expect(row.values.sublist(0, 3), [1, 0.5, -2]);
      expect(row.indices[3], 5 + l.bucketOf(42));
      expect(row.values[3], 1);
      expect(l.encode([0, 0, 0], [0, 0]).length, 0);
      expect(List.generate(100, l.bucketOf).every((b) => b >= 0 && b < 10), isTrue);
      expect(List.generate(100, l.bucketOf).toSet().length, 10);
      expect(() => l.encode([1], [0, 0]), throwsArgumentError);
      expect(() => l.encode([1, 0, 0], [0]), throwsArgumentError);
      expect(l == const FmFeatureLayout(contextDims: 3, trackDims: 2, trackBuckets: 10), isTrue);
      expect(l.hashCode, const FmFeatureLayout(contextDims: 3, trackDims: 2, trackBuckets: 10).hashCode);
      expect(l == const FmFeatureLayout(), isFalse);
      expect(const FmFeatureLayout().nFeatures, 76);
    });

    test('add validates; split is deterministic and balances classes', () {
      const l = FmFeatureLayout(contextDims: 2, trackDims: 1);
      final t = FmTrainer(l, balanceClasses: true, validationFraction: 0.25, seed: 3);
      for (var i = 0; i < 20; i++) {
        t.add([1, 0], [i / 20], label: i < 5 ? 1 : 0, weight: i.isEven ? 1 : 2);
      }
      expect(t.length, 20);
      expect(t.positives, 5);
      expect(() => t.add([1, 0], [0], label: 2), throwsArgumentError);
      expect(() => t.add([1, 0], [0], label: 1, weight: -1), throwsArgumentError);
      expect(() => t.add([1], [0], label: 1), throwsArgumentError);
      final s1 = t.split(), s2 = t.split();
      expect(s1.validation.length, 5);
      expect(s1.train.length, 15);
      expect(s1.train.values, s2.train.values);
      expect(s1.validation.values, s2.validation.values);
      var pos = 0.0, neg = 0.0;
      for (var r = 0; r < s1.train.length; r++) {
        if (s1.train.labels[r] >= 0.5) {
          pos += s1.train.weights[r];
        } else {
          neg += s1.train.weights[r];
        }
      }
      expect(pos, closeTo(neg, 1e-4));
      // Validation keeps its own weights; one class only -> no balancing.
      final one = FmTrainer(l, balanceClasses: true, validationFraction: 0);
      one.add([1, 0], [0.5], label: 1, weight: 3);
      expect(one.split().train.weights, [3]);
      expect(one.split().validation.isEmpty, isTrue);
      expect(t.build().length, 20);
    });

    test('train reports metrics on a synthetic task (balanced, imbalanced data)', () {
      final events = synthEvents(6000, 41, noise: 0.05);
      final t = FmTrainer(layout, balanceClasses: true, seed: 1);
      // Drop 2/3 of the positives to imbalance the classes.
      var i = 0;
      for (final e in events) {
        if (e.label == 1 && i++ % 3 != 0) continue;
        t.add(e.context, e.track, label: e.label, trackId: e.trackId);
      }
      final fm = FactorizationMachine.create(layout.nFeatures, seed: 2);
      addTearDown(fm.dispose);
      final r = t.train(fm);
      // ignore: avoid_print
      print('FmTrainer (${fm.backend}, ${t.positives}/${t.length} positive): $r');
      expect(r.trainRows + r.validationRows, t.length);
      expect(r.epochLosses, hasLength(5));
      expect(r.validationAuc, greaterThan(0.9));
      expect(r.trainAuc, greaterThan(0.9));
      expect(r.validationLogLoss, lessThan(0.5));
      expect(r.trainLogLoss, lessThan(0.5));
      expect(r.toString(), contains('validation'));
      expect(() => t.train(FactorizationMachine.create(3, rank: 1)), throwsArgumentError);
      // No validation split: NaN validation metrics.
      final all = FmTrainer(layout, validationFraction: 0)..add(events[0].context, events[0].track, label: 1);
      final r2 = all.train(DartFm(layout.nFeatures, rank: 2));
      expect(r2.validationRows, 0);
      expect(r2.validationAuc.isNaN, isTrue);
      expect(r2.validationLogLoss.isNaN, isTrue);
    });
  });

  group('ContextModel', () {
    test('untrained scores 0.5; retrain; ctxScores; bytes round trip', () {
      const l = FmFeatureLayout(trackBuckets: 32);
      final m = ContextModel.create(layout: l, hyperParams: const FmHyperParams(seed: 5));
      addTearDown(m.dispose);
      final events = synthEvents(4000, 51);
      expect(m.trainedOnEvents, 0);
      expect(m.ctxScore(events[0].track, events[0].context, trackId: 1), 0.5);
      expect(m.ctxScores([events[0].track, events[1].track], events[0].context), [0.5, 0.5]);
      final t = m.newTrainer(seed: 2);
      for (final e in events) {
        t.add(e.context, e.track, label: e.label, trackId: e.trackId);
      }
      final r = m.retrain(t);
      expect(m.trainedOnEvents, 4000);
      expect(m.fm.trainedRows, r.trainRows);
      expect(r.validationAuc, greaterThan(0.9));
      final test = synthEvents(500, 52);
      final scores = [for (final e in test) m.ctxScore(e.track, e.context, trackId: e.trackId)];
      expect(rocAuc(scores, [for (final e in test) e.label]), greaterThan(0.9));
      final batch = m.ctxScores(
        [for (final e in test) e.track],
        test[0].context,
        trackIds: [for (final e in test) e.trackId],
      );
      expect(batch[3], closeTo(m.ctxScore(test[3].track, test[0].context, trackId: test[3].trackId), 1e-15));
      expect(() => m.ctxScores([test[0].track], test[0].context, trackIds: []), throwsArgumentError);

      // Retraining is from scratch and deterministic.
      final params = m.fm.params;
      m.retrain(t);
      expect(m.fm.params, params);

      final bytes = m.toBytes();
      final copy = ContextModel.fromBytes(bytes);
      addTearDown(copy.dispose);
      expect(copy.layout, l);
      expect(copy.trainedOnEvents, 4000);
      expect(copy.initScale, 0.05);
      expect(copy.fm.params, params);
      expect(
        copy.ctxScore(test[0].track, test[0].context, trackId: 7),
        m.ctxScore(test[0].track, test[0].context, trackId: 7),
      );
      final dartCopy = ContextModel.fromBytes(bytes, preferNative: false);
      expect(dartCopy.fm.backend, 'dart');
      expect(dartCopy.toBytes(), bytes);
    });

    test('validation and malformed bytes', () {
      expect(() => ContextModel(DartFm(10, rank: 1)), throwsArgumentError);
      expect(() => ContextModel(DartFm(76, rank: 1), trainedOnEvents: -1), throwsArgumentError);
      final m = ContextModel(DartFm(76, rank: 1), trainedOnEvents: 3);
      expect(m.trainedOnEvents, 3);
      expect(() => m.retrain(FmTrainer(const FmFeatureLayout(trackDims: 8))), throwsArgumentError);
      final good = m.toBytes();
      Uint8List patched(void Function(ByteData d) f) {
        final c = Uint8List.fromList(good);
        f(ByteData.sublistView(c));
        return c;
      }

      for (final bad in [
        Uint8List(8),
        patched((d) => d.setUint8(3, 0)),
        patched((d) => d.setUint32(4, 9, Endian.little)),
        patched((d) => d.setInt32(12, -1, Endian.little)),
        patched((d) => d.setInt64(24, -1, Endian.little)),
        patched((d) => d.setFloat64(32, double.nan, Endian.little)),
        patched((d) => d.setInt32(12, 31, Endian.little)), // layout no longer matches the FM
        patched((d) => d.setUint8(ContextModel.headerBytes, 0)), // FM magic
      ]) {
        expect(() => ContextModel.fromBytes(bad), throwsFormatException);
        expect(() => ContextModel.fromBytes(bad, preferNative: false), throwsFormatException);
      }
    });

    test('a diverging retrain keeps the current model', () {
      final m = ContextModel.create(
        initScale: 0.5,
        hyperParams: const FmHyperParams(learningRate: 5, l2W: 0, l2V: 0, epochs: 20, seed: 1),
      );
      addTearDown(m.dispose);
      final fm = m.fm;
      final t = m.newTrainer(validationFraction: 0);
      for (final e in synthEvents(1000, 21)) {
        t.add(e.context, e.track, label: e.label);
      }
      expect(() => m.retrain(t), throwsA(isA<FmDivergedException>()));
      expect(m.fm, same(fm));
      expect(m.trainedOnEvents, 0);
    });
  });
}
