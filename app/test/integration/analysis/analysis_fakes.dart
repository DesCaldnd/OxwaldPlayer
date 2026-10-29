import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:oxwald_app/integration/analysis/analysis_runner.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_ml/oxwald_ml.dart';

OxwaldDatabase openMemoryDb({Clock? clock}) {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return OxwaldDatabase(NativeDatabase.memory(), clock: clock ?? FakeClock(DateTime.utc(2026, 5, 1)));
}

Track musicTrack(
  String path, {
  TrackKind kind = TrackKind.music,
  bool hidden = false,
  bool drm = false,
  int durationMs = 200000,
}) => Track(
  id: 0,
  path: path,
  size: 1,
  mtime: 1,
  durationMs: durationMs,
  title: 'Title of $path',
  addedAt: 1,
  kind: kind,
  hidden: hidden,
  drmProtected: drm,
);

/// Inserts music tracks `/m/0.mp3 …` and returns their ids.
Future<List<int>> addTracks(OxwaldDatabase db, int n, {String prefix = '/m/'}) =>
    db.tracksDao.upsertAll([for (var i = 0; i < n; i++) musicTrack('$prefix$i.mp3')]);

/// Deterministic embedding for [seed]: 1280-d backbone, 65 head probabilities with [voice] as P(voice).
TrackEmbedding fakeEmbedding(int seed, {String modelVer = 'ver-1', double voice = 0.2, double party = 0.1}) {
  final r = math.Random(seed);
  final backbone = Float32List.fromList([for (var i = 0; i < 1280; i++) r.nextDouble() * 2 - 1 + (i % 7) * 0.1]);
  final probs = Float32List(MoodVector.rawLength)..fillRange(0, MoodVector.rawLength, 0.1);
  probs[8] = voice;
  probs[4] = party;
  return TrackEmbedding(
    backbone: backbone,
    headProbs: probs,
    valence: 6.5,
    arousal: 3.5,
    modelVer: modelVer,
  );
}

typedef EmbedHook = Future<EmbedResult> Function(String path, int durationMs, int call);

/// Scriptable [TrackAnalyzer]. By default every path succeeds.
class FakeAnalyzer implements TrackAnalyzer {
  FakeAnalyzer({this.modelVer = 'ver-1', this.hook, this.initError});

  @override
  String modelVer;
  EmbedHook? hook;
  Object? initError;
  final calls = <String>[];
  var initCalls = 0;

  /// Paths that fail with an [EmbedFailure] / throw.
  final failing = <String>{};
  final throwing = <String>{};
  final voiceByPath = <String, double>{};

  @override
  Future<void> init() async {
    initCalls++;
    if (initError != null) throw initError!;
  }

  @override
  Future<EmbedResult> embed(String path, int durationMs) async {
    calls.add(path);
    if (hook != null) return hook!(path, durationMs, calls.length);
    if (throwing.contains(path)) throw StateError('boom $path');
    if (failing.contains(path)) return const EmbedFailure('no fragment could be decoded', []);
    final e = fakeEmbedding(path.hashCode, modelVer: modelVer, voice: voiceByPath[path] ?? 0.2);
    return EmbedSuccess(e, const [], const []);
  }
}
