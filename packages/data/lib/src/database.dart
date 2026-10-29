import 'package:drift/drift.dart';
import 'package:oxwald_core/oxwald_core.dart';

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
import 'tables.dart';

part 'database.g.dart';

/// The OxwaldPlayer SQLite database (§12).
///
/// Open it with any drift [QueryExecutor]: the app uses a native file
/// executor, tests use `NativeDatabase.memory()`.
@DriftDatabase(
  tables: [
    Folders,
    Tracks,
    Embeddings,
    PlayEvents,
    TrackStats,
    Playlists,
    PlaylistItems,
    Books,
    BookChapters,
    Bookmarks,
    QueueStates,
    TagBackups,
    DownloadCache,
    Settings,
  ],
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
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
