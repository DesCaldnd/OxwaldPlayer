import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/queue/queue_screen.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../../fakes/fakes.dart';

/// [FakePlaybackFacade] whose playback commands also drive its real
/// [QueueController], like the integration does.
class QueuePlayback extends FakePlaybackFacade {
  @override
  Future<void> jumpTo(int queueUid) async {
    await super.jumpTo(queueUid);
    queue.jumpTo(queueUid);
  }

  @override
  Future<void> reshuffle() async {
    await super.reshuffle();
    queue.reshuffle();
  }

  @override
  Future<void> setOrder(QueueOrder order) async {
    await super.setOrder(order);
    queue.setOrder(order);
  }

  @override
  Future<void> setRepeat(RepeatMode mode) async {
    await super.setRepeat(mode);
    queue.setRepeat(mode);
  }

  @override
  Future<void> setSourceMode(QueueSourceMode mode) async {
    await super.setSourceMode(mode);
    queue.setSourceMode(mode);
  }
}

/// Recorded [QueueCallbacks] calls.
class RecordedCallbacks {
  final artists = <String>[];
  final albums = <(String, String)>[];
  final similar = <int>[];
  final addToPlaylist = <List<int>>[];
  final saved = <List<int>>[];
  final seen = <int>[];

  QueueCallbacks get callbacks => QueueCallbacks(
    onOpenArtist: artists.add,
    onOpenAlbum: (album, artist) => albums.add((album, artist)),
    onSimilar: similar.add,
    onAddToPlaylist: addToPlaylist.add,
    onSaveAsPlaylist: saved.add,
    onRecommendationsSeen: seen.add,
  );
}

/// Library of tracks 1..[count] titled «Track N», artist «Artist N».
FakeLibraryRepository queueLibrary(int count) => FakeLibraryRepository.ofTracks([
  for (var i = 1; i <= count; i++) fakeTrack(i, artist: 'Artist $i', album: 'Album $i'),
]);

List<QueueTrack> queueTracks(Iterable<int> ids) => [for (final id in ids) QueueTrack(id, artistKey: 'a$id')];

/// Titles of the active list after the current item.
List<int> upcomingIds(QueueController c) => [for (final i in c.state.upcoming) i.trackId];

/// Pumps [QueueScreen] over [playback] / [repo].
Future<void> pumpQueue(
  WidgetTester tester, {
  required QueuePlayback playback,
  required FakeLibraryRepository repo,
  QueueCallbacks? callbacks,
  double textScale = 1.0,
  Size size = const Size(390, 844),
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        libraryRepositoryProvider.overrideWithValue(repo),
        playbackProvider.overrideWithValue(playback),
        ...overrides,
      ],
      child: MaterialApp(
        theme: buildDarkTheme(),
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: QueueScreen(callbacks: callbacks),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}
