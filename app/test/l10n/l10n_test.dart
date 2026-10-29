import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/l10n/l10n.dart';

import '../helpers.dart';

void main() {
  test('supports ru (first/default) and en', () {
    expect(AppLocalizations.supportedLocales.first, const Locale('ru'));
    expect(AppLocalizations.supportedLocales, contains(const Locale('en')));
  });

  test('ru strings', () async {
    final l = await loadL10n('ru');
    expect(l.musicTitle, 'Музыка');
    expect(l.navMe, 'Я');
    expect(l.queueAddedByYou(2), 'ДОБАВЛЕНО ВАМИ · 2');
    expect(l.selectionCount(4), 'Выбрано: 4');
    expect(l.commonNextWithTitle('Высота'), 'Следующий: Высота');
  });

  test('en strings', () async {
    final l = await loadL10n('en');
    expect(l.musicTitle, 'Music');
    expect(l.navDiscover, 'Discover');
    expect(l.queueAddedByYou(2), 'ADDED BY YOU · 2');
  });

  test('ru plurals: one / few / many', () async {
    final l = await loadL10n('ru');
    expect(l.commonTracks(1), '1 трек');
    expect(l.commonTracks(41), '41 трек');
    expect(l.commonTracks(24), '24 трека');
    expect(l.commonTracks(12), '12 треков');
    expect(l.commonTracks(0), '0 треков');
    // Thousands use a (non-breaking) space separator.
    expect(l.commonTracks(4830).replaceAll(' ', ' '), '4 830 треков');
    expect(l.commonAlbums(3), '3 альбома');
    expect(l.commonAlbums(386), '386 альбомов');
    expect(l.commonFolders(8), '8 папок');
    expect(l.commonBooks(7), '7 книг');
    expect(l.commonEvents(18420).replaceAll(' ', ' '), '18 420 событий');
    expect(l.tagEditorSaveToFiles(4), 'Сохранить в 4 файла');
    expect(l.playerWaveSource(3), 'по 3 вашим трекам');
    expect(l.playerWaveSource(1), 'по 1 вашему треку');
    expect(l.trackStatsQuickSkipsLabel(3), 'быстрых пропуска');
    expect(l.statsPlaysLabel(712), 'прослушиваний');
    expect(l.bookPlayerBack(15), 'Назад 15 секунд');
    expect(l.commonDaysAgo(3), '3 дня назад');
    expect(l.discoverReasonHaveAlbums(2, 3), 'У вас 2 из 3 альбомов');
  });

  test('en plurals', () async {
    final l = await loadL10n('en');
    expect(l.commonTracks(1), '1 track');
    expect(l.commonTracks(4830), '4,830 tracks');
    expect(l.tagEditorAndMore(2), 'and 2 more tracks');
    expect(l.bookPlayerForward(30), 'Forward 30 seconds');
  });

  test('composed messages', () async {
    final l = await loadL10n('ru');
    final summary = l.musicSummary(l.commonTracks(4830), 312);
    expect(summary.replaceAll(' ', ' '), '4 830 треков · 312 ч');
    expect(
      l.commonMetaJoin(l.commonAlbums(3), l.commonTracks(41)),
      '3 альбома · 41 трек',
    );
  });

  testWidgets('context.l10n resolves inside the tree', (tester) async {
    late String title;
    await pumpApp(
      tester,
      Builder(
        builder: (context) {
          title = context.l10n.playlistsTitle;
          return const SizedBox();
        },
      ),
      locale: const Locale('en'),
    );
    expect(title, 'Playlists');
  });
}
