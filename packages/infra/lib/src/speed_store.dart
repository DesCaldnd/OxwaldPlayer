import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_player/oxwald_player.dart';

/// [SpeedStore]: the global music speed and "keep pitch" live in `settings`,
/// every book's speed in `book.speed`.
class DbSpeedStore implements SpeedStore {
  DbSpeedStore(this.db);

  final OxwaldDatabase db;

  static const musicSpeedKey = 'speed.music';
  static const keepPitchKey = 'speed.keep_pitch';

  @override
  Future<double?> musicSpeed() => db.settingsDao.getDouble(musicSpeedKey);

  @override
  Future<void> setMusicSpeed(double speed) => db.settingsDao.setDouble(musicSpeedKey, speed);

  /// `book.speed` (1.0 for a book never changed); null when there is no book.
  @override
  Future<double?> bookSpeed(int bookId) async => (await db.booksDao.bookById(bookId))?.speed;

  /// No-op for an unknown book.
  @override
  Future<void> setBookSpeed(int bookId, double speed) => db.booksDao.setSpeed(bookId, speed);

  @override
  Future<bool?> keepPitch() => db.settingsDao.getBool(keepPitchKey);

  @override
  Future<void> setKeepPitch(bool value) => db.settingsDao.setBool(keepPitchKey, value);
}
