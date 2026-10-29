// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'download_cache_dao.dart';

// ignore_for_file: type=lint
mixin _$DownloadCacheDaoMixin on DatabaseAccessor<OxwaldDatabase> {
  $DownloadCacheTable get downloadCache => attachedDatabase.downloadCache;
  DownloadCacheDaoManager get managers => DownloadCacheDaoManager(this);
}

class DownloadCacheDaoManager {
  final _$DownloadCacheDaoMixin _db;
  DownloadCacheDaoManager(this._db);
  $$DownloadCacheTableTableManager get downloadCache =>
      $$DownloadCacheTableTableManager(_db.attachedDatabase, _db.downloadCache);
}
