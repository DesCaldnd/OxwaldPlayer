// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'tag_backup_dao.dart';

// ignore_for_file: type=lint
mixin _$TagBackupDaoMixin on DatabaseAccessor<OxwaldDatabase> {
  $TagBackupsTable get tagBackups => attachedDatabase.tagBackups;
  TagBackupDaoManager get managers => TagBackupDaoManager(this);
}

class TagBackupDaoManager {
  final _$TagBackupDaoMixin _db;
  TagBackupDaoManager(this._db);
  $$TagBackupsTableTableManager get tagBackups => $$TagBackupsTableTableManager(_db.attachedDatabase, _db.tagBackups);
}
