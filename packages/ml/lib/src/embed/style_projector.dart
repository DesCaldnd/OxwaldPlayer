import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_reco/oxwald_reco.dart';

/// The «style» projection of spec §7.1 step 6: 1280-d EffNet backbone → 64 dims by a [Pca] fitted on the
/// library's backbones (so it exists only once enough tracks are analysed; until then `style` is null and
/// similarity uses mood only).
final class StyleProjector {
  StyleProjector(this.pca);

  /// Fits a projection on library [backbones] (each [inputDims] long; at least 2). Deterministic for the same
  /// samples; with more than [maxSamples] an evenly spaced subset (or a [random] one) is used.
  factory StyleProjector.fitFromBackbones(
    List<List<double>> backbones, {
    int dims = defaultDims,
    int maxSamples = 2000,
    int iterations = 30,
    math.Random? random,
  }) {
    if (backbones.length < 2) throw ArgumentError('need at least 2 backbones, got ${backbones.length}');
    return StyleProjector(Pca.fit(backbones, dims, maxSamples: maxSamples, iterations: iterations, random: random));
  }

  /// Restores a projection written by [toBytes]; throws [FormatException] on a malformed blob.
  factory StyleProjector.fromBytes(Uint8List bytes) {
    if (bytes.length < _headerBytes) throw const FormatException('style projector blob too short');
    final b = ByteData.sublistView(bytes);
    if (b.getUint32(0, Endian.little) != _magic) throw const FormatException('not a style projector blob');
    final ver = b.getUint32(4, Endian.little);
    if (ver != _version) throw FormatException('unsupported style projector version $ver');
    final d = b.getUint32(8, Endian.little), k = b.getUint32(12, Endian.little);
    final explained = b.getFloat64(16, Endian.little);
    if (d == 0 || k == 0 || k > d || bytes.length != _headerBytes + 8 * (d + k + k * d)) {
      throw FormatException('style projector blob of ${bytes.length} bytes does not match ${k}x$d');
    }
    var o = _headerBytes;
    Float64List read(int n) {
      final v = Float64List(n);
      for (var i = 0; i < n; i++, o += 8) {
        v[i] = b.getFloat64(o, Endian.little);
      }
      return v;
    }

    final mean = read(d), eig = read(k), comps = read(k * d);
    return StyleProjector(Pca(mean: mean, components: comps, eigenvalues: eig, explainedVariance: explained));
  }

  static const int defaultDims = 64;
  static const int _magic = 0x4350584f; // "OXPC"
  static const int _version = 1;
  static const int _headerBytes = 24;

  final Pca pca;

  int get inputDims => pca.inputDims;
  int get outputDims => pca.outputDims;

  /// Projects a backbone embedding to the style vector.
  Float32List project(List<double> backbone) => pca.project(backbone);

  /// Serialized parameters (for the settings table): header `"OXPC"`, version, d, k, explained variance, then
  /// float64 little-endian mean[d], eigenvalues[k], components[k×d] (≈ 660 KB for 64×1280).
  Uint8List toBytes() {
    final d = inputDims, k = outputDims;
    final b = ByteData(_headerBytes + 8 * (d + k + k * d))
      ..setUint32(0, _magic, Endian.little)
      ..setUint32(4, _version, Endian.little)
      ..setUint32(8, d, Endian.little)
      ..setUint32(12, k, Endian.little)
      ..setFloat64(16, pca.explainedVariance, Endian.little);
    var o = _headerBytes;
    for (final list in [pca.mean, pca.eigenvalues, pca.components]) {
      for (final v in list) {
        b.setFloat64(o, v, Endian.little);
        o += 8;
      }
    }
    return b.buffer.asUint8List();
  }
}
