import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/music/alphabet.dart';
import 'package:oxwald_app/features/music/music_root_header.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';

import '../../fakes/fakes.dart';
import 'music_harness.dart';

/// In the fake repository's (code-point) order: digits, Latin, Cyrillic.
const _alphabet = [
  '#', 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'А', 'Б', 'В', 'Г', 'Д', 'Е', 'Ж', 'З', 'И', 'К', 'Л', //
  'М', 'Н', 'О', 'П', 'Р', 'С', 'Т', 'У', 'Ф', 'Х', 'Ц', 'Ч', 'Ш', 'Э', 'Ю', 'Я',
];

/// [count] rows spread evenly over [_alphabet], already in title order.
List<TrackListItem> _bigLibrary(int count) {
  final perLetter = (count / _alphabet.length).ceil();
  return [
    for (var i = 0; i < count; i++)
      TrackListItem(
        track: fakeTrack(
          i + 1,
          title:
              '${_alphabet[i ~/ perLetter] == '#' ? '0' : _alphabet[i ~/ perLetter]} ${i.toString().padLeft(6, '0')}',
        ),
        plays: 1,
      ),
  ];
}

/// Bottom edge of the header while it is on screen, else the top of the viewport.
double _contentTop(WidgetTester tester) {
  final header = find.byType(MusicRootHeader);
  return header.evaluate().isEmpty ? 0 : math.max(0, tester.getRect(header).bottom);
}

String _firstVisibleTitle(WidgetTester tester) {
  final listTop = _contentTop(tester);
  final tiles = find.byType(TrackTile);
  final visible = tiles.evaluate().where((e) {
    final box = e.renderObject! as RenderBox;
    return box.localToGlobal(Offset.zero).dy + box.size.height > listTop + 4;
  });
  return (visible.first.widget as TrackTile).title;
}

Offset _letterCenter(WidgetTester tester, String letter) =>
    tester.getCenter(find.descendant(of: find.byType(AlphabetIndex), matching: find.text(letter)));

void main() {
  testWidgets('20 000 rows: tap and drag on the index jump to the first item of a letter', (tester) async {
    final items = _bigLibrary(20000);
    final h = MusicHarness(items: items, counts: const LibraryCounts(tracks: 20000, totalMs: 1, analyzed: 20000));
    final sw = Stopwatch()..start();
    await h.pump(tester);
    expect(tester.takeException(), isNull);
    // Only the visible rows are built.
    expect(find.byType(TrackTile).evaluate().length, lessThan(40));

    final headerHeight = tester.getSize(find.byType(MusicRootHeader)).height;
    final index = tester.widget<AlphabetIndex>(find.byType(AlphabetIndex));
    expect(index.letters, _alphabet);
    expect(index.current, '#');

    final repo = h.repo.query(const TrackQuery());
    String firstOf(String letter) => repo.firstWhere((i) => indexLetter(i.track.title) == letter).track.title;

    await tester.tapAt(_letterCenter(tester, 'М'));
    await tester.pumpAndSettle();
    expect(_firstVisibleTitle(tester), firstOf('М'));
    expect(tester.widget<AlphabetIndex>(find.byType(AlphabetIndex)).current, 'М');

    // Drag from Б down to Я.
    final gesture = await tester.startGesture(_letterCenter(tester, 'Б'));
    await tester.pump();
    await gesture.moveTo(_letterCenter(tester, 'К'));
    await tester.pump();
    expect(_firstVisibleTitle(tester), firstOf('К'));
    await gesture.moveTo(_letterCenter(tester, 'Я'));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(_firstVisibleTitle(tester), firstOf('Я'));

    // Latin letters.
    await tester.tapAt(_letterCenter(tester, 'C'));
    await tester.pumpAndSettle();
    expect(_firstVisibleTitle(tester), firstOf('C'));

    await tester.tapAt(_letterCenter(tester, 'Я'));
    await tester.pumpAndSettle();
    expect(_firstVisibleTitle(tester), firstOf('Я'));
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable).last);

    // Manual scrolling updates the highlighted letter.
    await tester.tapAt(_letterCenter(tester, '#'));
    await tester.pumpAndSettle();
    expect(tester.widget<AlphabetIndex>(find.byType(AlphabetIndex)).current, '#');
    scrollable.position.jumpTo(
      tester.getSize(find.byType(MusicRootHeader)).height +
          4 +
          AppSizes.trackRow * repo.indexWhere((i) => i.track.title.startsWith('Д')),
    );
    await tester.pump();
    expect(tester.widget<AlphabetIndex>(find.byType(AlphabetIndex)).current, 'Д');

    sw.stop();
    expect(sw.elapsed, lessThan(const Duration(seconds: 20)));
  });

  testWidgets('index letters respect available height at large font', (tester) async {
    final h = MusicHarness(items: _bigLibrary(2000));
    await h.pump(tester, textScale: 2.0, size: const Size(360, 700));
    expect(tester.takeException(), isNull);
    final indexBox = tester.getRect(find.byType(AlphabetIndex));
    final last = tester.getRect(find.descendant(of: find.byType(AlphabetIndex), matching: find.text('Я')));
    expect(last.bottom, lessThanOrEqualTo(indexBox.bottom + 0.5));

    // Tap near the bottom edge selects the last letter.
    await tester.tapAt(Offset(indexBox.center.dx, last.center.dy));
    await tester.pumpAndSettle();
    expect(tester.widget<AlphabetIndex>(find.byType(AlphabetIndex)).current, 'Я');
  });

  testWidgets('jumping to a short last section clamps to the end', (tester) async {
    final h = MusicHarness(
      items: [
        for (var i = 0; i < 30; i++) TrackListItem(track: fakeTrack(i + 1, title: 'А ${i.toString().padLeft(2, '0')}')),
        TrackListItem(track: fakeTrack(100, title: 'Б 1')),
        TrackListItem(track: fakeTrack(101, title: 'Б 2')),
      ],
    );
    await h.pump(tester);
    await tester.tapAt(_letterCenter(tester, 'Б'));
    await tester.pumpAndSettle();
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable).last);
    expect(scrollable.position.pixels, scrollable.position.maxScrollExtent);
    expect(find.text('Б 2'), findsOneWidget);
  });

  testWidgets('no index for a single-letter list', (tester) async {
    final h = MusicHarness(
      items: [TrackListItem(track: fakeTrack(1, title: 'Один'))],
    );
    await h.pump(tester);
    expect(find.byType(AlphabetIndex), findsNothing);
  });

  testWidgets('AlphabetIndex semantics: letters are buttons', (tester) async {
    final handle = tester.ensureSemantics();
    final tapped = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: const [OxwaldTokens.dark]),
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SizedBox(
          height: 300,
          child: Align(
            alignment: Alignment.topRight,
            child: AlphabetIndex(letters: const ['А', 'Б'], current: 'Б', onLetter: tapped.add),
          ),
        ),
      ),
    );
    final node = tester.getSemantics(find.text('А'));
    expect(node.label, 'А');
    tester.semantics.tap(find.semantics.byLabel('Б'));
    expect(tapped, ['Б']);
    handle.dispose();
  });

  test('indexLetter', () {
    expect(indexLetter('ёлка'), 'Е');
    expect(indexLetter('  вьюга'), 'В');
    expect(indexLetter('alpha'), 'A');
    expect(indexLetter('1999'), '#');
    expect(indexLetter(''), '#');
    expect(indexLetter('Über'), '#');
  });
}
