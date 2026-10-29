import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/bootstrap/app_services.dart';
import 'package:oxwald_app/bootstrap/context_wiring.dart';
import 'package:oxwald_app/bootstrap/feature_wiring.dart';
import 'package:oxwald_app/bootstrap/lyrics_wiring.dart';
import 'package:oxwald_app/bootstrap/stats_wiring.dart';
import 'package:oxwald_app/domain/library_repository.dart';
import 'package:oxwald_app/domain/lyrics.dart';
import 'package:oxwald_app/domain/playback.dart';
import 'package:oxwald_app/features/lyrics/logic/lyrics_service.dart' as lyrics;
import 'package:oxwald_app/features/player/background/mood_providers.dart';
import 'package:oxwald_app/integration/library/db_library_repository.dart';
import 'package:oxwald_context/oxwald_context.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart' hide TrackStats;
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart' show embeddedCoverRef;
import 'package:oxwald_platform/oxwald_platform.dart';
import 'package:oxwald_stats/oxwald_stats.dart' show StatsPeriod;

class _Output implements OutputDevicePlatform {
  final ctl = StreamController<OutputDevice>.broadcast();

  @override
  Stream<OutputDevice> get devices => ctl.stream;
}

class _Files implements lyrics.LyricsFiles {
  final files = <String, String>{};

  @override
  Future<String?> readText(String path) async => files[path];

  @override
  Future<bool> writeText(String path, String content) async {
    files[path] = content;
    return true;
  }
}

class _NoHttp implements lyrics.HttpGetPort {
  @override
  Future<lyrics.HttpResponse> get(Uri uri, {Map<String, String> headers = const {}}) async =>
      const lyrics.HttpResponse(404, '');
}

Track _track(int id, {String? cover}) => Track(
  id: id,
  path: '/m/$id.mp3',
  size: 1,
  mtime: 1,
  durationMs: 1000,
  title: 'T$id',
  artist: 'A',
  albumArtist: '',
  album: 'B',
  genre: '',
  format: 'mp3',
  coverRef: cover,
  kind: TrackKind.music,
  addedAt: 0,
);

