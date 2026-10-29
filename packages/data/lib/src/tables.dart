import 'package:drift/drift.dart';
import 'package:oxwald_core/oxwald_core.dart';

/// Stores [Rating] by its spec value (-1/0/1), not by enum index.
class RatingConverter extends TypeConverter<Rating, int> {
  const RatingConverter();
  @override
  Rating fromSql(int fromDb) => Rating.fromValue(fromDb);
  @override
  int toSql(Rating value) => value.value;
}

@DataClassName('FolderRow')
class Folders extends Table {
  @override
  String get tableName => 'folder';
  IntColumn get id => integer().autoIncrement()();
  TextColumn get path => text().unique()();
  IntColumn get parentId => integer()
      .nullable()
      .references(Folders, #id, onDelete: KeyAction.cascade)();
}

@DataClassName('TrackRow')
@TableIndex(name: 'track_folder_idx', columns: {#folderId})
@TableIndex(name: 'track_head_hash_idx', columns: {#headHash})
@TableIndex(name: 'track_artist_idx', columns: {#artist})
@TableIndex(name: 'track_album_idx', columns: {#album})
class Tracks extends Table {
  @override
  String get tableName => 'track';
  IntColumn get id => integer().autoIncrement()();
  TextColumn get path => text().unique()();
  IntColumn get size => integer()();
  IntColumn get mtime => integer()();
  TextColumn get headHash => text().nullable()();
  IntColumn get durationMs => integer()();
  TextColumn get title => text()();
  TextColumn get artist => text().withDefault(const Constant(''))();
  TextColumn get albumArtist => text().withDefault(const Constant(''))();
  TextColumn get album => text().withDefault(const Constant(''))();
  IntColumn get year => integer().nullable()();
  TextColumn get genre => text().withDefault(const Constant(''))();
  IntColumn get trackNo => integer().nullable()();
  IntColumn get discNo => integer().nullable()();
  TextColumn get format => text().withDefault(const Constant(''))();
  IntColumn get bitrate => integer().nullable()();
  IntColumn get sampleRate => integer().nullable()();
  TextColumn get coverRef => text().nullable()();
  IntColumn get folderId => integer()
      .nullable()
      .references(Folders, #id, onDelete: KeyAction.setNull)();
  TextColumn get kind =>
      textEnum<TrackKind>().withDefault(const Constant('music'))();
  BoolColumn get kindManual => boolean().withDefault(const Constant(false))();
  BoolColumn get hidden => boolean().withDefault(const Constant(false))();
  BoolColumn get drmProtected => boolean().withDefault(const Constant(false))();
  IntColumn get addedAt => integer()();

  /// Lower-cased, normalized `title artist album_artist album path` for search.
  TextColumn get searchText => text().withDefault(const Constant(''))();
}

@DataClassName('EmbeddingRow')
class Embeddings extends Table {
  @override
  String get tableName => 'embedding';
  IntColumn get trackId =>
      integer().references(Tracks, #id, onDelete: KeyAction.cascade)();

  /// 1280 × float16.
  BlobColumn get backbone => blob()();

  /// ~70 × float16.
  BlobColumn get mood => blob()();

  /// 64 × float16.
  BlobColumn get style => blob()();
  RealColumn get valence => real()();
  RealColumn get arousal => real()();
  TextColumn get modelVer => text()();
  IntColumn get analyzedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {trackId};
}

@DataClassName('PlayEventRow')
@TableIndex(name: 'play_event_track_idx', columns: {#trackId})
@TableIndex(name: 'play_event_started_idx', columns: {#startedAt})
class PlayEvents extends Table {
  @override
  String get tableName => 'play_event';
  TextColumn get id => text()();
  IntColumn get trackId =>
      integer().references(Tracks, #id, onDelete: KeyAction.cascade)();
  IntColumn get startedAt => integer()();
  IntColumn get endedAt => integer()();
  IntColumn get playedMs => integer()();
  IntColumn get durationMs => integer()();
  IntColumn get exitPositionMs => integer().nullable()();
  TextColumn get endReason => textEnum<EndReason>()();
  TextColumn get source => textEnum<PlaySource>()();
  RealColumn get speed => real().withDefault(const Constant(1.0))();
  BoolColumn get counted => boolean()();
  BoolColumn get quickSkip => boolean()();
  TextColumn get ctxDaypart => textEnum<DayPart>().nullable()();
  IntColumn get ctxHour => integer().nullable()();
  TextColumn get ctxDaytype => textEnum<DayType>().nullable()();
  TextColumn get ctxSeason => textEnum<Season>().nullable()();
  IntColumn get ctxDoy => integer().nullable()();
  TextColumn get ctxWeather => textEnum<Weather>().nullable()();
  IntColumn get ctxTemp => integer().nullable()();
  BoolColumn get ctxDark => boolean().nullable()();
  TextColumn get ctxPlace => textEnum<Place>().nullable()();
  TextColumn get ctxOutput => textEnum<AudioOutput>().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('TrackStatsRow')
class TrackStats extends Table {
  @override
  String get tableName => 'track_stats';
  IntColumn get trackId =>
      integer().references(Tracks, #id, onDelete: KeyAction.cascade)();
  IntColumn get plays => integer().withDefault(const Constant(0))();
  IntColumn get quickSkips => integer().withDefault(const Constant(0))();
  IntColumn get totalMs => integer().withDefault(const Constant(0))();
  IntColumn get firstPlayed => integer().nullable()();
  IntColumn get lastPlayed => integer().nullable()();
  IntColumn get rating => integer()
      .map(const RatingConverter())
      .withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {trackId};
}

@DataClassName('PlaylistRow')
class Playlists extends Table {
  @override
  String get tableName => 'playlist';
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get cover => text().nullable()();
  BoolColumn get isAuto => boolean().withDefault(const Constant(false))();

  /// JSON rule for auto playlists.
  TextColumn get rule => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
}

@DataClassName('PlaylistItemRow')
@TableIndex(name: 'playlist_item_pos_idx', columns: {#playlistId, #pos})
class PlaylistItems extends Table {
  @override
  String get tableName => 'playlist_item';
  IntColumn get id => integer().autoIncrement()();
  IntColumn get playlistId =>
      integer().references(Playlists, #id, onDelete: KeyAction.cascade)();
  IntColumn get trackId =>
      integer().references(Tracks, #id, onDelete: KeyAction.cascade)();

  /// LexoRank key.
  TextColumn get pos => text()();
}

@DataClassName('BookRow')
class Books extends Table {
  @override
  String get tableName => 'book';
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get author => text().withDefault(const Constant(''))();
  IntColumn get folderId => integer()
      .nullable()
      .references(Folders, #id, onDelete: KeyAction.setNull)();
  TextColumn get cover => text().nullable()();
  IntColumn get totalMs => integer()();
  RealColumn get speed => real().withDefault(const Constant(1.0))();
  TextColumn get status =>
      textEnum<BookStatus>().withDefault(const Constant('notStarted'))();
  IntColumn get positionMs => integer().withDefault(const Constant(0))();
  IntColumn get chapterIdx => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer()();
}

@DataClassName('BookChapterRow')
class BookChapters extends Table {
  @override
  String get tableName => 'book_chapter';
  IntColumn get bookId =>
      integer().references(Books, #id, onDelete: KeyAction.cascade)();
  IntColumn get idx => integer()();
  TextColumn get title => text()();
  IntColumn get trackId => integer()
      .nullable()
      .references(Tracks, #id, onDelete: KeyAction.setNull)();
  IntColumn get startMs => integer()();
  IntColumn get endMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {bookId, idx};
}

@DataClassName('BookmarkRow')
class Bookmarks extends Table {
  @override
  String get tableName => 'bookmark';
  IntColumn get id => integer().autoIncrement()();
  IntColumn get bookId =>
      integer().references(Books, #id, onDelete: KeyAction.cascade)();
  IntColumn get positionMs => integer()();
  TextColumn get note => text().withDefault(const Constant(''))();
  IntColumn get createdAt => integer()();
}

/// Single-row table (id is always 1).
@DataClassName('QueueStateRow')
class QueueStates extends Table {
  @override
  String get tableName => 'queue_state';
  IntColumn get id => integer().check(id.equals(1))();
  TextColumn get itemsJson => text()();
  TextColumn get shuffleItemsJson => text().nullable()();
  IntColumn get currentIdx => integer()();
  TextColumn get seedsJson => text().nullable()();
  IntColumn get seenUntil => integer().nullable()();
  TextColumn get modesJson => text()();
  IntColumn get positionMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('TagBackupRow')
class TagBackups extends Table {
  @override
  String get tableName => 'tag_backup';
  TextColumn get batchId => text()();
  IntColumn get trackId => integer()();
  TextColumn get oldTagsJson => text()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {batchId, trackId};
}

@DataClassName('DownloadCacheRow')
class DownloadCache extends Table {
  @override
  String get tableName => 'download_cache';
  TextColumn get key => text()();
  TextColumn get json => text()();
  IntColumn get fetchedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DataClassName('SettingRow')
class Settings extends Table {
  @override
  String get tableName => 'settings';
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}
