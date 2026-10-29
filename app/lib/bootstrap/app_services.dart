import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show QueryExecutor;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:oxwald_context/oxwald_context.dart' show HttpGetPort;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:oxwald_platform/oxwald_platform.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/lyrics.dart';
import '../domain/providers.dart';
import '../features/onboarding/onboarding_ports.dart' as onboarding;
import '../features/settings/settings_ports.dart';
import '../integration/audio_engine.dart';
import '../integration/books/db_books_repository.dart';
import '../integration/books/service_book_playback.dart';
import '../integration/engine/just_audio_engine.dart';
import '../integration/library/db_library_repository.dart';
import '../integration/library/io_file_system.dart';
import '../integration/media_session/media_mapping.dart';
import '../integration/media_session/media_session_setup.dart';
import '../integration/media_session/oxwald_audio_handler.dart';
import '../integration/playback/playback_service.dart';
import 'context_wiring.dart';
import 'lyrics_wiring.dart';
import 'platform_bindings.dart';
import 'scan_wiring.dart';
import 'settings_applier.dart';
import 'stats_wiring.dart';

/// Database file name inside the app documents directory.
const databaseFileName = 'oxwald.sqlite';

/// Opens the production database: `<documents>/oxwald.sqlite` on a background isolate.
Future<QueryExecutor> openAppDatabase() async {
  final dir = await getApplicationDocumentsDirectory();
  return NativeDatabase.createInBackground(File('${dir.path}/$databaseFileName'));
}

/// Starts the MediaSession with [builder]'s handler (audio_service in production).
typedef MediaSessionStarter = Future<OxwaldAudioHandler?> Function(OxwaldAudioHandler Function() builder);

Future<OxwaldAudioHandler?> _startMediaSession(OxwaldAudioHandler Function() builder) => initMediaSession(builder);

/// Everything [AppServices.start] creates, injectable for tests.
class BootstrapFactories {
  const BootstrapFactories({
    this.openDatabase = openAppDatabase,
    this.platform = PlatformBindings.channels,
    this.engine = _justAudio,
    this.mediaSession = _startMediaSession,
    this.http = _ioHttp,
    this.fileSystem = const IoFileSystem(),
    this.clock = const SystemClock(),
    this.lyrics,
    this.scanDebounce = const Duration(seconds: 2),
  });

  final Future<QueryExecutor> Function() openDatabase;
  final PlatformBindings Function() platform;
  final AudioEngine Function() engine;

  /// Null skips the MediaSession (tests without audio_service).
  final MediaSessionStarter? mediaSession;
  final HttpGetPort Function() http;
  final FileSystemPort fileSystem;
  final Clock clock;

  /// Lyrics repository override; null builds the LRCLIB-backed service.
  final LyricsRepository Function(OxwaldDatabase db, AppSettings settings)? lyrics;
  final Duration scanDebounce;

  static AudioEngine _justAudio() => JustAudioEngine();
  static HttpGetPort _ioHttp() => IoHttpGetPort();
}

/// The app's object graph: database, platform, library, playback, context and the provider overrides.
class AppServices {
  AppServices._({
    required this.db,
    required this.settings,
    required this.platform,
    required this.library,
    required this.scan,
    required this.engine,
    required this.context,
    required this.playback,
    required this.applier,
    required this.books,
    required this.bookPlayback,
    required this.stats,
    required this.analysis,
    required this.lyrics,
    required this.trackCache,
  });

  final OxwaldDatabase db;
  final AppSettings settings;
  final PlatformBindings platform;
  final DbLibraryRepository library;
  final LibraryScanController scan;
  final AudioEngine engine;
  final ContextWiring context;
  final PlaybackService playback;
  final PlaybackSettingsApplier applier;
  final DbBooksRepository books;
  final ServiceBookPlayback bookPlayback;
  final DbStatsRepository stats;
  final LibraryAnalysisController analysis;
  final LyricsRepository lyrics;
  final TrackCache trackCache;

  /// The MediaSession handler; null when it could not start (or was skipped).
  OxwaldAudioHandler? mediaHandler;

  /// First launch: onboarding not finished yet.
  bool needsOnboarding = false;

  /// The launch scan (null when the storage permission is missing); completes after the reindex.
  Future<ScanResult?> launchScan = Future.value();

  bool _disposed = false;

