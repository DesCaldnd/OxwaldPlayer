// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'folders_dao.dart';

// ignore_for_file: type=lint
mixin _$FoldersDaoMixin on DatabaseAccessor<OxwaldDatabase> {
  $FoldersTable get folders => attachedDatabase.folders;
  $TracksTable get tracks => attachedDatabase.tracks;
  FoldersDaoManager get managers => FoldersDaoManager(this);
}

class FoldersDaoManager {
  final _$FoldersDaoMixin _db;
  FoldersDaoManager(this._db);
  $$FoldersTableTableManager get folders => $$FoldersTableTableManager(_db.attachedDatabase, _db.folders);
  $$TracksTableTableManager get tracks => $$TracksTableTableManager(_db.attachedDatabase, _db.tracks);
}
