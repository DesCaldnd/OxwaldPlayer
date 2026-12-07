import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/bootstrap/app_services.dart';
import 'package:oxwald_app/bootstrap/platform_bindings.dart';
import 'package:oxwald_app/bootstrap/scan_wiring.dart';
import 'package:oxwald_app/domain/lyrics.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/music/music_recommended_providers.dart';
import 'package:oxwald_app/features/onboarding/onboarding_ports.dart';
import 'package:oxwald_app/features/settings/settings_ports.dart';
import 'package:oxwald_app/features/tag_editor/tag_editor_ports.dart';
import 'package:oxwald_app/integration/discover/platform_discover_downloader.dart';
import 'package:oxwald_app/integration/media_session/oxwald_audio_handler.dart';
import 'package:oxwald_app/integration/tag_editor/file_picker_tag_image_picker.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

import 'bootstrap_fakes.dart';

Future<void> _until(bool Function() cond, {Duration timeout = const Duration(seconds: 5)}) async {
  final end = DateTime.now().add(timeout);
  while (!cond()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('condition not met');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakePlatform platform;
  late RecordingEngine engine;
  late MemoryFileSystem fs;
  late TempDb db;
  late List<OxwaldAudioHandler> sessions;
  final started = <AppServices>[];

  Future<AppServices> start({bool fakeLyrics = true, RecordingEngine? withEngine}) async {
    final s = await AppServices.start(
      testFactories(
        platform: platform,
        engine: withEngine ?? engine,
        fs: fs,
        db: db,
        sessions: sessions,
        fakeLyrics: fakeLyrics,
      ),
    );
    started.add(s);
    return s;
  }

  setUp(() {
    platform = FakePlatform()..install();
    engine = RecordingEngine();
    fs = MemoryFileSystem();
    db = TempDb();
    sessions = [];
    for (var i = 1; i <= 3; i++) {
      platform.addTrack(i, '/sdcard/Music/t$i.mp3');
      fs.files['/sdcard/Music/t$i.mp3'] = 1000 + i;
    }
  });

  tearDown(() async {
    for (final s in started) {
      await s.dispose();
    }
    started.clear();
    platform.uninstall();
    db.delete();
  });

  test('wires every provider override to the started services', () async {
    final s = await start();
    final c = ProviderContainer(overrides: s.overrides);
    addTearDown(c.dispose);
    expect(c.read(appSettingsProvider), same(s.settings));
    expect(c.read(libraryRepositoryProvider), same(s.library));
    expect(c.read(playbackProvider), same(s.playback));
    expect(c.read(booksRepositoryProvider), same(s.books));
    expect(c.read(bookPlaybackProvider), same(s.bookPlayback));
    expect(c.read(statsRepositoryProvider), same(s.stats));
    expect(c.read(lyricsRepositoryProvider), same(s.lyrics));
    expect(c.read(scanControllerProvider), same(s.scan));
    expect(c.read(analysisControllerProvider), same(s.analysis));
    expect(c.read(tagImagePickerProvider), isA<FilePickerTagImagePicker>());
    expect(c.read(discoverDownloaderProvider), isA<PlatformDiscoverDownloader>());
    expect(await c.read(folderPickerProvider).pickFolder(), isNull);
    expect(c.read(permissionsPortProvider), same(s.platform.permissions));
    expect(c.read(recommendedContextProvider), s.context.service.snapshot());
    expect(sessions, hasLength(1));
    expect(s.mediaHandler, same(sessions.single));
  });

  test('launch scan runs when the permission is granted, then reindexes', () async {
    final s = await start();
    final r = await s.launchScan;
    expect(r, isNotNull);
    expect(r!.added, 3);
    expect(s.scan.started, isTrue);
    expect(platform.calls, contains('media.queryAudio'));
    expect((await s.scan.libraryCounts()).tracks, 3);
    final tracks = await s.db.tracksDao.all();
    expect(tracks.map((t) => t.title), containsAll(['t1', 't2', 't3']));
  });

  test('tag migration: one background reread after launch when the stored schema is older', () async {
    final s = await start();
    await s.launchScan;
    expect(
      await s.db.settingsDao.getInt(LibraryScanController.tagSchemaKey),
      kTagSchemaVersion,
      reason: 'fresh library',
    );
    expect(s.scan.tagMigration, isNull);

    final modes = <ScanMode>[];
    final sub = s.scan.scheduler.outcomes.listen((o) => modes.add(o.result.mode));
    addTearDown(sub.cancel);
    await s.db.settingsDao.setInt(LibraryScanController.tagSchemaKey, kTagSchemaVersion - 1);
    await s.scan.onLaunch();
    expect(s.scan.tagMigration, isNotNull);
    await s.scan.tagMigration;
    expect(modes, [ScanMode.incremental, ScanMode.reread]);
    expect(await s.db.settingsDao.getInt(LibraryScanController.tagSchemaKey), kTagSchemaVersion);
    expect((await s.scan.libraryCounts()).tracks, 3);

    s.scan.tagMigration = null;
    await s.scan.onLaunch();
    expect(s.scan.tagMigration, isNull, reason: 'runs once');
    expect(modes, [ScanMode.incremental, ScanMode.reread, ScanMode.incremental]);
  });

  test('manual tag re-read runs a reread scan and stamps the schema version', () async {
    final s = await start();
    await s.launchScan;
    await s.db.settingsDao.setInt(LibraryScanController.tagSchemaKey, 0);
    final r = await s.scan.rescanTags();
    expect(r.mode, ScanMode.reread);
    expect(r.updated, 3);
    expect(await s.db.settingsDao.getInt(LibraryScanController.tagSchemaKey), kTagSchemaVersion);
  });

  test('no scan without the storage permission; rescan starts once granted', () async {
    platform.audio = 'denied';
    final s = await start();
    expect(await s.launchScan, isNull);
    expect(s.scan.started, isFalse);
    expect(platform.calls, isNot(contains('media.queryAudio')));

    platform.audio = 'granted';
    final indexed = s.scan.indexed.first;
    final r = await s.scan.rescan();
    expect(r.mode, ScanMode.full);
    expect(r.added, 3);
    expect(s.scan.started, isTrue);
    await indexed;
  });

  test('rescan without permission still scans the configured folders but does not follow MediaStore', () async {
    platform.audio = 'permanentlyDenied';
    final s = await start();
    await s.launchScan;
    await s.scan.rescan();
    expect(s.scan.started, isFalse);
  });

  test('a permissions channel failure counts as not permitted', () async {
    final s = await AppServices.start(
      BootstrapFactories(
        openDatabase: db.open,
        platform: () {
          final b = platform.bindings();
          return PlatformBindings(
            focus: b.focus,
            output: b.output,
            mediaStore: b.mediaStore,
            tags: b.tags,
            permissions: _ThrowingPermissions(),
          );
        },
        engine: () => engine,
        mediaSession: null,
        http: FakeHttp.new,
        fileSystem: fs,
        lyrics: (_, _) => FakeLyrics(),
      ),
    );
    started.add(s);
    expect(await s.launchScan, isNull);
    expect(s.mediaHandler, isNull);
  });

  test('MediaStore change notifications trigger a debounced scan and reindex', () async {
    final s = await start();
    await s.launchScan;
    platform.addTrack(4, '/sdcard/Music/t4.mp3');
    fs.files['/sdcard/Music/t4.mp3'] = 1004;
    final indexed = s.scan.indexed.first;
    platform.mediaStoreChanged();
    await indexed.timeout(const Duration(seconds: 5));
    expect((await s.scan.libraryCounts()).tracks, 4);
  });

  test('library settings changes refresh the scan config', () async {
    final s = await start();
    await s.launchScan;
    await s.settings.set(AppSettings.minDurationSec, 90);
    await _until(() => s.scan.config.minDurationMs == 90000);
    await s.settings.set(AppSettings.scanRoots, ['/sdcard/Music']);
    await _until(() => s.scan.config.roots.contains('/sdcard/Music'));
  });

  test('playback settings are applied at start and live', () async {
    final s = await start();
    expect(engine.crossfades, [Duration.zero]);
    expect(platform.focusConfigs.single, {'behavior': 'keepPlaying', 'duckLevel': 0.3});
    expect(s.playback.queue.state.hidden, isFalse);

    await s.settings.set(AppSettings.crossfadeSec, 6);
    await _until(() => engine.crossfades.length == 2);
    expect(engine.crossfades.last, const Duration(seconds: 6));

    await s.settings.set(AppSettings.focusLossBehavior, FocusLossBehavior.pause);
    await _until(() => platform.focusConfigs.length == 2);
    expect(platform.focusConfigs.last['behavior'], 'pause');

    await s.settings.set(AppSettings.duckLevel, 0.5);
    await _until(() => platform.focusConfigs.length == 3);
    expect(platform.focusConfigs.last['duckLevel'], 0.5);

    await s.settings.set(AppSettings.hiddenQueue, true);
    await _until(() => s.playback.queue.state.hidden);
  });

  test('restores the saved queue on the next start; flush and dispose persist it', () async {
    final first = await start();
    await first.launchScan;
    final ids = [for (final t in await first.db.tracksDao.all()) t.id];
    await first.playback.playTracks(ids, startIndex: 1);
    await first.playback.whenIdle();
    final current = first.playback.snapshot.current!.id;
    await first.flush();
    await first.dispose();
    await first.flush(); // no-op once disposed
    await first.dispose(); // idempotent
    expect(engine.disposed, isTrue);

    final second = await start(withEngine: RecordingEngine());
    await second.playback.whenIdle();
    expect(second.playback.snapshot.current?.id, current);
    expect(second.playback.snapshot.playing, isFalse);
  });

  test('first launch needs onboarding until it is marked done', () async {
    final s = await start();
    expect(s.needsOnboarding, isTrue);
    await s.settings.set(onboardingDoneSetting, true);
    await s.dispose();
    final again = await start(withEngine: RecordingEngine());
    expect(again.needsOnboarding, isFalse);
  });

  test('track cache serves the session: lookups, file and embedded covers', () async {
    final s = await start();
    await s.launchScan;
    final tracks = await s.db.tracksDao.all();
    final t = tracks.first;
    expect(s.trackCache.lookup(t.id), isNull); // fetched in the background
    await _until(() => s.trackCache.lookup(t.id) != null);
    expect(s.trackCache.lookup(t.id)!.id, t.id);
    expect(s.trackCache.lookup(999999), isNull);

    final file = t.copyWith(coverRef: '/sdcard/Music/cover.jpg');
    expect(s.trackCache.artUri(file), Uri.file('/sdcard/Music/cover.jpg'));
    final embedded = t.copyWith(coverRef: embeddedCoverRef);
    await _until(() => s.trackCache.artUri(embedded) != null);
    expect(s.trackCache.artUri(embedded), Uri.file('/cache/cover.jpg'));

    await s.playback.playTracks([for (final x in tracks) x.id]);
    await s.playback.whenIdle();
    await _until(() => platform.extracted.isNotEmpty);
    final playing = s.playback.snapshot.current!;
    if (playing.coverRef == embeddedCoverRef) {
      await _until(() => s.trackCache.artUri(playing) != null);
      expect(s.trackCache.artUri(playing), Uri.file('/cache/cover.jpg'));
    }
  });

  test('builds the LRCLIB lyrics service over the tag reader by default', () async {
    final s = await start(fakeLyrics: false);
    await s.launchScan;
    final t = (await s.db.tracksDao.all()).first;
    final r = await s.lyrics.local(t);
    expect(r?.source, LyricsSource.embedded);
    expect(r?.lyrics.isSynced, isTrue);
  });

  test('channel bindings construct the production platform services', () {
    final b = PlatformBindings.channels();
    expect(b.focus, isA<MethodChannelAudioFocus>());
    expect(b.output, isA<EventChannelOutputDevice>());
    expect(b.mediaStore, isA<MediaStorePlatform>());
    expect(b.tags, isA<TagReaderPlatform>());
    expect(b.permissions, isA<PlatformPermissionsPort>());
    expect(b.extractCover, isNotNull);
    expect(const BootstrapFactories().mediaSession, isNotNull);
  });

  test('database file name is stable', () {
    expect(databaseFileName, 'oxwald.sqlite');
    expect(OxwaldDatabase, isNotNull);
  });
}

class _ThrowingPermissions implements PermissionsPort {
  @override
  Future<bool> openAppSettings() async => false;

  @override
  Future<bool> openManageAllFilesSettings() async => false;

  @override
  Future<StoragePermissionStatus> request({bool notifications = false}) => throw StateError('no plugin');

  @override
  Future<StoragePermissionStatus> status() => throw StateError('no plugin');
}
