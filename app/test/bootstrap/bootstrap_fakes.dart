// drift is a dependency of oxwald_data (same pub workspace); tests open in-memory/file databases directly.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show QueryExecutor, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/bootstrap/app_services.dart';
import 'package:oxwald_app/bootstrap/platform_bindings.dart';
import 'package:oxwald_app/domain/lyrics.dart';
import 'package:oxwald_app/features/onboarding/onboarding_ports.dart';
import 'package:oxwald_app/integration/library/file_deleter.dart';
import 'package:oxwald_app/integration/media_session/oxwald_audio_handler.dart';
import 'package:oxwald_context/oxwald_context.dart' show HttpGetPort;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

import '../integration/playback/fake_audio_engine.dart';

/// [FakeAudioEngine] that records the crossfade.
class RecordingEngine extends FakeAudioEngine {
  final crossfades = <Duration>[];
  bool disposed = false;

  @override
  Future<void> setCrossfade(Duration duration) async => crossfades.add(duration);

  @override
  Future<void> dispose() async {
    disposed = true;
    await super.dispose();
  }
}

/// In-memory file system: [files] maps path → size; mtime is fixed.
class MemoryFileSystem implements FileSystemPort {
  final files = <String, int>{};

  @override
  Future<bool> exists(String path) async => files.containsKey(path);

  @override
  Future<List<FsChild>> listDir(String dir) async => [
    for (final p in files.keys)
      if (p.startsWith('$dir/') && !p.substring(dir.length + 1).contains('/')) FsChild(p.substring(dir.length + 1)),
  ];

  @override
  Future<Uint8List> readHead(String path, int maxBytes) async =>
      Uint8List.fromList(List.generate(maxBytes < 64 ? maxBytes : 64, (i) => path.hashCode + i & 0xff));

  @override
  Future<FsStat?> stat(String path) async {
    final size = files[path];
    return size == null ? null : FsStat(size: size, mtimeMs: 1000);
  }
}

class FakeHttp implements HttpGetPort {
  final requests = <Uri>[];

  @override
  Future<String> get(Uri uri) async {
    requests.add(uri);
    throw const SocketException('offline');
  }
}

class FakeLyrics implements LyricsRepository {
  @override
  Future<LyricsResult?> local(Track track) async => null;

  @override
  Future<bool> onlineLookupAllowed() async => false;

  @override
  Future<LyricsLookup> resolve(Track track, {bool userInitiated = false}) async =>
      const LyricsLookup(LyricsLookupStatus.skipped);
}

/// Mocked `oxwald_platform` channels: permissions, media store, tags, focus and output device.
class FakePlatform {
  FakePlatform({this.audio = 'granted'});

  /// Wire value of the audio permission (`granted`, `denied`, …); changeable mid-test.
  String audio;
  final mediaRows = <Map<String, Object?>>[];
  final calls = <String>[];
  final focusConfigs = <Map<Object?, Object?>>[];
  final _mediaChanges = StreamController<Object?>.broadcast();
  final _outputs = StreamController<Object?>.broadcast();
  final _focusEvents = StreamController<Object?>.broadcast();
  final extracted = <String>[];
  final deleted = <String>[];

  TestDefaultBinaryMessenger get _m => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// Installs the channel mocks (call in setUp; [uninstall] in tearDown).
  void install() {
    _m
      ..setMockMethodCallHandler(const MethodChannel(StoragePermissions.channelName), (call) async {
        calls.add('permissions.${call.method}');
        return {'audio': audio, 'notifications': 'granted', 'manageAllFiles': 'notApplicable'};
      })
      ..setMockMethodCallHandler(const MethodChannel(MediaStorePlatform.methodChannelName), (call) async {
        calls.add('media.${call.method}');
        return {'rows': mediaRows, 'lastId': mediaRows.length, 'hasMore': false};
      })
      ..setMockMethodCallHandler(const MethodChannel(TagReaderPlatform.channelName), (call) async {
        calls.add('tags.${call.method}');
        if (call.method == 'extractCover') {
          extracted.add((call.arguments as Map)['path'] as String);
          return '/cache/cover.jpg';
        }
        final paths = ((call.arguments as Map)['paths'] as List).cast<String>();
        return [
          for (final p in paths)
            {
              'path': p,
              'tags': {
                'title': p.split('/').last.split('.').first,
                'artist': 'Artist',
                'album': 'Album',
                'durationMs': 180000,
                'hasEmbeddedCover': true,
                'lyrics': '[00:01.00]Hello',
                'lyricsSynced': true,
              },
            },
        ];
      })
      ..setMockMethodCallHandler(const MethodChannel(MethodChannelAudioFocus.methodChannelName), (call) async {
        calls.add('focus.${call.method}');
        if (call.method == 'configure') focusConfigs.add(call.arguments as Map);
        return call.method == 'request' ? 'granted' : null;
      })
      ..setMockStreamHandler(
        const EventChannel(MediaStorePlatform.changesChannelName),
        _Forward(_mediaChanges.stream),
      )
      ..setMockStreamHandler(const EventChannel(EventChannelOutputDevice.channelName), _Forward(_outputs.stream))
      ..setMockStreamHandler(
        const EventChannel(MethodChannelAudioFocus.eventChannelName),
        _Forward(_focusEvents.stream),
      );
  }

