import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'download_cache_dao.g.dart';

/// Cache of downloaded JSON (weather, calendars, …).
@DriftAccessor(tables: [DownloadCache])
class DownloadCacheDao extends DatabaseAccessor<OxwaldDatabase>
    with _$DownloadCacheDaoMixin {
  DownloadCacheDao(super.attachedDatabase);

  Future<void> put(String key, String json) =>
      into(downloadCache).insertOnConflictUpdate(
        DownloadCacheCompanion.insert(
          key: key,
          json: json,
          fetchedAt: attachedDatabase.clock.nowMs(),
        ),
      );

  Future<DownloadCacheRow?> get(String key) =>
      (select(downloadCache)..where((c) => c.key.equals(key)))
          .getSingleOrNull();

  /// The JSON if fetched no earlier than [maxAgeMs] ago.
  Future<String?> fresh(String key, int maxAgeMs) async {
    final r = await get(key);
    if (r == null) return null;
    final age = attachedDatabase.clock.nowMs() - r.fetchedAt;
    return age <= maxAgeMs ? r.json : null;
  }

  Future<int> purgeOlderThan(int ms) => (delete(
    downloadCache,
  )..where((c) => c.fetchedAt.isSmallerThanValue(ms))).go();
}
