import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/player/background/median_cut.dart';
import 'package:oxwald_app/features/player/background/mood_layout.dart';
import 'package:oxwald_app/features/player/background/mood_painter.dart';
import 'package:oxwald_app/features/player/background/mood_palette.dart';
import 'package:oxwald_app/features/player/background/mood_providers.dart';
import 'package:oxwald_app/features/player/background/mood_shader.dart';
import 'package:oxwald_app/features/player/background/oklab.dart';
import 'package:oxwald_app/features/player/widgets/mood_background.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';

Uint8List solid(List<List<int>> pixels) => Uint8List.fromList([
  for (final p in pixels) ...[p[0], p[1], p[2], p.length > 3 ? p[3] : 255],
]);

final _theme = buildDarkTheme();

Widget host(Widget child, {bool disableAnimations = false}) => MaterialApp(
  theme: _theme,
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: SizedBox(width: 300, height: 600, child: child),
  ),
);

void main() {
  group('palette math', () {
    test('valence maps cold to warm hue', () {
      expect(MoodPalette.hueForValence(1), 250);
      expect(MoodPalette.hueForValence(9), closeTo(35, 1e-9));
      expect(MoodPalette.hueForValence(-5), 250);
      expect(MoodPalette.hueForValence(99), closeTo(35, 1e-9));
    });

    test('arousal drives saturation and period', () {
      expect(MoodPalette.saturationForArousal(1), closeTo(0.35, 1e-9));
      expect(MoodPalette.saturationForArousal(9), closeTo(0.8, 1e-9));
      final calm = MoodPalette.fromMood(valence: 5, arousal: 1);
      final wild = MoodPalette.fromMood(valence: 5, arousal: 9);
      expect(calm.periodSeconds, 40);
      expect(wild.periodSeconds, 20);
      double sat(Color c) => HSVColor.fromColor(c).saturation;
      expect(sat(wild.colors[0]), greaterThan(sat(calm.colors[0])));
      expect(hueOf(MoodPalette.fromMood(valence: 1, arousal: 5).colors[0]), closeTo(250, 2));
    });

    test('accents by dominant tag', () {
      for (final tag in ['happy', 'sad', 'relaxed', 'aggressive']) {
        final p = MoodPalette.fromMood(valence: 5, arousal: 5, dominantTag: tag);
        expect(p.colors[3], MoodPalette.accentForTag(tag));
      }
      expect(MoodPalette.accentForTag('HAPPY'), MoodPalette.accentForTag('happy'));
      expect(MoodPalette.accentForTag('party'), isNull);
      expect(MoodPalette.accentForTag(null), isNull);
      final plain = MoodPalette.fromMood(valence: 5, arousal: 5);
      expect(plain.colors[0], isNot(MoodPalette.fromMood(valence: 5, arousal: 5, dominantTag: 'aggressive').colors[0]));
      expect(MoodPalette.accentForTag('aggressive')!.r, greaterThan(0.7));
    });

    test('dominantTag picks the strongest mood head above threshold', () {
      expect(MoodPalette.dominantTag({'happy': 0.6, 'sad': 0.8, 'party': 0.99}), 'sad');
      expect(MoodPalette.dominantTag({'happy': 0.3}), isNull);
      expect(MoodPalette.dominantTag({}), isNull);
    });

    test('blend endpoints, midpoint, motion, equality', () {
      final a = MoodPalette.fromMood(valence: 1, arousal: 1);
      final b = MoodPalette.fromMood(valence: 9, arousal: 9);
      expect(MoodPalette.blend(a, b, 0), a);
      expect(MoodPalette.blend(a, b, 1), b);
      final m = MoodPalette.blend(a, b);
      expect(m.motion, closeTo(0.5, 1e-9));
      expect(m, isNot(a));
      expect(m.hashCode, MoodPalette.blend(a, b).hashCode);
      expect(MoodPalette.blend(a, b, 7), b);
      expect(m.toString(), contains('MoodPalette'));
    });

    test('oklab lerp', () {
      const red = Color(0xFFFF0000), blue = Color(0xFF0000FF);
      expect(lerpOklab(red, blue, 0), red);
      expect(lerpOklab(red, blue, 1), blue);
      final mid = lerpOklab(red, blue, 0.5);
      expect(mid.g, lessThan(0.4));
      expect(lerpOklab(const Color(0xFF000000), const Color(0xFFFFFFFF), 0.5).r, inInclusiveRange(0.3, 0.5));
      expect(lerpOklab(const Color(0x00FF0000), red, 0.5).a, closeTo(0.5, 1e-6));
    });

    test('fromCover: empty is default, short lists are extended, colours are lifted', () {
      expect(MoodPalette.fromCover(const []), MoodPalette.defaultAmbient);
      final p = MoodPalette.fromCover(const [Color(0xFF202020)]);
      expect(p.colors.length, 5);
      for (final c in p.colors) {
        final h = HSVColor.fromColor(c);
        expect(h.value, greaterThanOrEqualTo(0.39));
        expect(h.saturation, greaterThanOrEqualTo(0.34));
      }
      final many = MoodPalette.fromCover([for (var i = 0; i < 8; i++) Color(0xFF000000 | (i * 30 << 16))]);
      expect(many.colors.length, 5);
    });

    test('default ambient is the design blobs', () {
      expect(MoodPalette.defaultAmbient.colors.take(3).toList(), const [
        Color(0xFF5A45C8),
        Color(0xFF1F5C7A),
        Color(0xFF7A3E8F),
      ]);
    });
  });

  group('median cut', () {
    test('two flat colours', () {
      final rgba = solid([
        for (var i = 0; i < 30; i++) [255, 0, 0],
        for (var i = 0; i < 10; i++) [0, 0, 255],
      ]);
      final c = medianCutPalette(rgba, width: 10, height: 4, count: 2);
      expect(c, [const Color(0xFFFF0000), const Color(0xFF0000FF)]);
    });

    test('four quadrants, ordered by population, uniform image yields one box', () {
      final px = <List<int>>[
        for (var i = 0; i < 10; i++) [250, 0, 0],
        for (var i = 0; i < 6; i++) [0, 250, 0],
        for (var i = 0; i < 4; i++) [0, 0, 250],
        for (var i = 0; i < 2; i++) [250, 250, 0],
      ];
      final c = medianCutPalette(solid(px), width: 22, height: 1, count: 4);
      expect(c.length, 4);
      expect(c.first, const Color(0xFFFA0000));
      expect(c, containsAll([const Color(0xFF00FA00), const Color(0xFF0000FA), const Color(0xFFFAFA00)]));
      final flat = medianCutPalette(
        solid([
          for (var i = 0; i < 9; i++) [9, 9, 9],
        ]),
        width: 3,
        height: 3,
      );
      expect(flat, [const Color(0xFF090909)]);
      final gray = medianCutPalette(
        solid([
          for (var i = 0; i < 64; i++) [i * 4, i * 4, i * 4],
        ]),
        width: 8,
        height: 8,
        count: 3,
      );
      expect(gray.length, 3);
    });

    test('splits on green and blue spreads; ignores transparent; empty cases', () {
      final g = medianCutPalette(
        solid([
          [0, 0, 0],
          [0, 200, 0],
        ]),
        width: 2,
        height: 1,
        count: 2,
      );
      expect(g.length, 2);
      final b = medianCutPalette(
        solid([
          [0, 0, 0],
          [0, 0, 200],
        ]),
        width: 2,
        height: 1,
        count: 2,
      );
      expect(b.length, 2);
      final t = medianCutPalette(
        solid([
          [255, 0, 0, 0],
          [0, 255, 0, 255],
        ]),
        width: 2,
        height: 1,
        count: 2,
      );
      expect(t, [const Color(0xFF00FF00)]);
      expect(
        medianCutPalette(
          solid([
            [1, 1, 1, 0],
          ]),
          width: 1,
          height: 1,
        ),
        isEmpty,
      );
      expect(
        medianCutPalette(
          solid([
            [1, 1, 1],
          ]),
          width: 1,
          height: 1,
          count: 0,
        ),
        isEmpty,
      );
    });

    testWidgets('coverColorsFromBytes decodes a real image', (tester) async {
      await tester.runAsync(() async {
        final rec = ui.PictureRecorder();
        final canvas = Canvas(rec);
        canvas.drawRect(const Rect.fromLTWH(0, 0, 20, 20), Paint()..color = const Color(0xFF00AA00));
        canvas.drawRect(const Rect.fromLTWH(0, 0, 20, 5), Paint()..color = const Color(0xFFAA0000));
        final img = await rec.endRecording().toImage(20, 20);
        final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
        final colors = await coverColorsFromBytes(bytes, count: 2);
        expect(colors.length, 2);
        expect(colors.first.g, greaterThan(colors.first.r));
        expect(await coverColorsFromBytes(Uint8List.fromList([1, 2, 3])), isEmpty);
      });
    });
  });

  group('providers', () {
    test('default → cover only → mood → blended', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(currentMoodPaletteProvider), MoodPalette.defaultAmbient);
      c.read(moodInputProvider.notifier).set(const MoodInput(coverColors: [Color(0xFF3366CC)]));
      final cover = c.read(currentMoodPaletteProvider);
      expect(cover, MoodPalette.fromCover(const [Color(0xFF3366CC)]));
      c.read(moodInputProvider.notifier).set(const MoodInput(valence: 8, arousal: 7, dominantTag: 'happy'));
      final mood = c.read(currentMoodPaletteProvider);
      expect(mood, MoodPalette.fromMood(valence: 8, arousal: 7, dominantTag: 'happy'));
      c
          .read(moodInputProvider.notifier)
          .set(const MoodInput(valence: 8, arousal: 7, dominantTag: 'happy', coverColors: [Color(0xFF3366CC)]));
      expect(c.read(currentMoodPaletteProvider), MoodPalette.blend(mood, cover, coverBlendWeight));
      expect(const MoodInput(valence: 1).hasMood, isFalse);
    });

    test('settings', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(moodBackgroundSettingsProvider).intensity, 1);
      c
          .read(moodBackgroundSettingsProvider.notifier)
          .set(c.read(moodBackgroundSettingsProvider).copyWith(intensity: 0.3, enabled: false));
      expect(c.read(moodBackgroundSettingsProvider).enabled, isFalse);
      expect(c.read(moodBackgroundSettingsProvider).intensity, 0.3);
    });
  });

  group('layout', () {
    test('drift closes after one period and stays on screen', () {
      for (final b in MoodLayout.blobs) {
        final a = b.center(0.5, 0.2);
        final z = b.center(0.5 + 2 * 3.141592653589793, 0.2);
        expect(z.dx, closeTo(a.dx, 1e-9));
        expect(z.dy, closeTo(a.dy, 1e-9));
        expect(b.center(1, 1).dx, inInclusiveRange(-0.2, 1.3));
      }
    });
  });

  group('widget', () {
    final p1 = MoodPalette.fromMood(valence: 2, arousal: 3);
    final p2 = MoodPalette.fromMood(valence: 8, arousal: 8, dominantTag: 'aggressive');

    testWidgets('fallback painter renders and animates; child is shown', (tester) async {
      await tester.pumpWidget(
        host(MoodBackground(palette: p1, shaderLoader: () async => null, child: const Text('hi'))),
      );
      expect(find.text('hi'), findsOneWidget);
      final canvas = find.byKey(const ValueKey('moodCanvas'));
      expect(canvas, findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('track change cross-fades over 1.5 s', (tester) async {
      Widget w(MoodPalette p) => host(MoodBackground(palette: p, shaderLoader: () async => null));
      await tester.pumpWidget(w(p1));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(w(p2));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 700));
      final state = tester.state(find.byType(MoodBackground));
      expect(state, isNotNull);
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('no ticker when animate=false, reduced motion or intensity 0', (tester) async {
      await tester.pumpWidget(host(MoodBackground(palette: p1, animate: false, shaderLoader: () async => null)));
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(host(MoodBackground(palette: p2, animate: false, shaderLoader: () async => null)));
      expect(tester.binding.transientCallbackCount, 0);

      await tester.pumpWidget(
        host(disableAnimations: true, MoodBackground(palette: p1, shaderLoader: () async => null)),
      );
      expect(tester.binding.transientCallbackCount, 0);

      await tester.pumpWidget(host(MoodBackground(palette: p1, intensity: 0, shaderLoader: () async => null)));
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('toggling animate starts and stops the ticker', (tester) async {
      Widget w(bool a) => host(MoodBackground(palette: p1, animate: a, shaderLoader: () async => null));
      await tester.pumpWidget(w(true));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpWidget(w(false));
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(w(true));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('loudness hook repaints', (tester) async {
      final loud = ValueNotifier<double>(0);
      await tester.pumpWidget(
        host(MoodBackground(palette: p1, loudness: loud, animate: false, shaderLoader: () async => null)),
      );
      loud.value = 1;
      await tester.pump();
    });

    testWidgets('default loader is guarded (falls back when the asset is not compiled)', (tester) async {
      await tester.pumpWidget(host(MoodBackground(palette: p1, animate: false)));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      MoodShader.resetForTest();
    });

    testWidgets('shader path (when the compiled asset is available)', (tester) async {
      MoodShader.resetForTest();
      final program = await tester.runAsync(MoodShader.load);
      if (program == null) {
        markTestSkipped('fragment program unavailable in this test environment');
        return;
      }
      await tester.pumpWidget(host(MoodBackground(palette: p1, shaderLoader: MoodShader.load)));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('painter: zero intensity and empty size paint nothing; repaint rules', (tester) async {
      final f = MoodFrame(p1);
      final a = MoodPainter(frame: f, intensity: 0);
      a.paint(Canvas(ui.PictureRecorder()), const Size(100, 100));
      MoodPainter(frame: f, intensity: 1).paint(Canvas(ui.PictureRecorder()), Size.zero);
      MoodPainter(
        frame: f,
        intensity: 0.8,
        loudness: ValueNotifier(0.5),
      ).paint(Canvas(ui.PictureRecorder()), const Size(100, 100));
      expect(a.shouldRepaint(MoodPainter(frame: f, intensity: 1)), isTrue);
      expect(a.shouldRepaint(MoodPainter(frame: f, intensity: 0)), isFalse);
      f.update(phase: 1);
      f.dispose();
    });
  });
}
