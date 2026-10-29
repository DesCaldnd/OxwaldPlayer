// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'embeddings_dao.dart';

// ignore_for_file: type=lint
mixin _$EmbeddingsDaoMixin on DatabaseAccessor<OxwaldDatabase> {
  $FoldersTable get folders => attachedDatabase.folders;
  $TracksTable get tracks => attachedDatabase.tracks;
  $EmbeddingsTable get embeddings => attachedDatabase.embeddings;
  EmbeddingsDaoManager get managers => EmbeddingsDaoManager(this);
}

class EmbeddingsDaoManager {
  final _$EmbeddingsDaoMixin _db;
  EmbeddingsDaoManager(this._db);
  $$FoldersTableTableManager get folders => $$FoldersTableTableManager(_db.attachedDatabase, _db.folders);
  $$TracksTableTableManager get tracks => $$TracksTableTableManager(_db.attachedDatabase, _db.tracks);
  $$EmbeddingsTableTableManager get embeddings => $$EmbeddingsTableTableManager(_db.attachedDatabase, _db.embeddings);
}
