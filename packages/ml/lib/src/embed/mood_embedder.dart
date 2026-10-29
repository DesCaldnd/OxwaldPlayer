import 'dart:math' as math;
import 'dart:typed_data';

import '../mel/mel_frontend.dart';
import 'model_manifest.dart';
import 'mood_vector.dart';
import 'ports.dart';
import 'track_embedding.dart';

/// A fragment that could not be decoded.
final class FragmentFailure {
  const FragmentFailure(this.fragment, this.error);

  final AudioFragment fragment;
  final Object error;

  @override
  String toString() => 'FragmentFailure($fragment: $error)';
}

/// Where the time of one [MoodEmbedder.embed] went (for the analysis log).
final class EmbedTimings {
  const EmbedTimings({this.decodeMs = 0, this.inferMs = 0});

  /// Nothing measured (fakes).
  static const none = EmbedTimings();

  /// PCM decoding + mixdown to 16 kHz mono of all fragments.
  final int decodeMs;

  /// Log-mel, patching and all model runs.
  final int inferMs;

  @override
  String toString() => 'decode $decodeMs ms, infer $inferMs ms';
}

/// A model produced NaN / Inf ([where] names the tensor). Never stored: it would poison similarity and the database.
final class NonFiniteOutputException implements Exception {
  const NonFiniteOutputException(this.where, this.count, this.total);

  final String where;
  final int count, total;

  @override
  String toString() => 'non-finite model output ($where: $count of $total values)';
}

/// Outcome of [MoodEmbedder.embed].
sealed class EmbedResult {
  const EmbedResult(this.fragmentFailures, {this.timings = EmbedTimings.none});

  /// Fragments that failed to decode (the others were used).
  final List<FragmentFailure> fragmentFailures;

  final EmbedTimings timings;
}

/// The track was analysed (possibly from fewer fragments than planned, see [fragmentFailures]).
final class EmbedSuccess extends EmbedResult {
  const EmbedSuccess(this.embedding, this.fragments, super.fragmentFailures, {super.timings});

  final TrackEmbedding embedding;

  /// Fragments that went into [embedding].
  final List<AudioFragment> fragments;
}

/// The track could not be analysed: every fragment failed to decode, or inference failed ([error]).
final class EmbedFailure extends EmbedResult {
  const EmbedFailure(
    this.reason,
    super.fragmentFailures, {
    this.error,
    this.stackTrace,
    super.timings,
    this.decodedFormats = const [],
  });

  final String reason;

  /// Decoded formats of the fragments («44100 Hz, 2 ch, PCM_16BIT»), so a report explains itself.
  final List<String> decodedFormats;

  /// The file's data (not the environment) is at fault: the same input would fail again on any device.
  bool get isDataError => error is NonFiniteOutputException;
  final Object? error;
  final StackTrace? stackTrace;

  /// The error that explains the failure best: the inference error, else the first fragment's decode error.
  Object? get cause => error ?? (fragmentFailures.isEmpty ? null : fragmentFailures.first.error);

  @override
  String toString() =>
      'EmbedFailure($reason${cause == null ? '' : ': $cause'}'
      '${decodedFormats.isEmpty ? '' : '; decoded: ${decodedFormats.toSet().join(' | ')}'})';
}

/// Spec §7.1 mood pipeline for one track:
///
/// 1. fragments: 3 × 10 s at 25/50/75 % ([MelFrontend.fragments]; one 10 s fragment from 0 when the duration is
///    unknown); each is decoded ([PcmDecoderPort]), mixed to 16 kHz mono and, if shorter than one MusiCNN patch
///    (187 frames ≈ 2.97 s), padded by repeating it; a fragment that fails to decode is skipped;
/// 2. log-mel → EffNet patches (128/62) and MusiCNN patches (187/93) of every fragment;
/// 3. EffNet on all patches of all fragments in one batch → per-patch 1280-d embeddings → mean per fragment;
///    MusiCNN likewise → 200-d fragment means;
/// 4. heads run on the fragment means (`[F,1280]`, `[F,200]`), as Essentia does per fragment (docs/ml/MODELS.md
///    §Препроцессинг 10), and their outputs are averaged over fragments; the backbone vector is the mean of the
///    fragment means (= mean over all patches when the fragments are equally long);
/// 5. binary heads give the probability of their positive class looked up *by name* in the manifest; the
///    mood/theme head its 56 sigmoids; DEAM valence/arousal (1…9) by class name. Layout and normalization:
///    [MoodVector].
final class MoodEmbedder {
  MoodEmbedder({
    required this.decoder,
    required this.inference,
    required this.manifest,
    MelFrontend? mel,
    this.avHead = defaultAvHead,
    this.decodeWindows,
  }) : mel = mel ?? MelFrontend.create();

