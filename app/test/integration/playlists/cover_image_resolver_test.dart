import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/playlists/cover_image_resolver.dart';

void main() {
  late Directory tmp;
  late int calls;
  late CoverImageResolver resolver;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('cover_test');
    calls = 0;
    resolver = CoverImageResolver((audio) async {
      calls++;
      if (audio.contains('boom')) throw StateError('x');
      if (audio.contains('none')) return null;
      return '${tmp.path}/cover.png';
    });
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('file paths become FileImage, anything else null', () {
    final img = resolver('/a/b.jpg');
    expect(img, isA<FileImage>());
    expect((img! as FileImage).file.path, '/a/b.jpg');
    expect(resolver('embedded'), isNull);
    expect(resolver('embedded:'), isNull);
    expect(resolver('relative.jpg'), isNull);
  });

  test('embedded refs extract once and then resolve to the cached file', () async {
    final first = resolver('embedded:/m/a.mp3');
    expect(first, isA<EmbeddedCoverImage>());
    expect(first, resolver('embedded:/m/a.mp3'));
    expect(first.hashCode, resolver('embedded:/m/a.mp3').hashCode);
    expect(first, isNot(resolver('embedded:/m/b.mp3')));
    final p1 = resolver.extract('/m/a.mp3');
    final p2 = resolver.extract('/m/a.mp3');
    expect(await p1, '${tmp.path}/cover.png');
    expect(await p2, '${tmp.path}/cover.png');
    expect(await resolver.extract('/m/a.mp3'), '${tmp.path}/cover.png');
    expect(calls, 1);
    final cached = resolver('embedded:/m/a.mp3');
    expect(cached, isA<FileImage>());
    expect((cached! as FileImage).file.path, '${tmp.path}/cover.png');
  });

  test('missing covers and failures resolve to null', () async {
    expect(await resolver.extract('/m/none.mp3'), isNull);
    expect(resolver('embedded:/m/none.mp3'), isNull);
    expect(await resolver.extract('/m/boom.mp3'), isNull);
    expect(resolver('embedded:/m/boom.mp3'), isNull);
  });

  testWidgets('EmbeddedCoverImage loads the extracted picture', (tester) async {
    await tester.runAsync(() async {
      // 1x1 PNG
      final png = [
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        0x00,
        0x00,
        0x00,
        0x0D,
        0x49,
        0x48,
        0x44,
        0x52,
        0x00,
        0x00,
        0x00,
        0x01,
        0x00,
        0x00,
        0x00,
        0x01,
        0x08,
        0x06,
        0x00,
        0x00,
        0x00,
        0x1F,
        0x15,
        0xC4,
        0x89,
        0x00,
        0x00,
        0x00,
        0x0D,
        0x49,
        0x44,
        0x41,
        0x54,
        0x78,
        0x9C,
        0x63,
        0xF8,
        0xCF,
        0xC0,
        0xF0,
        0x1F,
        0x00,
        0x05,
        0x00,
        0x01,
        0xFF,
        0x89,
        0x99,
        0x3D,
        0x1D,
        0x00,
        0x00,
        0x00,
        0x00,
        0x49,
        0x45,
        0x4E,
        0x44,
        0xAE,
        0x42,
        0x60,
        0x82,
      ];
      File('${tmp.path}/cover.png').writeAsBytesSync(png);
      final image = resolver('embedded:/m/a.mp3')!;
      final stream = image.resolve(ImageConfiguration.empty);
      final done = Future<ui.Image>.sync(() {
        final c = Completer<ui.Image>();
        stream.addListener(ImageStreamListener((i, _) => c.complete(i.image), onError: (e, _) => c.completeError(e)));
        return c.future;
      });
      expect((await done).width, 1);

      final missing = resolver('embedded:/m/none.mp3');
      expect(missing, isNull);
      final failing = EmbeddedCoverImage('/m/none.mp3', () async => null);
      final s2 = failing.resolve(ImageConfiguration.empty);
      final err = Completer<Object>();
      s2.addListener(ImageStreamListener((_, _) {}, onError: (e, _) => err.complete(e)));
      expect(await err.future, isA<StateError>());
    });
  });
}
