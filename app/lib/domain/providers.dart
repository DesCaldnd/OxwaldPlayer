import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_infra/oxwald_infra.dart' show AppSettings;
import 'package:oxwald_platform/oxwald_platform.dart' show OutputDevice;

import '../features/discover/data/dao_cache.dart';
import '../features/discover/data/io_ports.dart';
import '../features/discover/data/library_source.dart';
import '../features/discover/logic/discover_wiring.dart';
import '../features/transfer/data/transfer_wiring.dart';
import 'books.dart';
import 'discover.dart';
import 'equalizer.dart';
import 'library_repository.dart';
import 'lyrics.dart';
import 'playback.dart';
import 'playlists.dart';
import 'stats.dart';
import 'tag_editor.dart';
import 'transfer.dart';

export 'books.dart';
export 'cover_image_cache.dart';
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

/// «Обзор» (screen 19); `discover.dart` is imported directly. Network, cache and file ports have working defaults
/// (dart:io, `download_cache` table); `discoverAfterDownloadProvider` must be overridden to rescan + analyse.
final discoverHttpProvider = Provider<DiscoverHttp>((ref) => IoDiscoverHttp());
final discoverCacheProvider = Provider<DiscoverCacheStore>(
  (ref) => DaoDiscoverCache(ref.watch(appSettingsProvider).db.downloadCacheDao),
);
final discoverDownloaderProvider = Provider<DiscoverDownloader>((ref) => IoDiscoverDownloader());

/// The device `Music` directory; downloads go to `<root>/OxwaldPlayer/<artist>/<album>/`.
final discoverMusicRootProvider = Provider<String>((ref) => '/storage/emulated/0/Music');

/// Library rescan + analysis after a download (override in bootstrap; default: nothing).
final discoverAfterDownloadProvider = Provider<DiscoverAfterDownload>((ref) => (_) async {});

final discoverRepositoryProvider = Provider<DiscoverRepository>(
  (ref) => buildDiscoverRepository(
    http: ref.watch(discoverHttpProvider),
    cache: ref.watch(discoverCacheProvider),
    downloader: ref.watch(discoverDownloaderProvider),
    library: () => loadDiscoverLibrary(ref.read(libraryRepositoryProvider), ref.read(statsRepositoryProvider)),
    musicRoot: ref.watch(discoverMusicRootProvider),
    afterDownload: (paths) => ref.read(discoverAfterDownloadProvider)(paths),
  ),
);

/// Data transfer (screen 20); `transfer.dart` is imported directly. Works out of the box (database, LAN, files).
final transferServiceProvider = Provider<TransferService>(buildTransferService);