  /// Optional batch decoder: decodes all fragments of a track in one native call (one codec, checked seeks), usually
  /// much faster than one [PcmDecoderPort.decode] per fragment. On any error the embedder falls back to per-fragment
  /// decoding, so partial failures are still isolated per fragment.
  final DecodeWindows? decodeWindows;

  static const String defaultAvHead = 'arousal_valence_deam';
  static const String effnetId = 'effnet';
  static const String musicnnId = 'musicnn';

  final PcmDecoderPort decoder;
  final InferencePort inference;
  final ModelManifest manifest;
  final MelFrontend mel;

  /// Arousal/valence head (`arousal_valence_deam` or `arousal_valence_emomusic`).
  final String avHead;

  Future<void>? _loading;

  /// All models the pipeline runs, by manifest id.
  List<String> get modelIds => [
    effnetId,
    musicnnId,
    for (final b in MoodVector.binaryHeads) b.head,
    MoodVector.themeHead,
    avHead,
  ];

  /// Mel front-end in use: `native` or `dart`.
  String get melBackend => mel.backend;

  /// Value for `embedding.model_ver`.
  String get modelVer => manifest.versionOf(modelIds);

  ModelSpec get _effnet => manifest[effnetId];
  ModelSpec get _musicnn => manifest[musicnnId];

  PatchSpec get effnetPatch => PatchSpec(_effnet.patchFrames ?? 128, _effnet.patchHopFrames ?? 62);
  PatchSpec get musicnnPatch => PatchSpec(_musicnn.patchFrames ?? 187, _musicnn.patchHopFrames ?? 93);

  /// Validates the manifest and loads every model (once; later calls return the same future).
  Future<void> init() => _loading ??= _load();

  Future<void> _load() async {
    try {
      for (final b in MoodVector.binaryHeads) {
        manifest[b.head].classIndex(b.positive);
      }
      final theme = manifest[MoodVector.themeHead];
      if (theme.classes.length != MoodVector.themeCount) {
        throw StateError('${theme.id} has ${theme.classes.length} classes, expected ${MoodVector.themeCount}');
      }
      manifest[avHead]
        ..classIndex('valence')
        ..classIndex('arousal');
      for (final id in modelIds) {
        await inference.load(manifest[id]);
      }
    } catch (_) {
      _loading = null; // allow a retry
      rethrow;
    }
  }

  /// Analyses the track at [path] of [durationMs]. Never throws: failures are reported as [EmbedFailure].
  Future<EmbedResult> embed(String path, int durationMs) async {
    final clock = Stopwatch()..start();
    final planned = durationMs > 0 ? mel.fragments(durationMs) : const [AudioFragment(0, MelFrontend.fragmentMs)];
    final failures = <FragmentFailure>[];
    final used = <AudioFragment>[];
    final audio = <Float32List>[];
    final formats = <String>[];
    List<DecodedPcm>? batch;
    final batchDecode = decodeWindows;
    if (batchDecode != null) {
      try {
        final got = await batchDecode(path, planned);
        if (got.length == planned.length) batch = got;
      } catch (_) {
        batch = null; // fall back to per-fragment decoding below
      }
    }
    for (var k = 0; k < planned.length; k++) {
      final f = planned[k];
      try {
        final pcm = batch?[k] ?? await decoder.decode(path, startMs: f.startMs, durationMs: f.lengthMs);
        formats.add(pcm.format);
        final mono = mel.toMono16k(pcm.samples, sampleRate: pcm.sampleRate, channels: pcm.channels);
        if (mono.isEmpty) throw StateError('no samples decoded');
        sanitizeSamples(mono);
        audio.add(mono);
        used.add(f);
      } catch (e) {
        failures.add(FragmentFailure(f, e));
      }
    }
    final decodeMs = clock.elapsedMilliseconds;
    if (audio.isEmpty) {
      return EmbedFailure(
        'no fragment could be decoded',
        failures,
        timings: EmbedTimings(decodeMs: decodeMs),
        decodedFormats: formats,
      );
    }
    try {
      final embedding = await embedAudio(audio);
      return EmbedSuccess(
        embedding,
        used,
        failures,
        timings: EmbedTimings(decodeMs: decodeMs, inferMs: clock.elapsedMilliseconds - decodeMs),
      );
    } catch (e, st) {
      return EmbedFailure(
        e is NonFiniteOutputException ? '$e' : 'inference failed',
        failures,
        error: e,
        stackTrace: st,
        timings: EmbedTimings(decodeMs: decodeMs, inferMs: clock.elapsedMilliseconds - decodeMs),
        decodedFormats: formats,
      );
    }
  }

