/// Reusable test doubles for the app's domain contracts.
///
/// ```dart
/// final repo = FakeLibraryRepository.ofTracks([fakeTrack(1), fakeTrack(2)]);
/// final playback = FakePlaybackFacade();
/// ProviderScope(overrides: fakeOverrides(repo, playback), child: …);
/// ```
library;

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:oxwald_app/domain/providers.dart';

import 'fake_books.dart';
import 'fake_library_repository.dart';
import 'fake_playback_facade.dart';

export 'fake_books.dart';
export 'fake_library_repository.dart';
export 'fake_playback_facade.dart';
export 'fake_playlists.dart';
export 'fake_stats.dart';

/// Overrides [libraryRepositoryProvider] / [playbackProvider] with fakes.
List<Override> fakeOverrides(FakeLibraryRepository repo, [FakePlaybackFacade? playback]) => [
  libraryRepositoryProvider.overrideWithValue(repo),
  playbackProvider.overrideWithValue(playback ?? FakePlaybackFacade()),
];

/// Overrides [booksRepositoryProvider] / [bookPlaybackProvider] with fakes.
List<Override> fakeBookOverrides(FakeBooksRepository books, [FakeBookPlayback? playback]) => [
  booksRepositoryProvider.overrideWithValue(books),
  bookPlaybackProvider.overrideWithValue(playback ?? FakeBookPlayback()),
];
