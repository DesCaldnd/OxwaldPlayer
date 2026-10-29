// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'play_events_dao.dart';

// ignore_for_file: type=lint
mixin _$PlayEventsDaoMixin on DatabaseAccessor<OxwaldDatabase> {
  $FoldersTable get folders => attachedDatabase.folders;
  $TracksTable get tracks => attachedDatabase.tracks;
  $PlayEventsTable get playEvents => attachedDatabase.playEvents;
  $TrackStatsTable get trackStats => attachedDatabase.trackStats;
  PlayEventsDaoManager get managers => PlayEventsDaoManager(this);
}

class PlayEventsDaoManager {
  final _$PlayEventsDaoMixin _db;
  PlayEventsDaoManager(this._db);
  $$FoldersTableTableManager get folders => $$FoldersTableTableManager(_db.attachedDatabase, _db.folders);
  $$TracksTableTableManager get tracks => $$TracksTableTableManager(_db.attachedDatabase, _db.tracks);
  $$PlayEventsTableTableManager get playEvents => $$PlayEventsTableTableManager(_db.attachedDatabase, _db.playEvents);
  $$TrackStatsTableTableManager get trackStats => $$TrackStatsTableTableManager(_db.attachedDatabase, _db.trackStats);
}