  /// Steps 2–5 for already decoded 16 kHz mono fragments (non-empty). Throws on inference errors.
  Future<TrackEmbedding> embedAudio(List<Float32List> fragments) async {
    if (fragments.isEmpty) throw ArgumentError('no fragments');
    await init();
    final minFrames = math.max(effnetPatch.frames, musicnnPatch.frames);
    final effnetIn = <Float32List>[], musicnnIn = <Float32List>[];
    for (final x in fragments) {
      final m = mel.logMel(padByRepetition(x, minSamplesForFrames(minFrames)));
      effnetIn.add(mel.patches(m, effnetPatch));
      musicnnIn.add(mel.patches(m, musicnnPatch));
    }
    final effMeans = await _backboneMeans(_effnet, effnetIn, effnetPatch);
    final mncMeans = await _backboneMeans(_musicnn, musicnnIn, musicnnPatch);

    final raw = Float32List(MoodVector.rawLength);
    for (var i = 0; i < MoodVector.binaryHeads.length; i++) {
      final b = MoodVector.binaryHeads[i];
      final head = manifest[b.head];
      raw[i] = (await _runHead(head, effMeans))[head.classIndex(b.positive)];
    }
    final theme = await _runHead(manifest[MoodVector.themeHead], effMeans);
    raw.setRange(MoodVector.themeOffset, MoodVector.rawLength, theme);
    final av = manifest[avHead];
    final avOut = await _runHead(av, mncMeans);
    final backbone = _meanRows(effMeans);
    final valence = avOut[av.classIndex('valence')], arousal = avOut[av.classIndex('arousal')];
    _requireFinite('backbone', backbone);
    _requireFinite('heads', raw);
    _requireFinite('$avHead.valence', [valence]);
    _requireFinite('$avHead.arousal', [arousal]);
    return TrackEmbedding(backbone: backbone, headProbs: raw, valence: valence, arousal: arousal, modelVer: modelVer);
  }

  static void _requireFinite(String where, List<double> x) {
    var bad = 0;
    for (final v in x) {
      if (!v.isFinite) bad++;
    }
    if (bad > 0) throw NonFiniteOutputException(where, bad, x.length);
  }

  /// Runs [backbone] on all patches of all fragments in one batch; returns the per-fragment mean embeddings
  /// `[F, dim]`.
  Future<Tensor> _backboneMeans(ModelSpec backbone, List<Float32List> patches, PatchSpec spec) async {
    final perPatch = spec.frames * MelFrontend.bands;
    final counts = [for (final p in patches) p.length ~/ perPatch];
    final total = counts.fold(0, (a, b) => a + b);
    final batch = Float32List(total * perPatch);
    var o = 0;
    for (final p in patches) {
      batch.setAll(o, p);
      o += p.length;
    }
    final outName = backbone.embeddingOutput ?? 'embeddings';
    final dim = backbone.outputs.firstWhere((t) => t.name == outName).rowLength;
    final emb = await _run(backbone, Tensor(batch, [total, spec.frames, MelFrontend.bands]), outName, total, dim);
    final means = Float32List(patches.length * dim);
    var row = 0;
    for (var f = 0; f < patches.length; f++) {
      final acc = Float64List(dim);
      for (var r = 0; r < counts[f]; r++, row++) {
        final e = emb.row(row);
        for (var i = 0; i < dim; i++) {
          acc[i] += e[i];
        }
      }
      for (var i = 0; i < dim; i++) {
        means[f * dim + i] = acc[i] / counts[f];
      }
    }
    return Tensor(means, [patches.length, dim]);
  }

