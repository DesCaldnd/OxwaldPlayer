import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_infra/oxwald_infra.dart' show AppSettings;

import 'books.dart';
import 'library_repository.dart';
import 'lyrics.dart';
import 'playback.dart';
import 'playlists.dart';
import 'stats.dart';

export 'books.dart';
export 'library_repository.dart';
export 'playback.dart';

/// Overridden in main() with the real implementation and in tests with fakes.
final libraryRepositoryProvider = Provider<LibraryRepository>((ref) => throw UnimplementedError('override'));

final playbackProvider = Provider<PlaybackFacade>((ref) => throw UnimplementedError('override'));

final booksRepositoryProvider = Provider<BooksRepository>((ref) => throw UnimplementedError('override'));

final bookPlaybackProvider = Provider<BookPlayback>((ref) => throw UnimplementedError('override'));

/// Listening statistics (screens 17, 18); `stats.dart` is imported directly (not re-exported).
final statsRepositoryProvider = Provider<StatsRepository>((ref) => throw UnimplementedError('override'));

/// Typed app settings over the database (screens 05, 21).
final appSettingsProvider = Provider<AppSettings>((ref) => throw UnimplementedError('override'));

/// Lyrics source chain (screen 13); `lyrics.dart` is imported directly. Defaults to "no lyrics".
final lyricsRepositoryProvider = Provider<LyricsRepository>((ref) => const NoLyricsRepository());

/// Playlists (screens 16, 03); `playlists.dart` is imported directly.
final playlistsRepositoryProvider = Provider<PlaylistsRepository>((ref) => throw UnimplementedError('override'));
