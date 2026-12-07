import 'package:drift/drift.dart';
import 'package:oxwald_core/oxwald_core.dart';

import 'converters.dart';
import 'daos/books_dao.dart';
import 'daos/download_cache_dao.dart';
import 'daos/embeddings_dao.dart';
import 'daos/folders_dao.dart';
import 'daos/play_events_dao.dart';
import 'daos/playlists_dao.dart';
import 'daos/queue_state_dao.dart';
import 'daos/settings_dao.dart';
import 'daos/stats_dao.dart';
import 'daos/tag_backup_dao.dart';
import 'daos/tracks_dao.dart';

part 'database.g.dart';

/// The OxwaldPlayer SQLite database (§12).
///
/// Open it with any drift [QueryExecutor]: the app uses a native file
/// executor, tests use `NativeDatabase.memory()`.
@DriftDatabase(
  include: {'schema.drift'},
  daos: [
    TracksDao,
    FoldersDao,
    EmbeddingsDao,
    PlayEventsDao,
    StatsDao,
    PlaylistsDao,
    BooksDao,
    QueueStateDao,
    SettingsDao,
    TagBackupDao,
    DownloadCacheDao,
  ],
)
class OxwaldDatabase extends _$OxwaldDatabase {
  OxwaldDatabase(super.e, {this.clock = const SystemClock()});

  /// Time source for `created_at` / `updated_at` columns.
  final Clock clock;

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) await _migrateUnversionedColumns(m);
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// Scanner and ReplayGain fields were shipped in several layouts under the
  /// same SQLite user_version. Add only fields absent from this installation.
  Future<void> _migrateUnversionedColumns(Migrator m) => transaction(() async {
    // Take the SQLite write lock before reading the schema so a concurrently
    // opening analysis worker cannot leave us with a stale snapshot.
    await customStatement('UPDATE settings SET value = value WHERE 0');
    final folderColumns = await _columnNames('folder');
    if (!folderColumns.contains(folders.mtime.name)) {
      await m.addColumn(folders, folders.mtime);
    }

    final trackColumns = await _columnNames('track');
    final addedColumns = [
      tracks.missingSince,
      tracks.rgTrackGain,
      tracks.rgAlbumGain,
      tracks.rgTrackPeak,
      tracks.rgAlbumPeak,
    ];
    for (final column in addedColumns) {
      if (!trackColumns.contains(column.name)) await m.addColumn(tracks, column);
    }
    await customStatement('CREATE INDEX IF NOT EXISTS track_missing_idx ON track (missing_since)');
  });

  Future<Set<String>> _columnNames(String table) async => {
    for (final column in await customSelect('PRAGMA table_info($table)').get()) column.read<String>('name'),
  };
}
