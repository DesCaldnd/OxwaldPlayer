import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/music/music_providers.dart';
import 'package:oxwald_app/features/music/alphabet.dart';
import 'package:oxwald_app/features/music/music_selection.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../helpers.dart';
import 'music_harness.dart';

Future<void> _select(WidgetTester tester, List<String> titles) async {
  await tester.longPress(find.text(titles.first));
  await tester.pumpAndSettle();
  for (final t in titles.skip(1)) {
    await tester.tap(find.text(t));
    await tester.pumpAndSettle();
  }
}

Future<void> _action(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(MusicSelectionActions), matching: find.text(label)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('long press enters selection; toggling and count', (tester) async {
    final h = MusicHarness();
    await h.pump(tester, size: const Size(390, 1400));
    await _select(tester, ['Вниз по течению', 'Вечерний трамвай', 'Время стали', 'Выход есть']);
    expect(find.text('Выбрано: 4'), findsOneWidget);
    expect(find.text('Музыка'), findsNothing);
    expect(find.byType(AlphabetIndex), findsNothing);
    final checked = tester.widgetList<AppCheckbox>(find.byType(AppCheckbox)).where((c) => c.value).length;
    expect(checked, 4);
    // Tapping in selection mode toggles instead of playing.
    await tester.tap(find.text('Выход есть'));
    await tester.pumpAndSettle();
    expect(find.text('Выбрано: 3'), findsOneWidget);
    expect(h.playback.callsOf('playTracks'), isEmpty);
    // Menu buttons are gone while selecting.
    expect(findIconButton('Действия с треком'), findsNothing);
  });

  testWidgets('select all, cancel and back', (tester) async {
    final h = MusicHarness();
    await h.pump(tester, size: const Size(390, 1400));
    await _select(tester, ['Высота']);
    await tester.tap(find.text('Все').last);
    await tester.pumpAndSettle();
    expect(find.text('Выбрано: 10'), findsOneWidget);

    await tester.tap(findIconButton('Отменить выбор'));
    await tester.pumpAndSettle();
    expect(find.text('Музыка'), findsOneWidget);

    await _select(tester, ['Высота']);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Музыка'), findsOneWidget);
    expect(h.container.read(musicSelectionProvider), isEmpty);

    // Unchecking the last row also ends selection.
    await _select(tester, ['Высота']);
    await tester.tap(find.text('Высота'));
    await tester.pumpAndSettle();
    expect(find.text('Музыка'), findsOneWidget);
  });

  testWidgets('Играть plays the selection in list order', (tester) async {
    final h = MusicHarness();
    await h.pump(tester, size: const Size(390, 1400));
    await _select(tester, ['Высота', 'Вечерний трамвай']);
    await _action(tester, 'Играть');
    final call = h.playback.lastOf('playTracks')!;
    expect(call.args['trackIds'], [1, 6]);
    expect(call.args['startIndex'], 0);
    expect(find.text('Музыка'), findsOneWidget);
  });

  testWidgets('Далее / В конец', (tester) async {
    final h = MusicHarness();
    await h.pump(tester, size: const Size(390, 1400));
    await _select(tester, ['Высота', 'Вьюга']);
    await _action(tester, 'Далее');
    expect(h.playback.lastOf('playNext')!.args['trackIds'], [6, 7]);

    await _select(tester, ['Вьюга']);
    await _action(tester, 'В конец');
    expect(h.playback.lastOf('addToEnd')!.args['trackIds'], [7]);
  });

  testWidgets('В плейлист / Теги call stub callbacks', (tester) async {
    final h = MusicHarness();
    await h.pump(tester, size: const Size(390, 1400));
    await _select(tester, ['Высота', 'Вьюга']);
    await _action(tester, 'В плейлист');
    expect(h.addToPlaylist, [
      [6, 7],
    ]);
    await _select(tester, ['Вьюга']);
    await _action(tester, 'Теги');
    expect(h.editTags, [
      [7],
    ]);
  });

  testWidgets('Лайк and Скрыть', (tester) async {
    final h = MusicHarness();
    await h.pump(tester, size: const Size(390, 1400));
    await _select(tester, ['Высота', 'Вьюга']);
    await _action(tester, 'Лайк');
    expect(h.repo.ratingCalls, [(6, Rating.like), (7, Rating.like)]);

    await _select(tester, ['Высота', 'Вьюга']);
    await _action(tester, 'Скрыть');
    expect(h.repo.hiddenCalls.single.$1, [6, 7]);
    expect(h.repo.hiddenCalls.single.$2, isTrue);
    expect(find.text('Высота'), findsNothing);
  });

  testWidgets('Удалить confirms with a plural title', (tester) async {
    final h = MusicHarness();
    await h.pump(tester, size: const Size(390, 1400));
    await _select(tester, ['Высота', 'Вьюга']);
    await _action(tester, 'Удалить');
    expect(find.text('Удалить 2 файла?'), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(h.repo.deleteCalls, isEmpty);
    expect(find.text('Выбрано: 2'), findsOneWidget);

    await _action(tester, 'Удалить');
    await tester.tap(find.widgetWithText(TextButton, 'Удалить'));
    await tester.pumpAndSettle();
    expect(h.repo.deleteCalls, [
      [6, 7],
    ]);
    expect(find.text('Музыка'), findsOneWidget);
  });

  testWidgets('hidden filter turns Скрыть into unhide', (tester) async {
    final h = MusicHarness();
    await h.pump(tester, size: const Size(390, 1400));
    h.container.read(musicQueryProvider.notifier).setFilter(TrackFilterKind.hidden);
    await h.repo.setHidden([6], true);
    await tester.pumpAndSettle();
    await _select(tester, ['Высота']);
    await _action(tester, 'Вернуть из скрытых');
    expect(h.repo.hiddenCalls.last.$1, [6]);
    expect(h.repo.hiddenCalls.last.$2, isFalse);
  });
}
