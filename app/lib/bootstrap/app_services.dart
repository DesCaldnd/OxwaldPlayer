import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:drift/drift.dart' show QueryExecutor;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:media_kit/media_kit.dart' as mk;
import 'package:oxwald_context/oxwald_context.dart' show HttpGetPort;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:oxwald_platform/oxwald_platform.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:url_launcher/url_launcher.dart';

import '../domain/lyrics.dart';
import '../domain/providers.dart';
import '../features/music/music_recommended_providers.dart';
import '../features/onboarding/onboarding_ports.dart' as onboarding;
import '../features/playlists/playlists_ports.dart';
import '../features/queue/queue_providers.dart';
import '../features/settings/settings_ports.dart';
import '../features/tag_editor/data/db_tag_editor_repository.dart';
import '../features/tag_editor/data/platform_tag_writer.dart';
import '../features/tag_editor/tag_editor_ports.dart';
import '../features/transfer/data/transfer_wiring.dart' show beforeTransferExportProvider;
import '../features/updates/update_providers.dart';
import '../integration/analysis/analysis_integration.dart';
import '../integration/audio_engine.dart';
import '../integration/books/db_books_repository.dart';
import '../integration/books/service_book_playback.dart';
import '../integration/discover/platform_discover_downloader.dart';
import '../integration/engine/just_audio_engine.dart';
import '../integration/engine/media_kit_engine.dart';
import '../integration/engine/routing_audio_engine.dart';
import '../integration/library/db_library_repository.dart';
import '../integration/library/io_file_system.dart';
import '../integration/media_session/media_mapping.dart';
import '../integration/media_session/media_session_setup.dart';
import '../integration/media_session/oxwald_audio_handler.dart';
import '../integration/playback/playback_service.dart';
import '../integration/playlists/cover_image_resolver.dart';
import '../integration/playlists/db_playlists_repository.dart';
import '../integration/playlists/file_picker_playlist_picker.dart';
import '../integration/reco/reco_integration.dart';
import '../integration/reco/reco_overrides.dart';
import '../integration/tag_editor/file_picker_tag_image_picker.dart';
import '../integration/ui_callbacks/ui_callbacks_providers.dart';
import 'context_wiring.dart';
import 'feature_wiring.dart';
import 'lyrics_wiring.dart';
import 'platform_bindings.dart';
import 'scan_wiring.dart';
import 'settings_applier.dart';
import 'stats_wiring.dart';

/// Database file name inside the app documents directory.
const databaseFileName = 'oxwald.sqlite';

/// Opens the production database: `<documents>/oxwald.sqlite` on a background isolate.
///
/// WAL + a busy timeout: the WorkManager analysis isolate opens the same file concurrently.
Future<QueryExecutor> openAppDatabase() async {
  final dir = await getApplicationDocumentsDirectory();
  return NativeDatabase.createInBackground(File('${dir.path}/$databaseFileName'), setup: configureConnection);
}

/// Per-connection pragmas shared by the UI and background isolates.
void configureConnection(Database db) {
  db
    ..execute('PRAGMA journal_mode=WAL')
    ..execute('PRAGMA busy_timeout=5000');
}

/// Starts the background mood analysis; returns its UI controller and a disposer (null when unavailable).
typedef AnalysisStarter =
    Future<({AnalysisController controller, Future<void> Function() dispose})?> Function(
      OxwaldDatabase db,
      AppSettings settings,
    );

Future<({AnalysisController controller, Future<void> Function() dispose})?> _startAnalysis(
  OxwaldDatabase db,
  AppSettings settings,
) async {
  final a = await AnalysisIntegration.start(db: db, settings: settings, onError: (e) => debugPrint('Analysis: $e'));
  return (controller: a.controller, dispose: a.dispose);
}

/// Starts the recommendation engine over [playback] (null when unavailable).
typedef RecoStarter =
    Future<RecoIntegration?> Function(
      OxwaldDatabase db,
      AppSettings settings,
      PlaybackService playback,
      ContextWiring c,
    );

Future<RecoIntegration?> _startReco(
  OxwaldDatabase db,
  AppSettings settings,
  PlaybackService playback,
  ContextWiring c,
) => RecoIntegration.start(db: db, settings: settings, playback: playback, context: c.service);

/// Installed version (package_info_plus).
Future<String> _packageVersion() async => (await PackageInfo.fromPlatform()).version;

