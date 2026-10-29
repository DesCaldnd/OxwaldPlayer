import 'dart:convert';

/// Name and shape of a model tensor (`null` dimensions are dynamic, `"n"` in the manifest).
final class TensorSpec {
  const TensorSpec(this.name, this.shape);

  factory TensorSpec.fromJson(Map<String, dynamic> j) =>
      TensorSpec(j['name'] as String, [for (final d in j['shape'] as List<dynamic>) d is int ? d : null]);

  final String name;
  final List<int?> shape;

  /// Product of the static dimensions after the batch dimension (e.g. 128·96 for `[n,128,96]`).
  int get rowLength => shape.skip(1).fold(1, (a, d) => a * (d ?? 1));
}

/// How a head's output is to be read.
enum OutputKind { softmax, multilabelSigmoid, regression, backbone }

/// One model of the manifest (backbone or head).
final class ModelSpec {
  const ModelSpec({
    required this.id,
    required this.file,
    required this.version,
    required this.sha256,
    required this.input,
    required this.outputs,
    required this.kind,
    this.backbone,
    this.classes = const [],
    this.embeddingOutput,
    this.patchFrames,
    this.patchHopFrames,
  });

  factory ModelSpec.fromJson(Map<String, dynamic> j, {required bool isBackbone}) {
    final outs = isBackbone
        ? [for (final o in j['outputs'] as List<dynamic>) TensorSpec.fromJson(o as Map<String, dynamic>)]
        : [TensorSpec.fromJson(j['output'] as Map<String, dynamic>)];
    final kind = isBackbone
        ? OutputKind.backbone
        : switch (j['output_kind']) {
            'softmax' => OutputKind.softmax,
            'multilabel_sigmoid' => OutputKind.multilabelSigmoid,
            'regression' => OutputKind.regression,
            final k => throw FormatException('unknown output_kind $k of ${j['id']}'),
          };
    return ModelSpec(
      id: j['id'] as String,
      file: j['file'] as String,
      version: '${j['version']}',
      sha256: j['sha256'] as String,
      input: TensorSpec.fromJson(j['input'] as Map<String, dynamic>),
      outputs: outs,
      kind: kind,
      backbone: j['backbone'] as String?,
      classes: isBackbone ? const [] : [for (final c in j['classes'] as List<dynamic>) c as String],
      embeddingOutput: j['embedding_output'] as String?,
      patchFrames: j['patch_frames'] as int?,
      patchHopFrames: j['patch_hop_frames'] as int?,
    );
  }

  /// Manifest id (`effnet`, `musicnn`, `mood_sad`, `arousal_valence_deam`…).
  final String id;

  /// File name in `app/assets/models/`.
  final String file;
  final String version;

  /// sha256 of the file in the APK.
  final String sha256;
  final TensorSpec input;

  /// Backbones: all outputs; heads: the single output.
  final List<TensorSpec> outputs;
  final OutputKind kind;

  /// Backbone id of a head.
  final String? backbone;

  /// Class labels of a head, in output order.
  final List<String> classes;

  /// Name of a backbone's embedding output.
  final String? embeddingOutput;
  final int? patchFrames, patchHopFrames;

  /// Name of a head's output tensor.
  String get output => outputs.first.name;

  /// Index of class [label] (class orders differ between heads, never assume `[0]`); throws [StateError] if the
  /// head has no such class.
  int classIndex(String label) {
    final i = classes.indexOf(label);
    if (i < 0) throw StateError('model $id has no class "$label" (classes: $classes)');
    return i;
  }
}

/// Parsed `app/assets/models/manifest.json` (written by `tool/fetch_models.sh`).
final class ModelManifest {
  ModelManifest(this.backbones, this.heads);

  factory ModelManifest.fromJson(Map<String, dynamic> j) => ModelManifest(
    [for (final m in j['backbones'] as List<dynamic>) ModelSpec.fromJson(m as Map<String, dynamic>, isBackbone: true)],
    [for (final m in j['heads'] as List<dynamic>) ModelSpec.fromJson(m as Map<String, dynamic>, isBackbone: false)],
  );

  factory ModelManifest.parse(String json) => ModelManifest.fromJson(jsonDecode(json) as Map<String, dynamic>);

  final List<ModelSpec> backbones;
  final List<ModelSpec> heads;

  /// Model [id]; throws [StateError] if it is not in the manifest.
  ModelSpec operator [](String id) {
    for (final m in backbones.followedBy(heads)) {
      if (m.id == id) return m;
    }
    throw StateError('model "$id" is not in the manifest');
  }

  /// Stable identifier of a set of models (for `embedding.model_ver`): [prefix] plus an FNV-1a-32 hash of the
  /// `id:sha256` pairs, so any changed file invalidates the stored embeddings.
  String versionOf(Iterable<String> ids, {String prefix = 'mood1'}) {
    var h = 0x811c9dc5;
    for (final id in ids) {
      for (final c in utf8.encode('$id:${this[id].sha256};')) {
        h = ((h ^ c) * 0x01000193) & 0xffffffff;
      }
    }
    return '$prefix-${h.toRadixString(16).padLeft(8, '0')}';
  }
}
