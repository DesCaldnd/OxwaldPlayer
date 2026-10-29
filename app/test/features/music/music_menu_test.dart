import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';
import 'music_harness.dart';

/// Opens the ⋮ menu of the row titled [title].
Future<void> openMenu(WidgetTester tester, String title) async {
  final row = find.ancestor(of: find.text(title), matching: find.byType(TrackTile));
  await tester.tap(find.descendant(of: row, matching: find.byType(AppIconButton)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('menu shows track header and all actions', (tester) async {
    final h = MusicHarness();
    await h.pump(tester);
    await openMenu(tester, 'Время стали');
    expect(find.byType(AppBottomSheet), findsOneWidget);
    expect(find.descendant(of: find.byType(AppBottomSheet), matching: find.text('Время стали')), findsOneWidget);
    for (final label in [
      'Играть далее',
      'В конец очереди',
      'В плейлист',
      'Перейти к исполнителю',
      'Перейти к альбому',
      'Убрать лайк',
      'Скрыть',
      'Удалить файл',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('Играть далее / В конец call the facade', (tester) async {
    final h = MusicHarness();
    await h.pump(tester);
    await openMenu(tester, 'Высота');
    await tester.tap(find.text('Играть далее'));
    await tester.pumpAndSettle();
    expect(find.byType(AppBottomSheet), findsNothing);
    expect(h.playback.lastOf('playNext')!.args['trackIds'], [6]);

    await openMenu(tester, 'Высота');
    await tester.tap(find.text('В конец очереди'));
    await tester.pumpAndSettle();
    expect(h.playback.lastOf('addToEnd')!.args['trackIds'], [6]);
  });

  testWidgets('playlist / artist / album stubs invoke callbacks', (tester) async {
    final h = MusicHarness();
    await h.pump(tester);
    await openMenu(tester, 'Высота');
    await tester.tap(find.text('В плейлист'));
    await tester.pumpAndSettle();
    expect(h.addToPlaylist, [
      [6],
    ]);

    await openMenu(tester, 'Высота');
    await tester.tap(find.text('Перейти к исполнителю'));
    await tester.pumpAndSettle();
    expect(h.openedArtists, ['Северный Свет']);

    await openMenu(tester, 'Высота');
    await tester.tap(find.text('Перейти к альбому'));
    await tester.pumpAndSettle();
    expect(h.openedAlbums, [('Album', 'Северный Свет')]);
  });

  testWidgets('artist/album rows hidden when tags are empty', (tester) async {
    final h = MusicHarness(
      items: [
        TrackListItem(
          track: fakeTrack(1, title: 'Без тегов', artist: '', album: ''),
        ),
      ],
    );
    await h.pump(tester);
    expect(find.text('3:20 · не играл'), findsOneWidget);
    await openMenu(tester, 'Без тегов');
    expect(find.text('Перейти к исполнителю'), findsNothing);
    expect(find.text('Перейти к альбому'), findsNothing);
  });

  testWidgets('Лайк toggles rating and the row meta', (tester) async {
    final h = MusicHarness();
    await h.pump(tester);
    await openMenu(tester, 'Высота');
    await tester.tap(find.text('Лайк'));
    await tester.pumpAndSettle();
    expect(h.repo.ratingCalls, [(6, Rating.like)]);
    expect(find.text('Северный Свет · 4:47 · ♥'), findsOneWidget);

    await openMenu(tester, 'Высота');
    await tester.tap(find.text('Убрать лайк'));
    await tester.pumpAndSettle();
    expect(h.repo.ratingCalls.last, (6, Rating.none));
  });

  testWidgets('Скрыть hides the track; hidden filter offers to unhide', (tester) async {
    final h = MusicHarness();
    await h.pump(tester);
    await openMenu(tester, 'Высота');
    await tester.tap(find.text('Скрыть'));
    await tester.pumpAndSettle();
    expect(h.repo.hiddenCalls.single.$1, [6]);
    expect(h.repo.hiddenCalls.single.$2, isTrue);
    expect(find.text('Высота'), findsNothing);

    await tester.tap(find.byWidgetPredicate((w) => w is AppIconButton && w.semanticLabel == 'Сортировка'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Скрытые'));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(AppBottomSheet))).pop();
    await tester.pumpAndSettle();
    await openMenu(tester, 'Высота');
    await tester.tap(find.text('Вернуть из скрытых'));
    await tester.pumpAndSettle();
    expect(h.repo.hiddenCalls.last.$1, [6]);
    expect(h.repo.hiddenCalls.last.$2, isFalse);
  });

  testWidgets('Удалить файл asks for confirmation', (tester) async {
    final h = MusicHarness();
    await h.pump(tester);
    await openMenu(tester, 'Высота');
    await tester.tap(find.text('Удалить файл'));
    await tester.pumpAndSettle();
    expect(find.text('Удалить 1 файл?'), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(h.repo.deleteCalls, isEmpty);
    expect(find.byType(AppBottomSheet), findsOneWidget);

    await tester.tap(find.text('Удалить файл'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(h.repo.deleteCalls, [
      [6],
    ]);
    expect(find.byType(AppBottomSheet), findsNothing);
    expect(find.text('Высота'), findsNothing);
  });
}
