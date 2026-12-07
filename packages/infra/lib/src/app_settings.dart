import 'dart:async';
import 'dart:convert';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_library/oxwald_library.dart';

/// App theme (pure-Dart mirror of Flutter's `ThemeMode`).
enum AppThemeMode { system, light, dark }

/// A typed setting: storage key, default and string codec. Values that fail
/// to decode read as [defaultValue]; [normalize] clamps written/read values.
class Setting<T> {
  const Setting(this.key, this.defaultValue, this._decode, this._encode, [this._normalize]);

  final String key;
  final T defaultValue;
  final T? Function(String raw) _decode;
  final String Function(T value) _encode;
  final T Function(T value)? _normalize;

  T normalize(T value) => _normalize == null ? value : _normalize(value);

  T decode(String? raw) {
    if (raw == null) return defaultValue;
    try {
      final v = _decode(raw);
      return v == null ? defaultValue : normalize(v);
    } catch (_) {
      return defaultValue;
    }
  }

  String encode(T value) => _encode(normalize(value));

  @override
  String toString() => 'Setting($key)';
}

bool? _bool(String raw) => switch (raw) {
  'true' => true,
  'false' => false,
  _ => null,
};

Setting<bool> _b(String key, bool def) => Setting<bool>(key, def, _bool, (v) => '$v');

Setting<int> _i(String key, int def, {int min = 0, int? max}) =>
    Setting<int>(key, def, int.tryParse, (v) => '$v', (v) => v < min ? min : (max != null && v > max ? max : v));

Setting<double> _d(String key, double def, {double min = 0, double? max}) => Setting<double>(
  key,
  def,
  double.tryParse,
  (v) => '$v',
  (v) => !v.isFinite ? def : (v < min ? min : (max != null && v > max ? max : v)),
);

Setting<E> _e<E extends Enum>(String key, E def, List<E> values) =>
    Setting<E>(key, def, (raw) => values.asNameMap()[raw], (v) => v.name);

Setting<List<String>> _list(String key) => Setting<List<String>>(
  key,
  const [],
  (raw) => List.unmodifiable([for (final e in jsonDecode(raw) as List<Object?>) e! as String]),
  jsonEncode,
);

/// Typed settings repository over [SettingsDao] (strings / JSON in the
/// `settings` table) with defaults and change notifications.
class AppSettings {
  AppSettings(this.db);

  final OxwaldDatabase db;
  final _changes = StreamController<String>.broadcast();

  // ---------------------------------------------------------------- library
  static final scanRoots = _list('library.scan_roots');
  static final folderBlacklist = _list('library.folder_blacklist');
  static final minDurationSec = _i('library.min_duration_sec', 30);
  static final useMediaStore = _b('library.use_media_store', true);

  static final shareActivityCard = _b('ecosystem.share_activity_card', false);

  // ---------------------------------------------------------------- playback
  /// keepPlaying = "continue except calls".
  static final focusLossBehavior = _e('playback.focus_loss', FocusLossBehavior.keepPlaying, FocusLossBehavior.values);
  static final duckLevel = _d('playback.duck_level', 0.3, max: 1);
  static final hiddenQueue = _b('playback.hidden_queue', false);
  static final crossfadeSec = _i('playback.crossfade_sec', 0, max: 12);
  static final gapless = _b('playback.gapless', true);
  static final replayGain = _e('playback.replay_gain', ReplayGainMode.off, ReplayGainMode.values);
  static final dislikedExcludedFromShuffle = _b('playback.disliked_excluded_from_shuffle', true);

  // ---------------------------------------------------------------- books
  static final resumeRewindSec = _i('books.resume_rewind_sec', 3);
  static final skipBackSec = _i('books.skip_back_sec', 15);
  static final skipForwardSec = _i('books.skip_forward_sec', 30);

  // ---------------------------------------------------------------- timer
  static final sleepFadeSec = _i('timer.sleep_fade_sec', 30);
  static final shakeToExtend = _b('timer.shake_to_extend', false);

  // ---------------------------------------------------------------- recommendations
  static final similarityAlpha = _d('reco.similarity_alpha', 0.75, max: 1);
  static final analysisOnlyCharging = _b('reco.analysis_only_charging', true);
  static final onlineRecommendations = _b('reco.online', false);
  static final autoLyricsOnWifi = _b('lyrics.auto_on_wifi', false);

  // ---------------------------------------------------------------- context
  static final weatherEnabled = _b('context.weather', true);
  static final locationEnabled = _b('context.location', true);

  // ---------------------------------------------------------------- appearance
  static final dynamicBackground = _b('ui.dynamic_background', true);
  static final backgroundIntensity = _d('ui.background_intensity', 1.0);
  static final themeMode = _e('ui.theme_mode', AppThemeMode.dark, AppThemeMode.values);
  static final materialYou = _b('ui.material_you', false);

  /// BCP-47 tag (`ru`, `en`); `system` = follow the device.
  static final locale = Setting<String>('ui.locale', 'system', (r) => r.trim().isEmpty ? null : r.trim(), (v) => v);

  static final List<Setting<Object?>> all = [
    scanRoots,
    folderBlacklist,
    minDurationSec,
    useMediaStore,
    focusLossBehavior,
    duckLevel,
    hiddenQueue,
    crossfadeSec,
    gapless,
    replayGain,
    dislikedExcludedFromShuffle,
    resumeRewindSec,
    skipBackSec,
    skipForwardSec,
    sleepFadeSec,
    shakeToExtend,
    similarityAlpha,
    analysisOnlyCharging,
    onlineRecommendations,
    autoLyricsOnWifi,
    weatherEnabled,
    locationEnabled,
    dynamicBackground,
    backgroundIntensity,
    themeMode,
    materialYou,
    locale,
  ];

  /// Keys changed through this repository (set/reset).
  Stream<String> get changes => _changes.stream;

  Future<T> get<T>(Setting<T> s) async => s.decode(await db.settingsDao.getString(s.key));

  /// Stores the normalized value and notifies [changes].
  Future<void> set<T>(Setting<T> s, T value) async {
    await db.settingsDao.setString(s.key, s.encode(value));
    _emit(s.key);
  }

  /// Back to the default.
  Future<void> reset<T>(Setting<T> s) async {
    await db.settingsDao.remove(s.key);
    _emit(s.key);
  }

  /// Current value, then every change (also writes made by other
  /// [AppSettings] instances over the same database), without duplicates.
  Stream<T> watch<T>(Setting<T> s) {
    T? last;
    var first = true;
    return db.settingsDao.watchString(s.key).map(s.decode).where((v) {
      final emit = first || !_equal(v, last);
      first = false;
      last = v;
      return emit;
    });
  }

  static bool _equal(Object? a, Object? b) {
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i]) return false;
      }
      return true;
    }
    return a == b;
  }

  /// Every setting with its current value (defaults included).
  Future<Map<String, Object?>> snapshot() async {
    final raw = await db.settingsDao.all();
    return {for (final s in all) s.key: s.decode(raw[s.key])};
  }

  /// [ScanConfig] from the library settings.
  Future<ScanConfig> scanConfig() async => ScanConfig(
    roots: await get(scanRoots),
    blacklist: await get(folderBlacklist),
    minDurationMs: await get(minDurationSec) * 1000,
    useMediaStore: await get(useMediaStore),
  );

  void _emit(String key) {
    if (!_changes.isClosed) _changes.add(key);
  }

  Future<void> dispose() => _changes.close();
}
