// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'download_cache_dao.dart';

// ignore_for_file: type=lint
mixin _$DownloadCacheDaoMixin on DatabaseAccessor<OxwaldDatabase> {
  Folders get folders => attachedDatabase.folders;
  Tracks get tracks => attachedDatabase.tracks;
  Embeddings get embeddings => attachedDatabase.embeddings;
  PlayEvents get playEvents => attachedDatabase.playEvents;
  TrackStats get trackStats => attachedDatabase.trackStats;
  Playlists get playlists => attachedDatabase.playlists;
  PlaylistItems get playlistItems => attachedDatabase.playlistItems;
  Books get books => attachedDatabase.books;
  BookChapters get bookChapters => attachedDatabase.bookChapters;
  Bookmarks get bookmarks => attachedDatabase.bookmarks;
  QueueStates get queueStates => attachedDatabase.queueStates;
  TagBackups get tagBackups => attachedDatabase.tagBackups;
  DownloadCache get downloadCache => attachedDatabase.downloadCache;
  Settings get settings => attachedDatabase.settings;
  DownloadCacheDaoManager get managers => DownloadCacheDaoManager(this);
}

class DownloadCacheDaoManager {
  final _$DownloadCacheDaoMixin _db;
  DownloadCacheDaoManager(this._db);
  $FoldersTableManager get folders => $FoldersTableManager(_db.attachedDatabase, _db.folders);
  $TracksTableManager get tracks => $TracksTableManager(_db.attachedDatabase, _db.tracks);
  $EmbeddingsTableManager get embeddings => $EmbeddingsTableManager(_db.attachedDatabase, _db.embeddings);
  $PlayEventsTableManager get playEvents => $PlayEventsTableManager(_db.attachedDatabase, _db.playEvents);
  $TrackStatsTableManager get trackStats => $TrackStatsTableManager(_db.attachedDatabase, _db.trackStats);
  $PlaylistsTableManager get playlists => $PlaylistsTableManager(_db.attachedDatabase, _db.playlists);
  $PlaylistItemsTableManager get playlistItems => $PlaylistItemsTableManager(_db.attachedDatabase, _db.playlistItems);
  $BooksTableManager get books => $BooksTableManager(_db.attachedDatabase, _db.books);
  $BookChaptersTableManager get bookChapters => $BookChaptersTableManager(_db.attachedDatabase, _db.bookChapters);
  $BookmarksTableManager get bookmarks => $BookmarksTableManager(_db.attachedDatabase, _db.bookmarks);
  $QueueStatesTableManager get queueStates => $QueueStatesTableManager(_db.attachedDatabase, _db.queueStates);
  $TagBackupsTableManager get tagBackups => $TagBackupsTableManager(_db.attachedDatabase, _db.tagBackups);
  $DownloadCacheTableManager get downloadCache => $DownloadCacheTableManager(_db.attachedDatabase, _db.downloadCache);
  $SettingsTableManager get settings => $SettingsTableManager(_db.attachedDatabase, _db.settings);
}