  /// Runs [head] on the fragment means and averages its output rows over fragments.
  Future<Float32List> _runHead(ModelSpec head, Tensor input) async {
    final out = await _run(head, input, head.output, input.rows, head.outputs.first.rowLength);
    return _meanRows(out);
  }

  Future<Tensor> _run(ModelSpec model, Tensor input, String output, int rows, int dim) async {
    final t = _checked(model, output, await _runOnce(model, input, output));
    if (t.data.length == rows * dim && t.rows == rows) return t;
    if (rows > 1 && t.rows == 1 && t.data.length == dim) {
      // Some execution providers (XNNPACK on device) collapse a dynamic batch to 1 row; run row by row instead.
      _rowByRow.add(model.id);
      return _checked(model, output, await _runRows(model, input, output, rows, dim));
    }
    throw StateError('${model.id}.$output has shape ${t.shape}, expected [$rows, $dim]');
  }

  /// [t] itself, or throws [NonFiniteOutputException] naming the model output.
  Tensor _checked(ModelSpec model, String output, Tensor t) {
    _requireFinite('${model.id}.$output', t.data);
    return t;
  }

  /// Models that needed the row-by-row fallback (kept for the rest of the run to skip the failed batch call).
  final Set<String> _rowByRow = {};

  Future<Tensor> _runOnce(ModelSpec model, Tensor input, String output) async {
    if (_rowByRow.contains(model.id) && input.rows > 1) {
      return _runRows(model, input, output, input.rows, null);
    }
    final res = await inference.run(model.id, {model.input.name: input}, outputs: [output]);
    final t = res[output];
    if (t == null) throw StateError('${model.id} returned no "$output" (got ${res.keys.toList()})');
    return t;
  }

  Future<Tensor> _runRows(ModelSpec model, Tensor input, String output, int rows, int? dim) async {
    final inLen = input.rowLength;
    final rowShape = [1, ...input.shape.skip(1)];
    Float32List? out;
    var outDim = dim;
    for (var r = 0; r < rows; r++) {
      final one = Tensor(Float32List.sublistView(input.data, r * inLen, (r + 1) * inLen), rowShape);
      final res = await inference.run(model.id, {model.input.name: one}, outputs: [output]);
      final t = res[output];
      if (t == null) throw StateError('${model.id} returned no "$output" (got ${res.keys.toList()})');
      outDim ??= t.data.length;
      if (t.data.length != outDim) {
        throw StateError('${model.id}.$output has shape ${t.shape} for one row, expected [1, $outDim]');
      }
      (out ??= Float32List(rows * outDim)).setAll(r * outDim, t.data);
    }
    return Tensor(out ?? Float32List(0), [rows, outDim ?? 0]);
  }

  static Float32List _meanRows(Tensor t) {
    final dim = t.rowLength;
    final acc = Float64List(dim);
    for (var r = 0; r < t.rows; r++) {
      final row = t.row(r);
      for (var i = 0; i < dim; i++) {
        acc[i] += row[i];
      }
    }
    return Float32List.fromList([for (final v in acc) v / t.rows]);
  }
}

/// Replaces NaN / Inf in [x] by 0 in place (the native decoder already clamps to [-1, 1]); returns how many.
int sanitizeSamples(Float32List x) {
  var n = 0;
  for (var i = 0; i < x.length; i++) {
    final v = x[i];
    if (!v.isFinite) {
      x[i] = 0;
      n++;
    }
  }
  return n;
}

/// Smallest number of 16 kHz samples that gives at least [frames] mel frames (`ceil((n + 256) / 256) ≥ frames`).
int minSamplesForFrames(int frames) => math.max(1, (frames - 1) * MelFrontend.hopSize - (MelFrontend.hopSize - 1));

/// [x] repeated (tiled) up to at least [minLength] samples; [x] itself when it is long enough or empty.
Float32List padByRepetition(Float32List x, int minLength) {
  if (x.isEmpty || x.length >= minLength) return x;
  final out = Float32List(minLength);
  for (var o = 0; o < minLength; o += x.length) {
    out.setRange(o, math.min(minLength, o + x.length), x);
  }
  return out;
}
