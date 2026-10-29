import 'package:oxwald_data/oxwald_data.dart';

import '../../../domain/discover.dart';

/// [DiscoverCacheStore] over the `download_cache` table.
class DaoDiscoverCache implements DiscoverCacheStore {
  DaoDiscoverCache(this.dao);

  final DownloadCacheDao dao;

  @override
  Future<String?> read(String key, {Duration? maxAge}) async {
    if (maxAge != null) return dao.fresh(key, maxAge.inMilliseconds);
    return (await dao.get(key))?.json;
  }

  @override
  Future<void> write(String key, String json) => dao.put(key, json);
}
