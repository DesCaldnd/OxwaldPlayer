import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_infra/oxwald_infra.dart' show AppSettings;
import 'package:oxwald_platform/oxwald_platform.dart' show OutputDevice;

import 'books.dart';
import 'equalizer.dart';
import 'library_repository.dart';
import 'lyrics.dart';
import 'playback.dart';
import 'playlists.dart';
import 'stats.dart';
import 'tag_editor.dart';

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

/// Equalizer (screen 12); `equalizer.dart` is imported directly. Defaults: no native engine, in-memory store.
final equalizerEngineProvider = Provider<EqualizerEngine>((ref) => const NoopEqualizerEngine());
final equalizerStoreProvider = Provider<EqualizerStore>((ref) => MemoryEqualizerStore());

/// Audio output changes (`OutputDevicePlatform.devices`), engine audio session ids
/// (`JustAudioEngine.audioSessionIdChanges`) and "a book is the current item" for the equalizer controller.
final equalizerDevicesProvider = Provider<Stream<OutputDevice>>((ref) => const Stream.empty());
final equalizerSessionIdsProvider = Provider<Stream<int?>>((ref) => const Stream.empty());
final equalizerBookModeProvider = Provider<Stream<bool>>((ref) => const Stream.empty());

/// Batch tag editor (screen 04); `tag_editor.dart` is imported directly. Override with `DbTagEditorRepository`.
final tagEditorRepositoryProvider = Provider<TagEditorRepository>((ref) => throw UnimplementedError('override'));