  void uninstall() {
    for (final name in [
      StoragePermissions.channelName,
      MediaStorePlatform.methodChannelName,
      TagReaderPlatform.channelName,
      MethodChannelAudioFocus.methodChannelName,
    ]) {
      _m.setMockMethodCallHandler(MethodChannel(name), null);
    }
    for (final name in [
      MediaStorePlatform.changesChannelName,
      EventChannelOutputDevice.channelName,
      MethodChannelAudioFocus.eventChannelName,
    ]) {
      _m.setMockStreamHandler(EventChannel(name), null);
    }
  }

  void addTrack(int id, String path) => mediaRows.add({
    'id': id,
    'path': path,
    'size': 1000 + id,
    'mtimeMs': 1000,
    'durationMs': 180000,
    'title': 'T$id',
    'artist': 'Artist',
    'album': 'Album',
    'mimeType': 'audio/mpeg',
    'isMusic': true,
  });

  void mediaStoreChanged() => _mediaChanges.add(null);

  void outputDevice(String kind) => _outputs.add({'kind': kind, 'id': kind, 'name': kind});

  /// Channel implementations (as in production) with a recording file deleter.
  PlatformBindings bindings() {
    final tags = TagReaderPlatform();
    return PlatformBindings(
      focus: MethodChannelAudioFocus(),
      output: EventChannelOutputDevice(),
      mediaStore: MediaStorePlatform(),
      tags: tags,
      permissions: PlatformPermissionsPort(),
      extractCover: tags.extractCover,
      fileDeleter: _RecordingDeleter(deleted),
    );
  }
}

class _RecordingDeleter implements FileDeleter {
  _RecordingDeleter(this.deleted);

  final List<String> deleted;

  @override
  Future<Set<String>> delete(List<String> paths) async {
    deleted.addAll(paths);
    return paths.toSet();
  }
}

class _Forward extends MockStreamHandler {
  _Forward(this.source);

  final Stream<Object?> source;
  StreamSubscription<Object?>? _sub;

  @override
  void onListen(Object? arguments, MockStreamHandlerEventSink events) {
    _sub = source.listen(events.success);
  }

  @override
  void onCancel(Object? arguments) {
    _sub?.cancel();
  }
}

/// A temp-file database executor factory: every call opens the same file (state survives restarts).
class TempDb {
  TempDb() : dir = Directory.systemTemp.createTempSync('oxwald_boot') {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  }

  final Directory dir;
  File get file => File('${dir.path}/test.sqlite');

  Future<QueryExecutor> open() async => NativeDatabase(file);

  void delete() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }
}

/// Factories over [platform], [engine], [fs] and a [db] file; the media session is captured by [sessions].
BootstrapFactories testFactories({
  required FakePlatform platform,
  required RecordingEngine engine,
  required MemoryFileSystem fs,
  required TempDb db,
  List<OxwaldAudioHandler>? sessions,
  bool fakeLyrics = true,
  FakeHttp? http,
  AnalysisStarter? analysis,
  List<Uri>? opened,
}) => BootstrapFactories(
  openDatabase: db.open,
  platform: platform.bindings,
  engine: () => engine,
  mediaSession: sessions == null
      ? null
      : (builder) async {
          final h = builder();
          sessions.add(h);
          return h;
        },
  http: () => http ?? FakeHttp(),
  fileSystem: fs,
  clock: FakeClock(DateTime.utc(2026, 3, 2, 12)),
  lyrics: fakeLyrics ? (_, _) => FakeLyrics() : null,
  scanDebounce: const Duration(milliseconds: 10),
  analysis: analysis,
  reco: null,
  version: () async => '1.2.3',
  openUrl: (url) async {
    opened?.add(url);
    return true;
  },
);