Future<bool> _launchExternal(Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);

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
    this.analysis = _startAnalysis,
    this.reco = _startReco,
    this.version = _packageVersion,
    this.openUrl = _launchExternal,
    this.folderPicker = const SystemFolderPicker(),
    this.playlistPicker = const FilePickerPlaylistPicker(),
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

  /// Null: no background analysis (the controller only reports the analyzed share).
  final AnalysisStarter? analysis;

  /// Null: no recommendations (the wave stops at the end of the queue).
  final RecoStarter? reco;
  final Future<String> Function() version;
  final Future<bool> Function(Uri url) openUrl;
  final FolderPicker folderPicker;
  final PlaylistFilePicker playlistPicker;

  static AudioEngine _justAudio() {
    mk.MediaKit.ensureInitialized();
    return RoutingAudioEngine(JustAudioEngine(), MediaKitEngine());
  }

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
    required this.playlists,
    required this.tagEditor,
    required this.factories,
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

  /// Shared artwork cache of the UI (thumbnails / full covers, throttled native extraction).
  late final CoverImageCache coverImages = CoverImageCache(extract: platform.extractCover);
  final DbPlaylistsRepository playlists;
  final DbTagEditorRepository tagEditor;
  final BootstrapFactories factories;

  /// Background analysis controller (falls back to [analysis]).
  AnalysisController? _analysisController;
  Future<void> Function()? _analysisDispose;

  /// Recommendation engine; null when it could not start.
  RecoIntegration? reco;

  /// Installed version name.
  String version = '0.0.0';

  /// The MediaSession handler; null when it could not start (or was skipped).
  OxwaldAudioHandler? mediaHandler;

  /// First launch: onboarding not finished yet.
  bool needsOnboarding = false;

  /// The launch scan (null when the storage permission is missing); completes after the reindex.
  Future<ScanResult?> launchScan = Future.value();

  Future<void>? _disposal;

  /// Upper bound per teardown step, so one stuck subscription cannot block the rest.
  static const _disposeTimeout = Duration(seconds: 3);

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
      locationPlatform: platform.location,
    );
    final playback = PlaybackService(
      engine: engine,
      db: db,
      focus: platform.focus,
      clock: f.clock,
      settings: settings,
      listeningContext: context.snapshot,
    );
    context.bindPlaying(playback.snapshots.map((s) => s.playing).distinct());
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
      playlists: DbPlaylistsRepository(db, moods: EmbeddingMoodSource(db, layout: moodHeadLayout)),
      tagEditor: DbTagEditorRepository(
        db,
        PlatformTagWriter(platform.mediaFiles ?? MediaFilesPlatform()),
        coverReader: (t) => readCoverBytes(t, platform.extractCover),
      ),
      factories: f,
    );

    await _guard('settings', applier.start);
    // Recommendations bind to the queue before the saved queue comes back.
    final reco = f.reco;
    if (reco != null) {
      await _guard('recommendations', () async => services.reco = await reco(db, settings, playback, context));
      services.stats.indexSource = () => services.reco?.recommender?.index;
    }
    await _guard('restore', playback.restore);
    await _guard('settings', applier.reapplyQueue);
    final session = f.mediaSession;
    if (session != null) {
      await _guard('media session', () async {
        services.mediaHandler = await session(
          () =>
              OxwaldAudioHandler(playback, trackLookup: services.trackCache.lookup, artUri: services.trackCache.artUri),
        );
      });
    }
    final analysis = f.analysis;
    if (analysis != null) {
      await _guard('analysis', () async {
        final a = await analysis(db, settings);
        services._analysisController = a?.controller;
        services._analysisDispose = a?.dispose;
      });
    }
    await _guard('version', () async => services.version = await f.version());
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

  static Future<void> _guard(String what, Future<void> Function() op, {Duration? timeout}) async {
    try {
      await (timeout == null ? op() : op().timeout(timeout));
    } catch (e, st) {
      debugPrint('Bootstrap: $what failed: $e\n$st');
    }
  }

  /// Provider overrides binding the UI ports to these services.
  List<Override> get overrides => [
    // uiCallbackOverrides() only binds queueCallbacksProvider; with reco the merged callbacks replace it.
    if (reco == null) ...uiCallbackOverrides(),
    if (reco case final r?) ...[
      ...recoOverrides(r),
      queueCallbacksProvider.overrideWith(
        (ref) => recoQueueCallbacks(r, ref.watch(uiCallbacksProvider).queueCallbacks()),
      ),
    ],
    playlistsRepositoryProvider.overrideWithValue(playlists),
    playlistFilePickerProvider.overrideWithValue(factories.playlistPicker),
    coverImageCacheProvider.overrideWithValue(coverImages),
    if (platform.extractCover != null)
      playlistCoverResolverProvider.overrideWithValue(
        CoverImageResolver((audio) => coverImages.resolve(audio, CoverSize.thumb)).call,
      ),
    tagEditorRepositoryProvider.overrideWithValue(tagEditor),
    tagImagePickerProvider.overrideWithValue(const FilePickerTagImagePicker()),
    equalizerEngineProvider.overrideWithValue(platform.equalizer),
    equalizerStoreProvider.overrideWithValue(SettingsEqualizerStore(db)),
    equalizerDevicesProvider.overrideWithValue(platform.output.devices),
    equalizerSessionIdsProvider.overrideWithValue(sessionIds()),
    equalizerBookModeProvider.overrideWithValue(bookPlayback.states.map((s) => s != null).distinct()),
    updateHttpProvider.overrideWithValue(const IoUpdateHttp()),
    updateKvProvider.overrideWithValue(SettingsUpdateKv(db)),
    currentVersionProvider.overrideWithValue(version),
    appVersionProvider.overrideWithValue(version),
    deviceAbisProvider.overrideWithValue(deviceAbis()),
    urlOpenerProvider.overrideWithValue(factories.openUrl),
    discoverDownloaderProvider.overrideWithValue(
      PlatformDiscoverDownloader(platform.mediaFiles ?? MediaFilesPlatform()),
    ),
    discoverAfterDownloadProvider.overrideWithValue(afterDownload),
    appSettingsProvider.overrideWithValue(settings),
    libraryRepositoryProvider.overrideWithValue(library),
    playbackProvider.overrideWithValue(playback),
    beforeTransferExportProvider.overrideWithValue(playback.flush),
    booksRepositoryProvider.overrideWithValue(books),
    bookPlaybackProvider.overrideWithValue(bookPlayback),
    statsRepositoryProvider.overrideWithValue(stats),
    lyricsRepositoryProvider.overrideWithValue(lyrics),
    scanControllerProvider.overrideWithValue(scan),
    analysisControllerProvider.overrideWithValue(_analysisController ?? analysis),
    folderPickerProvider.overrideWithValue(factories.folderPicker),
    onboarding.permissionsPortProvider.overrideWithValue(platform.permissions),
    recommendedContextProvider.overrideWith((ref) => context.service.snapshot()),
  ];

  /// Audio session ids of the engine (current first) for the equalizer.
  Stream<int?> sessionIds() async* {
    final e = engine;
    yield e.audioSessionId;
    if (e is RoutingAudioEngine) yield* e.audioSessionIdChanges;
    if (e is JustAudioEngine) yield* e.audioSessionIdChanges;
  }

  /// Preferred ABIs for update downloads (the running VM's ABI first).
  static List<String> deviceAbis([String? abi]) {
    final running = switch (abi ?? Abi.current().toString()) {
      'android_arm64' => 'arm64-v8a',
      'android_arm' => 'armeabi-v7a',
      'android_x64' => 'x86_64',
      _ => null,
    };
    return [
      ?running,
      for (final a in const ['arm64-v8a', 'armeabi-v7a'])
        if (a != running) a,
    ];
  }

  /// After a «Обзор» download: an incremental scan (+ reindex), then the mood analysis of the new files.
  Future<void> afterDownload(List<String> paths) async {
    await scan.scanIncremental();
    final a = _analysisController;
    if (a != null) await _guard('analysis', a.runNow);
  }

  /// Writes pending queue/book progress (app going to the background).
  Future<void> flush() async {
    if (_disposal != null) return;
    await _guard('flush', playback.flush);
  }

  /// Releases the services when the application root is disposed.
  Future<void> dispose() => _disposal ??= _dispose();

  Future<void> _dispose() async {
    if (reco case final r?) await _guard('recommendations', r.dispose, timeout: _disposeTimeout);
    if (_analysisDispose case final d?) await _guard('analysis', d, timeout: _disposeTimeout);
    await _guard('book playback', bookPlayback.dispose, timeout: _disposeTimeout);
    await _guard('playback', playback.dispose, timeout: const Duration(seconds: 10));
    await _guard('engine', engine.dispose, timeout: _disposeTimeout);
    await _guard('settings applier', applier.dispose, timeout: _disposeTimeout);
    await _guard('scan', scan.dispose, timeout: _disposeTimeout);
    await _guard('context', context.dispose, timeout: _disposeTimeout);
    await _guard('track cache', trackCache.dispose, timeout: _disposeTimeout);
    await _guard('settings', settings.dispose, timeout: _disposeTimeout);
    await _guard('database', db.close, timeout: _disposeTimeout);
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

/// `embedding.mood` head indices (ml `MoodVector` raw order).
const moodHeadLayout = MoodHeadLayout(happy: 0, sad: 1, relaxed: 2, aggressive: 3, party: 4);

/// Cover bytes of [t]: a folder image file, or the embedded picture extracted by [extract].
Future<Uint8List?> readCoverBytes(Track t, Future<String?> Function(String path)? extract) async {
  final ref = t.coverRef;
  if (ref == null) return null;
  final path = ref.startsWith('/') ? ref : await extract?.call(t.path);
  if (path == null) return null;
  try {
    return await File(path).readAsBytes();
  } catch (_) {
    return null;
  }
}