  /// Builds and starts everything (DB → platform → library → playback → restore → session → launch scan).
  static Future<AppServices> start([BootstrapFactories f = const BootstrapFactories()]) async {
    final db = OxwaldDatabase(await f.openDatabase(), clock: f.clock);
    final settings = AppSettings(db);
    final platform = f.platform();

    final library = DbLibraryRepository(db, fileDeleter: platform.fileDeleter);
    final store = DbScanStore(db);
    final scanner = LibraryScanner(
      store: store,
      fileSystem: f.fileSystem,
      tagReader: platform.tags,
      mediaStore: platform.mediaStore,
      clock: f.clock,
    );
    final scan = LibraryScanController(
      db: db,
      settings: settings,
      scanner: scanner,
      indexer: LibraryIndexer(db, store: store),
      permissions: platform.permissions,
      mediaStore: platform.mediaStore,
      debounce: f.scanDebounce,
    );

    final engine = f.engine();
    final context = ContextWiring(
      settings: settings,
      output: platform.output,
      http: f.http(),
      clock: f.clock,
      country: platform.country,
    );
    final playback = PlaybackService(
      engine: engine,
      db: db,
      focus: platform.focus,
      clock: f.clock,
      settings: settings,
      listeningContext: context.snapshot,
    );
    final applier = PlaybackSettingsApplier(
      settings: settings,
      engine: engine,
      focus: platform.focus,
      queue: () => playback.queue,
    );
    final tags = platform.tags;
    final services = AppServices._(
      db: db,
      settings: settings,
      platform: platform,
      library: library,
      scan: scan,
      engine: engine,
      context: context,
      playback: playback,
      applier: applier,
      books: DbBooksRepository(db),
      bookPlayback: ServiceBookPlayback(playback, settings),
      stats: DbStatsRepository(db, clock: f.clock),
      analysis: LibraryAnalysisController(library),
      lyrics:
          f.lyrics?.call(db, settings) ??
          buildLyricsRepository(db: db, settings: settings, tags: tags is TagReaderPlatform ? tags : null),
      trackCache: TrackCache(db, playback, extractCover: platform.extractCover),
    );

    await _guard('settings', applier.start);
    await _guard('restore', playback.restore);
    await _guard('settings', applier.reapplyQueue);
    final session = f.mediaSession;
    if (session != null) {
      await _guard('media session', () async {
        services.mediaHandler = await session(
          () => OxwaldAudioHandler(
            playback,
            trackLookup: services.trackCache.lookup,
            artUri: services.trackCache.artUri,
          ),
        );
      });
    }
    services.needsOnboarding = await _firstLaunch(settings);
    services.launchScan = scan.onLaunch().catchError((Object e) {
      debugPrint('Launch scan failed: $e');
      return null;
    });
    return services;
  }

  static Future<bool> _firstLaunch(AppSettings settings) async {
    try {
      return await onboarding.needsOnboarding(settings);
    } catch (_) {
      return false;
    }
  }

  static Future<void> _guard(String what, Future<void> Function() op) async {
    try {
      await op();
    } catch (e, st) {
      debugPrint('Bootstrap: $what failed: $e\n$st');
    }
  }

  /// Provider overrides binding the UI ports to these services.
  List<Override> get overrides => [
    appSettingsProvider.overrideWithValue(settings),
    libraryRepositoryProvider.overrideWithValue(library),
    playbackProvider.overrideWithValue(playback),
    booksRepositoryProvider.overrideWithValue(books),
    bookPlaybackProvider.overrideWithValue(bookPlayback),
    statsRepositoryProvider.overrideWithValue(stats),
    lyricsRepositoryProvider.overrideWithValue(lyrics),
    scanControllerProvider.overrideWithValue(scan),
    analysisControllerProvider.overrideWithValue(analysis),
    folderPickerProvider.overrideWithValue(const UnavailableFolderPicker()),
    onboarding.permissionsPortProvider.overrideWithValue(platform.permissions),
  ];

  /// Writes pending queue/book progress (app going to the background).
  Future<void> flush() async {
    if (_disposed) return;
    await _guard('flush', playback.flush);
  }

  /// Releases everything (app detached).
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _guard('book playback', bookPlayback.dispose);
    await _guard('playback', playback.dispose);
    await _guard('engine', engine.dispose);
    await _guard('settings applier', applier.dispose);
    await _guard('scan', scan.dispose);
    await _guard('context', context.dispose);
    await _guard('track cache', trackCache.dispose);
    await _guard('settings', settings.dispose);
    await _guard('database', db.close);
  }
}

/// Synchronous track lookup and cover URIs for the MediaSession, filled from playback snapshots.
///
/// The session handler asks synchronously; misses are fetched in the background (the next snapshot publishes
/// them). Embedded covers are extracted to cached files through [extractCover].
class TrackCache {
  TrackCache(this._db, PlaybackService playback, {Future<String?> Function(String path)? extractCover})
    : _extract = extractCover {
    _sub = playback.snapshots.listen((s) {
      final cur = s.current;
      if (cur != null) {
        _tracks[cur.id] = cur;
        _cover(cur);
      }
      final next = s.queue?.visibleNext?.trackId;
      if (next != null) lookup(next);
    }, onError: (Object _) {});
  }

  final OxwaldDatabase _db;
  final Future<String?> Function(String path)? _extract;
  final _tracks = <int, Track>{};
  final _pending = <int>{};
  final _covers = <String, String?>{};
  StreamSubscription<Object?>? _sub;

  Track? lookup(int trackId) {
    final t = _tracks[trackId];
    if (t != null || !_pending.add(trackId)) return t;
    unawaited(
      _db.tracksDao
          .byId(trackId)
          .then((t) {
            if (t != null) {
              _tracks[trackId] = t;
              _cover(t);
            }
          })
          .catchError((Object _) {})
          .whenComplete(() => _pending.remove(trackId)),
    );
    return null;
  }

  Uri? artUri(Track t) {
    final file = defaultArtUri(t);
    if (file != null) return file;
    final cached = _covers[t.path];
    return cached == null ? null : Uri.file(cached);
  }

  void _cover(Track t) {
    final ex = _extract;
    if (ex == null || t.coverRef != embeddedCoverRef || _covers.containsKey(t.path)) return;
    _covers[t.path] = null;
    unawaited(ex(t.path).then((p) => _covers[t.path] = p).catchError((Object _) => null));
  }

  Future<void> dispose() async => _sub?.cancel();
}
