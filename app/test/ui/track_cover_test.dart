import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/cover_image_cache.dart';
import 'package:oxwald_app/ui/widgets/cover_art.dart';
import 'package:oxwald_app/ui/widgets/track_cover.dart';

import '../helpers.dart';

void main() {
  late Completer<String?> gate;
  late CoverImageCache cache;
  late List<String> calls;

  setUp(() {
    gate = Completer();
    calls = [];
    cache = CoverImageCache(
      extract: (path, {int maxPx = 512}) {
        calls.add('$path@$maxPx');
        return gate.future;
      },
    );
  });

  Widget host(Widget child) => ProviderScope(
    overrides: [coverImageCacheProvider.overrideWithValue(cache)],
    child: Center(child: child),
  );

  testWidgets('placeholder, then the extracted picture; path change re-resolves; dispose cancels', (tester) async {
    final dir = Directory.systemTemp.createTempSync('cover_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    // 1x1 PNG
    final png = File('${dir.path}/c.png')
      ..writeAsBytesSync(
        Uri.parse(
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
        ).data!.contentAsBytes(),
      );
    await pumpApp(tester, host(const TrackCover(coverRef: 'embedded', audioPath: '/m/1.mp3', size: 44)));
    await tester.pump();
    expect(calls, ['/m/1.mp3@160']);
    expect(tester.widget<CoverArt>(find.byType(CoverArt)).image, isNull);
    await tester.runAsync(() async {
      gate.complete(png.path);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();
    final image = tester.widget<CoverArt>(find.byType(CoverArt)).image;
    expect(image, isA<ResizeImage>());
    expect(tester.widget<CoverArt>(find.byType(CoverArt)).fadeIn, isTrue);

    // File cover: no extraction.
    await pumpApp(tester, host(TrackCover(coverRef: png.path, audioPath: '/m/2.mp3', size: 44)));
    await tester.pump();
    expect(calls, hasLength(1));
    expect(tester.widget<CoverArt>(find.byType(CoverArt)).image, isNotNull);

    // Changing the track while pending cancels the old request and asks for the new one.
    gate = Completer();
    await pumpApp(tester, host(const TrackCover(coverRef: 'embedded', audioPath: '/m/3.mp3', size: 200)));
    await tester.pump();
    await pumpApp(tester, host(const TrackCover(coverRef: 'embedded', audioPath: '/m/4.mp3', size: 200)));
    await tester.pump();
    expect(calls.skip(1), ['/m/3.mp3@512', '/m/4.mp3@512']);
    await pumpApp(tester, host(const SizedBox()));
    expect(cache.queued, 0);
  });
}
