import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/music/music_format.dart';
import 'package:oxwald_app/features/music/music_providers.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';
import '../../helpers.dart';

void main() {
  group('MusicTrackList', () {
    final items = [
      for (final (id, title) in [(1, '1999'), (2, 'Alpha'), (3, 'Beta'), (4, 'Вьюга'), (5, 'Высота'), (6, 'Ёлка')])
        TrackListItem(
          track: fakeTrack(id, title: title, artist: title == 'Beta' ? 'Zed' : 'Ann'),
        ),
    ];

    test('letters and first indexes by title', () {
      final list = MusicTrackList(items, indexBy: TrackSort.title);
      expect(list.letters, ['#', 'A', 'B', 'В', 'Е']);
      expect(list.firstIndexOf('В'), 3);
      expect(list.firstIndexOf('Я'), isNull);
      expect([for (var i = 0; i < 6; i++) list.letterAt(i)], ['#', 'A', 'B', 'В', 'В', 'Е']);
      expect(list.letterAt(-1), isNull);
      expect(list.letterAt(100), 'Е');
      expect(list.ids, [1, 2, 3, 4, 5, 6]);
    });

    test('by artist and without an index', () {
      expect(MusicTrackList(items, indexBy: TrackSort.artist).letters, ['A', 'Z']);
      final none = MusicTrackList(items, indexBy: null);
      expect(none.letters, isEmpty);
      expect(none.letterAt(0), isNull);
    });
  });

  test('query notifier and selection notifier', () async {
    final container = ProviderContainer(overrides: fakeOverrides(FakeLibraryRepository()));
    addTearDown(container.dispose);
    final q = container.read(musicQueryProvider.notifier);
    q.setSort(TrackSort.plays);
    q.setDescending(true);
    q.setFilter(TrackFilterKind.liked);
    q.setSearch('  abc ');
    final state = container.read(musicQueryProvider);
    expect(
      (state.sort, state.descending, state.filter, state.search),
      (TrackSort.plays, true, TrackFilterKind.liked, 'abc'),
    );

    final s = container.read(musicSelectionProvider.notifier);
    s.toggle(1);
    s.selectAll([2, 3]);
    expect(s.active, isTrue);
    expect(container.read(musicSelectionProvider), {1, 2, 3});
    s.toggle(2);
    expect(container.read(musicSelectionProvider), {1, 3});
    s.clear();
    expect(s.active, isFalse);
  });

  test('actions: shuffle uses the random start; empty lists are ignored', () async {
    final playback = FakePlaybackFacade();
    final container = ProviderContainer(
      overrides: [
        ...fakeOverrides(FakeLibraryRepository(), playback),
        musicRandomProvider.overrideWithValue(Random(3)),
      ],
    );
    addTearDown(container.dispose);
    final actions = container.read(musicActionsProvider);
    await actions.shuffleAll(const []);
    expect(playback.calls, isEmpty);
    await actions.shuffleAll([10, 20, 30]);
    final expected = Random(3).nextInt(3);
    expect(playback.lastOf('playTracks')!.args['startIndex'], expected);
    // Already in normal source: no extra setSourceMode.
    expect(playback.methods, ['setOrder', 'playTracks']);
  });

  group('wave seed', () {
    late FakePlaybackFacade playback;
    late FakeLibraryRepository repo;
    late MusicActions actions;

    setUp(() {
      playback = FakePlaybackFacade();
      repo = FakeLibraryRepository();
      final container = ProviderContainer(
        overrides: [...fakeOverrides(repo, playback), musicRandomProvider.overrideWithValue(Random(3))],
      );
      addTearDown(container.dispose);
      actions = container.read(musicActionsProvider);
    });

    test('the current track is the seed: wave switches on, playback resumes if paused', () async {
      playback.emit(PlaybackSnapshot(current: fakeTrack(7)));
      await actions.wave([1, 2, 3]);
      expect(playback.methods, ['setSourceMode', 'playPause']);
      playback.calls.clear();
      playback.emit(PlaybackSnapshot(current: fakeTrack(7), playing: true));
      await actions.wave([1, 2, 3]);
      expect(playback.methods, ['setSourceMode']);
    });

    test('a book is not a seed: the last played track starts the wave', () async {
      repo.lastPlayed = 42;
      playback.emit(PlaybackSnapshot(current: fakeTrack(7, kind: TrackKind.book), playing: true));
      await actions.wave([1, 2, 3]);
      expect(playback.methods, ['setSourceMode', 'playTracks']);
      expect(playback.lastOf('playTracks')!.args['trackIds'], [42]);
      expect(playback.lastOf('playTracks')!.args['source'], PlaySource.recommendations);
    });

    test('nothing played yet: a random track of the list', () async {
      await actions.wave([10, 20, 30]);
      expect(playback.lastOf('playTracks')!.args['trackIds'], [
        [10, 20, 30][Random(3).nextInt(3)],
      ]);
    });

    test('no seed at all: only the mode is switched and a paused player resumes', () async {
      await actions.wave(const []);
      expect(playback.methods, ['setSourceMode', 'playPause']);
    });
  });

  test('format helpers', () async {
    final l10n = await loadL10n('ru');
    final item = TrackListItem(
      track: fakeTrack(1, artist: 'A', durationMs: 61000),
      plays: 0,
      rating: Rating.like,
    );
    expect(musicTrackSubtitle(l10n, item), 'A · 1:01 · ♥ · не играл');
    expect(musicSummaryText(l10n, const LibraryCounts(tracks: 1, totalMs: 5400000)), '1 трек · 2 ч');
  });

  test('fake repository: folders, artists, albums, tracksByIds, setKind', () async {
    final repo = FakeLibraryRepository.ofTracks([
      fakeTrack(1, artist: 'B', album: 'X', year: 2001),
      fakeTrack(2, artist: 'A', album: 'Y', year: 2020),
      fakeTrack(3, artist: 'A', album: 'Y'),
    ]);
    repo.folders = {
      null: const [
        FolderNode(id: 1, path: '/a', name: 'a', trackCount: 1),
        FolderNode(id: 2, path: '/b', name: 'b', trackCount: 5),
      ],
    };
    expect((await repo.watchFolders(null, sortByCount: true).first).map((f) => f.id), [2, 1]);
    expect((await repo.watchFolders(7).first), isEmpty);
    final artists = await repo.watchArtists().first;
    expect(artists.map((a) => (a.name, a.trackCount, a.albumCount)), [('A', 2, 1), ('B', 1, 1)]);
    expect((await repo.watchArtists(sort: ArtistSort.trackCount).first).first.name, 'A');
    expect((await repo.watchArtists(sort: ArtistSort.plays).first).length, 2);
    final albums = await repo.watchAlbums(sort: AlbumSort.year).first;
    expect(albums.map((a) => a.title), ['Y', 'X']);
    expect((await repo.watchAlbums(artist: 'B').first).single.title, 'X');
    expect((await repo.watchAlbums(sort: AlbumSort.artist).first).first.artist, 'A');
    expect((await repo.tracksByIds([3, 99, 1])).map((t) => t.id), [3, 1]);
    await repo.setKind([1], TrackKind.book);
    expect(repo.kindCalls.single.$2, TrackKind.book);
    expect((await repo.watchCounts(TrackKind.book).first).tracks, 1);
    repo.setItems([]);
    expect(repo.items, isEmpty);
    final q = repo.query(const TrackQuery(sort: TrackSort.rating, folderId: 1, artist: 'A', album: 'Y'));
    expect(q, isEmpty);
  });

  test('fake playback records every command', () async {
    final p = FakePlaybackFacade();
    await p.next();
    await p.previous();
    await p.seekTo(5);
    await p.jumpTo(2);
    await p.setRepeat(RepeatMode.all);
    await p.reshuffle();
    await p.setSpeed(1.5);
    await p.setKeepPitch(false);
    await p.rateCurrent(Rating.like);
    expect(p.methods, [
      'next',
      'previous',
      'seekTo',
      'jumpTo',
      'setRepeat',
      'reshuffle',
      'setSpeed',
      'setKeepPitch',
      'rateCurrent',
    ]);
    expect(
      (p.snapshot.repeat, p.snapshot.speed, p.snapshot.keepPitch, p.snapshot.rating, p.snapshot.positionMs),
      (RepeatMode.all, 1.5, false, Rating.like, 5),
    );
    expect(p.lastOf('playNext'), isNull);
    expect(p.calls.first.toString(), contains('next'));
    expect(p.queue, isNotNull);
    expect(p.sleepTimer, isNotNull);
    await p.dispose();
  });
}