Uint8List _half(List<double> v) {
  // Float16 little-endian of simple values: 0.0 → 0x0000, 1.0 → 0x3C00, 0.5 → 0x3800.
  final out = <int>[];
  for (final x in v) {
    final h = x == 1.0 ? 0x3C00 : (x == 0.5 ? 0x3800 : 0);
    out
      ..add(h & 0xff)
      ..add(h >> 8);
  }
  return Uint8List.fromList(out);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OxwaldDatabase db;
  setUp(() => db = OxwaldDatabase(NativeDatabase.memory(), clock: FakeClock(DateTime.utc(2026, 3, 2, 12))));
  tearDown(() => db.close());

  Future<int> insertTrack(String path, {String? cover}) async =>
      (await db.tracksDao.upsertAll([_track(0, cover: cover).copyWith(path: path)])).single;

  group('context', () {
    test('output devices map to audio routes that classify back to the same output', () async {
      final out = _Output();
      final port = OutputDeviceRoutePort(out);
      expect(port.current(), isNull);
      for (final o in AudioOutput.values) {
        out.ctl.add(OutputDevice(kind: o, id: o.name, name: ''));
        await Future<void>.delayed(Duration.zero);
        expect(AudioOutputMapper.map(port.current()), o);
      }
      await port.dispose();
    });

    test('context wiring: weather follows the setting; snapshot works without location', () async {
      final settings = AppSettings(db);
      final out = _Output();
      final w = ContextWiring(settings: settings, output: out, http: IoHttpGetPort(), clock: db.clock);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(w.weather.enabled, isTrue);
      await settings.set(AppSettings.weatherEnabled, false);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(w.weather.enabled, isFalse);
      out.ctl.add(const OutputDevice(kind: AudioOutput.car, id: 'c', name: 'car'));
      await Future<void>.delayed(Duration.zero);
      final ctx = await w.snapshot();
      expect(ctx!.output, AudioOutput.car);
      expect(await const DisabledLocationPort().lastKnown(), isNull);
      expect(const UnknownActivityPort().current(), ActivityKind.unknown);
      await w.dispose();
      await settings.dispose();
    });

    test(
      'IoHttpGetPort returns 2xx bodies and throws otherwise',
      () => HttpOverrides.runWithHttpOverrides(() async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((req) {
          req.response.statusCode = req.uri.path == '/ok' ? 200 : 500;
          req.response.write('body');
          req.response.close();
        });
        final http = IoHttpGetPort();
        expect(await http.get(Uri.parse('http://127.0.0.1:${server.port}/ok')), 'body');
        await expectLater(http.get(Uri.parse('http://127.0.0.1:${server.port}/err')), throwsA(isA<HttpException>()));
        final up = const IoUpdateHttp();
        final r = await up.get(Uri.parse('http://127.0.0.1:${server.port}/ok'), headers: {'x': 'y'});
        expect((r.status, r.body), (200, 'body'));
        http.close();
        await server.close(force: true);
      }, _Direct()),
    );
  });

  group('stats', () {
    test('mood coordinates are normalised from 1..9 to −1..1', () {
      final m = moodCoordinatesOf(9, 1);
      expect((m.valence, m.arousal), (1.0, -1.0));
      final c = moodCoordinatesOf(5, 7);
      expect((c.valence, c.arousal), (0.0, 0.5));
      expect(moodCoordinatesOf(20, -3).valence, 1.0);
    });

    test('stats repository aggregates events and passes moods', () async {
      final id = await insertTrack('/m/a.mp3');
      await db.embeddingsDao.put(
        EmbeddingRow(
          trackId: id,
          backbone: Uint8List(0),
          mood: _half([1, 0, 0.5, 0]),
          style: Uint8List(0),
          valence: 7,
          arousal: 3,
          modelVer: 'v1',
          analyzedAt: 0,
        ),
      );
      final repo = DbStatsRepository(db, clock: db.clock);
      final user = await repo.userStats(StatsPeriod.allTime);
      expect(user, isNotNull);
      final track = await repo.trackStats(id);
      expect(track.mood?.valence, 0.5);
      expect(track.mood?.arousal, -0.5);
      expect((await repo.tracksByIds([999, id])).map((t) => t.id), [id]);
    });

    test('analysis fallback reports the analyzed share; folder picker fallback cancels', () async {
      final lib = DbLibraryRepository(db);
      final a = LibraryAnalysisController(lib);
      final first = await a.watch().first;
      expect((first.done, first.total), (0, 0));
      await a.runNow();
      expect(await const UnavailableFolderPicker().pickFolder(), isNull);
    });
  });

  group('lyrics', () {
    test('settings kv, sidecar lookup and wifi/online heuristics', () async {
      final kv = SettingsLyricsKv(db);
      await kv.set('k', 'v');
      expect(await kv.get('k'), 'v');
      expect(await db.settingsDao.getString('${SettingsLyricsKv.prefix}k'), 'v');

      final settings = AppSettings(db);
      final files = _Files()..files['/m/1.lrc'] = '[00:01.00]Line';
      var wifi = false;
      final repo = buildLyricsRepository(
        db: db,
        settings: settings,
        files: files,
        http: _NoHttp(),
        isOnline: () async => false,
        onWifi: () async => wifi,
      );
      final r = await repo.local(_track(1));
      expect(r?.source, LyricsSource.sidecar);
      expect(await repo.onlineLookupAllowed(), isFalse);
      wifi = true;
      await settings.set(AppSettings.autoLyricsOnWifi, true);
      final res = await repo.resolve(_track(2));
      expect(res.status, isNot(LyricsLookupStatus.found));
      expect(await onWifiInterface(), isA<bool>());
      expect(await dnsReachable(host: 'invalid.invalid', timeout: const Duration(milliseconds: 300)), isFalse);
      await settings.dispose();
    });
  });

  group('feature adapters', () {
    test('equalizer engine delegates to the platform channel', () async {
      final calls = <MethodCall>[];
      final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        ..setMockMethodCallHandler(const MethodChannel(PlatformEqualizer.channelName), (c) async {
          calls.add(c);
          return switch (c.method) {
            'isAvailable' => true,
            'deviceBandFrequencies' => [60, 230.0],
            _ => null,
          };
        });
      addTearDown(() => m.setMockMethodCallHandler(const MethodChannel(PlatformEqualizer.channelName), null));
      final eq = PlatformEqualizerEngine();
      expect(await eq.isAvailable(), isTrue);
      await eq.attach(7);
      expect(await eq.deviceBandFrequencies(), [60.0, 230.0]);
      await eq.apply(frequenciesHz: const [60], gainsDb: const [2], preampDb: -1);
      await eq.setEnabled(true);
      await eq.detach();
      expect(calls.map((c) => c.method), [
        'isAvailable',
        'attach',
        'deviceBandFrequencies',
        'apply',
        'setEnabled',
        'detach',
      ]);
    });

    test('settings-backed equalizer and update stores', () async {
      final eq = SettingsEqualizerStore(db);
      expect(await eq.read(), isNull);
      await eq.write('{"a":1}');
      expect(await eq.read(), '{"a":1}');
      final kv = SettingsUpdateKv(db);
      await kv.write('last', '1');
      expect(await kv.read('last'), '1');
    });

    test('media files deleter delegates to the platform', () async {
      final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        ..setMockMethodCallHandler(const MethodChannel(MediaFilesPlatform.channelName), (c) async => null);
      addTearDown(() => m.setMockMethodCallHandler(const MethodChannel(MediaFilesPlatform.channelName), null));
      expect(await MediaFilesDeleter().delete(const []), isEmpty);
      expect(await const SystemFolderPicker().pickFolder(), isNull);
    });

    test('dominant mood tag', () {
      expect(MoodBinding.dominantTag(const [0.1, 0.7, 0.2, 0.0]), 'sad');
      expect(MoodBinding.dominantTag(const [0.1]), isNull);
    });

    test('mood binding feeds valence/arousal, dominant tag and cover colours per track', () async {
      final dir = Directory.systemTemp.createTempSync('mood');
      addTearDown(() => dir.deleteSync(recursive: true));
      // 1×1 red PNG.
      final png = File('${dir.path}/c.png')
        ..writeAsBytesSync(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==',
          ),
        );
      final id = await insertTrack('/m/x.mp3', cover: embeddedCoverRef);
      await db.embeddingsDao.put(
        EmbeddingRow(
          trackId: id,
          backbone: Uint8List(0),
          mood: _half([0, 0, 1, 0]),
          style: Uint8List(0),
          valence: 6,
          arousal: 4,
          modelVer: 'v1',
          analyzedAt: 0,
        ),
      );
      final snaps = StreamController<PlaybackSnapshot>.broadcast();
      final inputs = <MoodInput>[];
      final b = MoodBinding(db: db, snapshots: snaps.stream, sink: inputs.add, extractCover: (_) async => png.path);
      final t = (await db.tracksDao.byId(id))!;
      snaps.add(PlaybackSnapshot(current: t));
      snaps.add(PlaybackSnapshot(current: t, positionMs: 5)); // same track: ignored
      for (var i = 0; i < 100 && inputs.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(inputs.first.valence, 6);
      expect(inputs.first.dominantTag, 'relaxed');
      expect(inputs.last.coverColors, isNotEmpty);
      snaps.add(const PlaybackSnapshot());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(inputs.last.hasMood, isFalse);
      await b.dispose();
      await snaps.close();
    });

    test('cover bytes come from a file cover or the extracted embedded picture', () async {
      final dir = Directory.systemTemp.createTempSync('cover');
      addTearDown(() => dir.deleteSync(recursive: true));
      final f = File('${dir.path}/c.jpg')..writeAsBytesSync([1, 2, 3]);
      expect(await readCoverBytes(_track(1), null), isNull);
      expect(await readCoverBytes(_track(1, cover: f.path), null), [1, 2, 3]);
      expect(await readCoverBytes(_track(1, cover: embeddedCoverRef), (_) async => f.path), [1, 2, 3]);
      expect(await readCoverBytes(_track(1, cover: embeddedCoverRef), (_) async => null), isNull);
      expect(await readCoverBytes(_track(1, cover: '/nope/x.jpg'), null), isNull);
    });

    test('device ABIs put the running one first', () {
      expect(AppServices.deviceAbis('android_x64'), ['x86_64', 'arm64-v8a', 'armeabi-v7a']);
      expect(AppServices.deviceAbis('android_arm'), ['armeabi-v7a', 'arm64-v8a']);
      expect(AppServices.deviceAbis('linux_x64'), ['arm64-v8a', 'armeabi-v7a']);
      expect(AppServices.deviceAbis(), isNotEmpty);
    });

    test('connection pragmas enable WAL', () async {
      final dir = Directory.systemTemp.createTempSync('wal');
      addTearDown(() => dir.deleteSync(recursive: true));
      final d = OxwaldDatabase(NativeDatabase(File('${dir.path}/x.sqlite'), setup: configureConnection));
      final mode = await d.customSelect('PRAGMA journal_mode').getSingle();
      expect(mode.data.values.single, 'wal');
      await d.close();
    });

    test('library counts helper types exist', () {
      expect(const TrackQuery().kind, TrackKind.music);
    });
  });
}

/// Loopback requests must not go through the sandbox proxy.
class _Direct extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => super.createHttpClient(context)..findProxy = (_) => 'DIRECT';
}
