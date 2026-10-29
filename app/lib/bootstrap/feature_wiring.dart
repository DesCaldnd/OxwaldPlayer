import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart' show decodeFloat16Le;
import 'package:oxwald_platform/oxwald_platform.dart';

import '../domain/equalizer.dart';
import '../domain/playback.dart';
import '../features/player/background/median_cut.dart';
import '../features/player/background/mood_providers.dart';
import '../features/settings/settings_ports.dart';
import '../features/updates/update_checker.dart' as updates;
import '../integration/library/file_deleter.dart';

/// [EqualizerEngine] over the Kotlin `PlatformEqualizer` (pure delegation).
class PlatformEqualizerEngine implements EqualizerEngine {
  PlatformEqualizerEngine([PlatformEqualizer? platform]) : _p = platform ?? PlatformEqualizer();

  final PlatformEqualizer _p;

  @override
  Future<bool> isAvailable() => _p.isAvailable();

  @override
  Future<void> attach(int audioSessionId) => _p.attach(audioSessionId);

  @override
  Future<void> detach() => _p.detach();

  @override
  Future<List<double>> deviceBandFrequencies() => _p.deviceBandFrequencies();

  @override
  Future<void> apply({required List<double> frequenciesHz, required List<double> gainsDb, required double preampDb}) =>
      _p.apply(frequenciesHz: frequenciesHz, gainsDb: gainsDb, preampDb: preampDb);

  @override
  Future<void> setEnabled(bool enabled) => _p.setEnabled(enabled);
}

/// Equalizer state persisted in `settings` under [key].
class SettingsEqualizerStore implements EqualizerStore {
  SettingsEqualizerStore(this._db);

  static const key = 'eq.state';
  final OxwaldDatabase _db;

  @override
  Future<String?> read() => _db.settingsDao.getString(key);

  @override
  Future<void> write(String json) => _db.settingsDao.setString(key, json);
}

/// Update-checker key/value store in `settings` (`update.*`).
class SettingsUpdateKv implements updates.UpdateKvPort {
  SettingsUpdateKv(this._db);

  static const prefix = 'update.';
  final OxwaldDatabase _db;

  @override
  Future<String?> read(String key) => _db.settingsDao.getString('$prefix$key');

  @override
  Future<void> write(String key, String value) => _db.settingsDao.setString('$prefix$key', value);
}

/// Update-checker HTTP over `dart:io`.
class IoUpdateHttp implements updates.HttpGetPort {
  const IoUpdateHttp({this.timeout = const Duration(seconds: 15)});

  final Duration timeout;

  @override
  Future<updates.HttpResult> get(Uri url, {Map<String, String> headers = const {}}) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client.getUrl(url).timeout(timeout);
      headers.forEach(req.headers.set);
      final res = await req.close().timeout(timeout);
      return updates.HttpResult(res.statusCode, await res.transform(utf8.decoder).join().timeout(timeout));
    } finally {
      client.close(force: true);
    }
  }
}

/// System directory picker (SAF tree → filesystem path) through `file_picker`.
class SystemFolderPicker implements FolderPicker {
  const SystemFolderPicker();

  @override
  Future<String?> pickFolder() async {
    try {
      return await FilePicker.getDirectoryPath();
    } catch (_) {
      return null;
    }
  }
}

/// [FileDeleter] over the platform's MediaStore delete request (user confirmation on Android 11+).
class MediaFilesDeleter implements FileDeleter {
  MediaFilesDeleter([MediaFilesPlatform? platform]) : _p = platform ?? MediaFilesPlatform();

  final MediaFilesPlatform _p;

  @override
  Future<Set<String>> delete(List<String> paths) => _p.delete(paths);
}

/// Head order of the mood vector in `embedding.mood` (ml `MoodVector` raw indices).
const moodHeadTags = ['happy', 'sad', 'relaxed', 'aggressive'];

/// Feeds the animated player background ([MoodInput]) on every track change: valence/arousal and the dominant
/// head from the analysis embedding, palette from the cover.
class MoodBinding {
  MoodBinding({
    required OxwaldDatabase db,
    required Stream<PlaybackSnapshot> snapshots,
    required void Function(MoodInput input) sink,
    Future<String?> Function(String audioPath)? extractCover,
  }) : _db = db,
       _sink = sink,
       _extract = extractCover {
    _sub = snapshots.listen((s) {
      final id = s.current?.id;
      if (id == _trackId) return;
      _trackId = id;
      unawaited(_load(s.current).catchError((Object _) {}));
    }, onError: (Object _) {});
  }

  final OxwaldDatabase _db;
  final void Function(MoodInput input) _sink;
  final Future<String?> Function(String audioPath)? _extract;
  StreamSubscription<PlaybackSnapshot>? _sub;
  int? _trackId;

  /// Dominant tag of a decoded mood vector (largest of [moodHeadTags]); null when too short.
  static String? dominantTag(List<double> heads) {
    if (heads.length < moodHeadTags.length) return null;
    var best = 0;
    for (var i = 1; i < moodHeadTags.length; i++) {
      if (heads[i] > heads[best]) best = i;
    }
    return moodHeadTags[best];
  }

  Future<void> _load(Track? t) async {
    if (t == null) {
      _sink(const MoodInput());
      return;
    }
    final e = await _db.embeddingsDao.get(t.id);
    var input = MoodInput(
      valence: e?.valence,
      arousal: e?.arousal,
      dominantTag: e == null ? null : dominantTag(decodeFloat16Le(e.mood)),
    );
    if (_trackId != t.id) return;
    _sink(input);
    final path = await _coverPath(t);
    if (path == null) return;
    final colors = await coverColorsFromBytes(await File(path).readAsBytes());
    if (_trackId != t.id || colors.isEmpty) return;
    input = MoodInput(
      valence: input.valence,
      arousal: input.arousal,
      dominantTag: input.dominantTag,
      coverColors: colors,
    );
    _sink(input);
  }

  Future<String?> _coverPath(Track t) async {
    final ref = t.coverRef;
    if (ref == null) return null;
    if (ref.startsWith('/')) return ref;
    final ex = _extract;
    return ex == null ? null : ex(t.path);
  }

  Future<void> dispose() async => _sub?.cancel();
}
