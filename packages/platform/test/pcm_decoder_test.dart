import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

Uint8List _le(List<double> v) {
  final b = ByteData(v.length * 4);
  for (var i = 0; i < v.length; i++) {
    b.setFloat32(i * 4, v[i], Endian.little);
  }
  return b.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel(PcmDecoderPlatform.channelName);
  final calls = <MethodCall>[];
  Object? Function(MethodCall) reply = (_) => null;

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return reply(call);
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('decode sends the window and parses interleaved floats', () async {
    reply = (_) => {
      'pcm': _le([0.5, -0.5, 0.25, -0.25]),
      'sampleRate': 44100,
      'channels': 2,
    };
    final PcmDecoderPort decoder = PcmDecoderPlatform();
    final pcm = await decoder.decode('/m/a.flac', startMs: 30000, durationMs: 10000);
    expect(calls.single.method, 'decode');
    expect(calls.single.arguments, {'path': '/m/a.flac', 'startMs': 30000, 'durationMs': 10000});
    expect(pcm.samples, [0.5, -0.5, 0.25, -0.25]);
    expect(pcm.sampleRate, 44100);
    expect(pcm.channels, 2);
    expect(pcm.frames, 2);
    expect(PcmDecoderPlatform.maxDurationMs, 12000);
  });

  test('the decoded format (encoding, repaired samples) is parsed for the analysis log', () async {
    reply = (_) => {
      'pcm': _le([0.5, 0.25]),
      'sampleRate': 96000,
      'channels': 1,
      'encoding': 'PCM_24BIT_PACKED',
      'nonFinite': 3,
    };
    final pcm = await PcmDecoderPlatform().decode('/m/a.flac', startMs: 0, durationMs: 1000);
    expect(pcm.encoding, 'PCM_24BIT_PACKED');
    expect(pcm.nonFinite, 3);
    expect(pcm.format, '96000 Hz, 1 ch, PCM_24BIT_PACKED, 3 non-finite samples');
  });

  test('floatsOf: aligned view, unaligned copy, Float32List, junk', () {
    final aligned = _le([1, 2, 3]);
    final view = PcmDecoderPlatform.floatsOf(aligned);
    expect(view, [1, 2, 3]);
    aligned.setAll(0, _le([9]));
    expect(view[0], 9, reason: 'a view, not a copy');

    final padded = Uint8List(13)..setAll(1, _le([0.5, -1, 2]));
    final unaligned = Uint8List.sublistView(padded, 1);
    final copy = PcmDecoderPlatform.floatsOf(unaligned);
    expect(copy, [0.5, -1, 2]);
    padded.setAll(1, _le([9]));
    expect(copy[0], 0.5, reason: 'a copy');

    final f = Float32List.fromList([0.1]);
    expect(identical(PcmDecoderPlatform.floatsOf(f), f), isTrue);
    expect(PcmDecoderPlatform.floatsOf(null), isEmpty);
  });

  test('native errors become PcmDecodeException', () async {
    reply = (_) => throw PlatformException(code: 'unsupported', message: 'No audio track');
    final decoder = PcmDecoderPlatform(channel: channel);
    await expectLater(
      decoder.decode('/a.opus', startMs: 0, durationMs: 1000),
      throwsA(
        isA<PcmDecodeException>()
            .having((e) => e.code, 'code', 'unsupported')
            .having((e) => e.message, 'message', 'No audio track')
            .having((e) => e.path, 'path', '/a.opus'),
      ),
    );
    reply = (_) => throw PlatformException(code: 'timeout');
    await expectLater(
      decoder.decode('/b', startMs: 0, durationMs: 1),
      throwsA(isA<PcmDecodeException>().having((e) => e.message, 'message', 'timeout')),
    );
  });

  test('null or malformed results throw', () async {
    final decoder = PcmDecoderPlatform();
    reply = (_) => null;
    await expectLater(
      decoder.decode('/a', startMs: 0, durationMs: 1),
      throwsA(isA<PcmDecodeException>().having((e) => e.message, 'message', 'no result')),
    );
    reply = (_) => {'pcm': Uint8List(0), 'sampleRate': '44100', 'channels': 2};
    await expectLater(
      decoder.decode('/a', startMs: 0, durationMs: 1),
      throwsA(isA<PcmDecodeException>().having((e) => e.code, 'code', 'decode_failed')),
    );
    expect(const PcmDecodeException('/a', 'timeout', 'slow').toString(), 'PcmDecodeException(timeout, /a: slow)');
  });

  test('decodeWindows sends all windows and options, parses each result in order', () async {
    reply = (_) => [
      {
        'pcm': _le([0.5]),
        'sampleRate': 16000,
        'channels': 1,
      },
      {
        'pcm': _le([0.25, 0.75]),
        'sampleRate': 16000,
        'channels': 1,
      },
    ];
    final out = await PcmDecoderPlatform().decodeWindows(
      '/m/a.mp3',
      const [PcmWindowRequest(startMs: 1000, durationMs: 10000), PcmWindowRequest(startMs: 5000, durationMs: 10000)],
      mono: true,
      targetSampleRate: 16000,
    );
    expect(calls.single.method, 'decodeWindows');
    expect(calls.single.arguments, {
      'path': '/m/a.mp3',
      'windows': [
        {'startMs': 1000, 'durationMs': 10000},
        {'startMs': 5000, 'durationMs': 10000},
      ],
      'mono': true,
      'targetSampleRate': 16000,
    });
    expect(out.map((p) => p.samples.toList()), [
      [0.5],
      [0.25, 0.75],
    ]);
    expect(out.first.sampleRate, 16000);
    expect(out.first.channels, 1);
  });

  test('decodeWindows defaults and error paths', () async {
    final decoder = PcmDecoderPlatform();
    reply = (_) => [
      {
        'pcm': _le([1]),
        'sampleRate': 44100,
        'channels': 2,
      },
    ];
    await decoder.decodeWindows('/a', const [PcmWindowRequest(startMs: 0, durationMs: 1)]);
    expect((calls.single.arguments as Map)['mono'], false);
    expect((calls.single.arguments as Map)['targetSampleRate'], 0);

    reply = (_) => throw PlatformException(code: 'timeout', message: 'slow');
    await expectLater(
      decoder.decodeWindows('/a', const [PcmWindowRequest(startMs: 0, durationMs: 1)]),
      throwsA(isA<PcmDecodeException>().having((e) => e.code, 'code', 'timeout')),
    );
    reply = (_) => throw PlatformException(code: 'unsupported');
    await expectLater(
      decoder.decodeWindows('/a', const [PcmWindowRequest(startMs: 0, durationMs: 1)]),
      throwsA(isA<PcmDecodeException>().having((e) => e.message, 'message', 'unsupported')),
    );

    reply = (_) => null;
    await expectLater(
      decoder.decodeWindows('/a', const [PcmWindowRequest(startMs: 0, durationMs: 1)]),
      throwsA(isA<PcmDecodeException>().having((e) => e.message, 'message', 'no result')),
    );
    reply = (_) => [];
    await expectLater(
      decoder.decodeWindows('/a', const [PcmWindowRequest(startMs: 0, durationMs: 1)]),
      throwsA(isA<PcmDecodeException>()),
    );
    reply = (_) => ['junk'];
    await expectLater(
      decoder.decodeWindows('/a', const [PcmWindowRequest(startMs: 0, durationMs: 1)]),
      throwsA(isA<PcmDecodeException>().having((e) => e.message, 'message', 'no result')),
    );
  });
}
