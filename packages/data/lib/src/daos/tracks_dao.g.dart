// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'tracks_dao.dart';

// ignore_for_file: type=lint
mixin _$TracksDaoMixin on DatabaseAccessor<OxwaldDatabase> {
  $FoldersTable get folders => attachedDatabase.folders;
  $TracksTable get tracks => attachedDatabase.tracks;
  $TrackStatsTable get trackStats => attachedDatabase.trackStats;
  TracksDaoManager get managers => TracksDaoManager(this);
}

class TracksDaoManager {
  final _$TracksDaoMixin _db;
  TracksDaoManager(this._db);
  $$FoldersTableTableManager get folders => $$FoldersTableTableManager(_db.attachedDatabase, _db.folders);
  $$TracksTableTableManager get tracks => $$TracksTableTableManager(_db.attachedDatabase, _db.tracks);
  $$TrackStatsTableTableManager get trackStats => $$TrackStatsTableTableManager(_db.attachedDatabase, _db.trackStats);
}
