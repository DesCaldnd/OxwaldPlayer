// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'books_dao.dart';

// ignore_for_file: type=lint
mixin _$BooksDaoMixin on DatabaseAccessor<OxwaldDatabase> {
  $FoldersTable get folders => attachedDatabase.folders;
  $BooksTable get books => attachedDatabase.books;
  $TracksTable get tracks => attachedDatabase.tracks;
  $BookChaptersTable get bookChapters => attachedDatabase.bookChapters;
  $BookmarksTable get bookmarks => attachedDatabase.bookmarks;
  BooksDaoManager get managers => BooksDaoManager(this);
}

class BooksDaoManager {
  final _$BooksDaoMixin _db;
  BooksDaoManager(this._db);
  $$FoldersTableTableManager get folders => $$FoldersTableTableManager(_db.attachedDatabase, _db.folders);
  $$BooksTableTableManager get books => $$BooksTableTableManager(_db.attachedDatabase, _db.books);
  $$TracksTableTableManager get tracks => $$TracksTableTableManager(_db.attachedDatabase, _db.tracks);
  $$BookChaptersTableTableManager get bookChapters =>
      $$BookChaptersTableTableManager(_db.attachedDatabase, _db.bookChapters);
  $$BookmarksTableTableManager get bookmarks => $$BookmarksTableTableManager(_db.attachedDatabase, _db.bookmarks);
}
