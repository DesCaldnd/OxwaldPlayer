import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:oxwald_ml/oxwald_ml.dart';

/// Decoding failed natively. [code]: `bad_args`, `not_found`, `unsupported`, `timeout`, `decode_failed`.
class PcmDecodeException implements Exception {
  const PcmDecodeException(this.path, this.code, this.message);

  final String path;
  final String code;
  final String message;

  @override
  String toString() => 'PcmDecodeException($code, $path: $message)';
}

/// One window of a [PcmDecoderPlatform.decodeWindows] batch.
class PcmWindowRequest {
  const PcmWindowRequest({required this.startMs, required this.durationMs});

  final int startMs;
  final int durationMs;
}

/// [PcmDecoderPort] backed by the `oxwald/pcm` channel (MediaExtractor + MediaCodec on a native background pool).
///
/// Only the requested window is decoded; the native side caps it at [maxDurationMs]. Samples cross the channel as
/// little-endian float32 bytes and are viewed (not copied) as a [Float32List] when the buffer is 4-byte aligned.
class PcmDecoderPlatform implements PcmDecoderPort {
  PcmDecoderPlatform({MethodChannel? channel}) : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'oxwald/pcm';

  /// Longest window the native decoder returns.
  static const maxDurationMs = 12000;

  final MethodChannel _channel;

  @override
  Future<DecodedPcm> decode(String path, {required int startMs, required int durationMs}) async {
    final Map<Object?, Object?>? raw;
    try {
      raw = await _channel.invokeMapMethod<Object?, Object?>('decode', {
        'path': path,
        'startMs': startMs,
        'durationMs': durationMs,
      });
    } on PlatformException catch (e) {
      throw PcmDecodeException(path, e.code, e.message ?? e.code);
    }
    return _parse(path, raw);
  }

  /// Decodes all [windows] of [path] with one native extractor + codec (seek + flush between windows); results keep
  /// the request order. [mono] averages the channels natively and [targetSampleRate] (> 0) decimates natively with an
  /// anti-aliasing filter (never upsamples): both shrink the channel payload, and the returned [DecodedPcm] reports
  /// the actual output channels / rate.
  Future<List<DecodedPcm>> decodeWindows(
    String path,
    List<PcmWindowRequest> windows, {
    bool mono = false,
    int targetSampleRate = 0,
  }) async {
    final List<Object?>? raw;
    try {
      raw = await _channel.invokeListMethod<Object?>('decodeWindows', {
        'path': path,
        'windows': [
          for (final w in windows) {'startMs': w.startMs, 'durationMs': w.durationMs},
        ],
        'mono': mono,
        'targetSampleRate': targetSampleRate,
      });
    } on PlatformException catch (e) {
      throw PcmDecodeException(path, e.code, e.message ?? e.code);
    }
    if (raw == null || raw.length != windows.length) {
      throw PcmDecodeException(path, 'decode_failed', 'no result');
    }
    return [
      for (final r in raw) _parse(path, r is Map ? r.cast<Object?, Object?>() : null),
    ];
  }

  static DecodedPcm _parse(String path, Map<Object?, Object?>? raw) {
    if (raw == null) throw PcmDecodeException(path, 'decode_failed', 'no result');
    final sampleRate = raw['sampleRate'];
    final channels = raw['channels'];
    if (sampleRate is! int || channels is! int) {
      throw PcmDecodeException(path, 'decode_failed', 'malformed result');
    }
    final encoding = raw['encoding'], nonFinite = raw['nonFinite'];
    return DecodedPcm(
      floatsOf(raw['pcm']),
      sampleRate: sampleRate,
      channels: channels,
      encoding: encoding is String ? encoding : null,
      nonFinite: nonFinite is int ? nonFinite : 0,
    );
  }

  /// Little-endian float32 bytes (or a [Float32List]) → [Float32List]; a view when aligned, else one copy.
  static Float32List floatsOf(Object? pcm) {
    if (pcm is Float32List) return pcm;
    if (pcm is! Uint8List) return Float32List(0);
    final n = pcm.lengthInBytes ~/ 4;
    if (pcm.offsetInBytes % 4 == 0 && Endian.host == Endian.little) {
      return pcm.buffer.asFloat32List(pcm.offsetInBytes, n);
    }
    final data = ByteData.sublistView(pcm);
    return Float32List(n)..setAll(0, Iterable.generate(n, (i) => data.getFloat32(i * 4, Endian.little)));
  }
}
