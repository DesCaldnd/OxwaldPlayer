import 'dart:async';

/// Playback speed rules (§5.2).
abstract final class PlaybackSpeed {
  static const double min = 0.25;
  static const double max = 3.0;

  /// Step of the −/+ buttons.
  static const double step = 0.05;
  static const double normal = 1.0;
  static const List<double> presets = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0];

  /// Steps per 1.0; speeds are kept as an integer number of steps to avoid
  /// float drift (`1.0 + 0.05 * 3 != 1.15` in IEEE arithmetic).
  static const int _perUnit = 20;

  /// Clamps [speed] to [min]..[max] and rounds it to the nearest [step].
  /// Non-finite input yields [normal].
  static double normalize(double speed) {
    if (!speed.isFinite) return normal;
    final steps = (speed * _perUnit).round().clamp((min * _perUnit).round(), (max * _perUnit).round());
    return steps / _perUnit;
  }

  /// Speed after pressing "+".
  static double increment(double speed) => normalize(normalize(speed) + step);

  /// Speed after pressing "−".
  static double decrement(double speed) => normalize(normalize(speed) - step);

  static bool canIncrement(double speed) => normalize(speed) < max;
  static bool canDecrement(double speed) => normalize(speed) > min;
}

/// What a speed applies to: music shares one global speed, every book has
/// its own (§5.2).
final class SpeedTarget {
  const SpeedTarget.music() : bookId = null;
  const SpeedTarget.book(int this.bookId);

  /// Null for music.
  final int? bookId;
  bool get isBook => bookId != null;

  @override
  bool operator ==(Object other) => other is SpeedTarget && other.bookId == bookId;

  @override
  int get hashCode => bookId.hashCode;

  @override
  String toString() => isBook ? 'SpeedTarget.book($bookId)' : 'SpeedTarget.music()';
}

/// Persistence port for speeds (implemented by `data`: settings + `book.speed`).
abstract interface class SpeedStore {
  /// Stored global music speed, null when never set.
  Future<double?> musicSpeed();
  Future<void> setMusicSpeed(double speed);

  /// Stored speed of a book, null when never set.
  Future<double?> bookSpeed(int bookId);
  Future<void> setBookSpeed(int bookId, double speed);

  /// Stored "keep pitch" flag, null when never set.
  Future<bool?> keepPitch();
  Future<void> setKeepPitch(bool value);
}

/// A speed change the engine should apply when [target] is playing.
class SpeedChange {
  const SpeedChange(this.target, this.speed);
  final SpeedTarget target;
  final double speed;
}

/// Resolves and changes playback speed (§5.2). Values are cached after the
/// first read; all values pass through [PlaybackSpeed.normalize].
class SpeedController {
  SpeedController(this._store);

  final SpeedStore _store;
  double? _music;
  final _books = <int, double>{};
  bool? _keepPitch;
  final _changes = StreamController<SpeedChange>.broadcast(sync: true);
  final _pitch = StreamController<bool>.broadcast(sync: true);

  /// Emits after every successful [setSpeed]/[increment]/[decrement].
  Stream<SpeedChange> get changes => _changes.stream;

  /// Emits after [setKeepPitch].
  Stream<bool> get keepPitchChanges => _pitch.stream;

  /// Speed to use for [target]. Books never inherit the music speed: a book
  /// without its own value plays at 1.0.
  Future<double> effectiveSpeedFor(SpeedTarget target) async {
    final bookId = target.bookId;
    if (bookId == null) {
      return _music ??= PlaybackSpeed.normalize(await _store.musicSpeed() ?? PlaybackSpeed.normal);
    }
    final cached = _books[bookId];
    if (cached != null) return cached;
    return _books[bookId] = PlaybackSpeed.normalize(await _store.bookSpeed(bookId) ?? PlaybackSpeed.normal);
  }

  /// Stores a normalized [speed] for [target] and returns it.
  Future<double> setSpeed(SpeedTarget target, double speed) async {
    final v = PlaybackSpeed.normalize(speed);
    final bookId = target.bookId;
    if (bookId == null) {
      _music = v;
      await _store.setMusicSpeed(v);
    } else {
      _books[bookId] = v;
      await _store.setBookSpeed(bookId, v);
    }
    _changes.add(SpeedChange(target, v));
    return v;
  }

  /// "+" button.
  Future<double> increment(SpeedTarget target) async =>
      setSpeed(target, PlaybackSpeed.increment(await effectiveSpeedFor(target)));

  /// "−" button.
  Future<double> decrement(SpeedTarget target) async =>
      setSpeed(target, PlaybackSpeed.decrement(await effectiveSpeedFor(target)));

  /// Global "keep pitch" toggle; defaults to true.
  Future<bool> keepPitch() async => _keepPitch ??= await _store.keepPitch() ?? true;

  Future<void> setKeepPitch(bool value) async {
    _keepPitch = value;
    await _store.setKeepPitch(value);
    _pitch.add(value);
  }

  /// Forgets cached values (e.g. after a data import).
  void invalidate() {
    _music = null;
    _keepPitch = null;
    _books.clear();
  }

  Future<void> dispose() async {
    await _changes.close();
    await _pitch.close();
  }
}
