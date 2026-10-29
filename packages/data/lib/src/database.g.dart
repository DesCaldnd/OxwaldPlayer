// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class Folders extends Table with TableInfo<Folders, FolderRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Folders(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL PRIMARY KEY AUTOINCREMENT',
  );
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
    'path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL UNIQUE',
  );
  static const VerificationMeta _parentIdMeta = const VerificationMeta('parentId');
  late final GeneratedColumn<int> parentId = GeneratedColumn<int>(
    'parent_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'REFERENCES folder(id)ON DELETE CASCADE',
  );
  static const VerificationMeta _mtimeMeta = const VerificationMeta('mtime');
  late final GeneratedColumn<int> mtime = GeneratedColumn<int>(
    'mtime',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  @override
  List<GeneratedColumn> get $columns => [id, path, parentId, mtime];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'folder';
  @override
  VerificationContext validateIntegrity(Insertable<FolderRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('path')) {
      context.handle(_pathMeta, path.isAcceptableOrUnknown(data['path']!, _pathMeta));
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    if (data.containsKey('parent_id')) {
      context.handle(_parentIdMeta, parentId.isAcceptableOrUnknown(data['parent_id']!, _parentIdMeta));
    }
    if (data.containsKey('mtime')) {
      context.handle(_mtimeMeta, mtime.isAcceptableOrUnknown(data['mtime']!, _mtimeMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  FolderRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return FolderRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      path: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}path'])!,
      parentId: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}parent_id']),
      mtime: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}mtime']),
    );
  }

  @override
  Folders createAlias(String alias) {
    return Folders(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
}

class FolderRow extends DataClass implements Insertable<FolderRow> {
  final int id;
  final String path;
  final int? parentId;

  /// Folder mtime (ms) at the last scan that walked it; NULL = never walked.
  final int? mtime;
  const FolderRow({required this.id, required this.path, this.parentId, this.mtime});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['path'] = Variable<String>(path);
    if (!nullToAbsent || parentId != null) {
      map['parent_id'] = Variable<int>(parentId);
    }
    if (!nullToAbsent || mtime != null) {
      map['mtime'] = Variable<int>(mtime);
    }
    return map;
  }

  FoldersCompanion toCompanion(bool nullToAbsent) {
    return FoldersCompanion(
      id: Value(id),
      path: Value(path),
      parentId: parentId == null && nullToAbsent ? const Value.absent() : Value(parentId),
      mtime: mtime == null && nullToAbsent ? const Value.absent() : Value(mtime),
    );
  }

  factory FolderRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return FolderRow(
      id: serializer.fromJson<int>(json['id']),
      path: serializer.fromJson<String>(json['path']),
      parentId: serializer.fromJson<int?>(json['parent_id']),
      mtime: serializer.fromJson<int?>(json['mtime']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'path': serializer.toJson<String>(path),
      'parent_id': serializer.toJson<int?>(parentId),
      'mtime': serializer.toJson<int?>(mtime),
    };
  }

  FolderRow copyWith({
    int? id,
    String? path,
    Value<int?> parentId = const Value.absent(),
    Value<int?> mtime = const Value.absent(),
  }) => FolderRow(
    id: id ?? this.id,
    path: path ?? this.path,
    parentId: parentId.present ? parentId.value : this.parentId,
    mtime: mtime.present ? mtime.value : this.mtime,
  );
  FolderRow copyWithCompanion(FoldersCompanion data) {
    return FolderRow(
      id: data.id.present ? data.id.value : this.id,
      path: data.path.present ? data.path.value : this.path,
      parentId: data.parentId.present ? data.parentId.value : this.parentId,
      mtime: data.mtime.present ? data.mtime.value : this.mtime,
    );
  }

  @override
  String toString() {
    return (StringBuffer('FolderRow(')
          ..write('id: $id, ')
          ..write('path: $path, ')
          ..write('parentId: $parentId, ')
          ..write('mtime: $mtime')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, path, parentId, mtime);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FolderRow &&
          other.id == this.id &&
          other.path == this.path &&
          other.parentId == this.parentId &&
          other.mtime == this.mtime);
}

class FoldersCompanion extends UpdateCompanion<FolderRow> {
  final Value<int> id;
  final Value<String> path;
  final Value<int?> parentId;
  final Value<int?> mtime;
  const FoldersCompanion({
    this.id = const Value.absent(),
    this.path = const Value.absent(),
    this.parentId = const Value.absent(),
    this.mtime = const Value.absent(),
  });
  FoldersCompanion.insert({
    this.id = const Value.absent(),
    required String path,
    this.parentId = const Value.absent(),
    this.mtime = const Value.absent(),
  }) : path = Value(path);
  static Insertable<FolderRow> custom({
    Expression<int>? id,
    Expression<String>? path,
    Expression<int>? parentId,
    Expression<int>? mtime,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (path != null) 'path': path,
      if (parentId != null) 'parent_id': parentId,
      if (mtime != null) 'mtime': mtime,
    });
  }

  FoldersCompanion copyWith({Value<int>? id, Value<String>? path, Value<int?>? parentId, Value<int?>? mtime}) {
    return FoldersCompanion(
      id: id ?? this.id,
      path: path ?? this.path,
      parentId: parentId ?? this.parentId,
      mtime: mtime ?? this.mtime,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (parentId.present) {
      map['parent_id'] = Variable<int>(parentId.value);
    }
    if (mtime.present) {
      map['mtime'] = Variable<int>(mtime.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('FoldersCompanion(')
          ..write('id: $id, ')
          ..write('path: $path, ')
          ..write('parentId: $parentId, ')
          ..write('mtime: $mtime')
          ..write(')'))
        .toString();
  }
}

class Tracks extends Table with TableInfo<Tracks, TrackRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Tracks(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL PRIMARY KEY AUTOINCREMENT',
  );
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
    'path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL UNIQUE',
  );
  static const VerificationMeta _sizeMeta = const VerificationMeta('size');
  late final GeneratedColumn<int> size = GeneratedColumn<int>(
    'size',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _mtimeMeta = const VerificationMeta('mtime');
  late final GeneratedColumn<int> mtime = GeneratedColumn<int>(
    'mtime',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _headHashMeta = const VerificationMeta('headHash');
  late final GeneratedColumn<String> headHash = GeneratedColumn<String>(
    'head_hash',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta('durationMs');
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _artistMeta = const VerificationMeta('artist');
  late final GeneratedColumn<String> artist = GeneratedColumn<String>(
    'artist',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'\'',
    defaultValue: const CustomExpression('\'\''),
  );
  static const VerificationMeta _albumArtistMeta = const VerificationMeta('albumArtist');
  late final GeneratedColumn<String> albumArtist = GeneratedColumn<String>(
    'album_artist',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'\'',
    defaultValue: const CustomExpression('\'\''),
  );
  static const VerificationMeta _albumMeta = const VerificationMeta('album');
  late final GeneratedColumn<String> album = GeneratedColumn<String>(
    'album',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'\'',
    defaultValue: const CustomExpression('\'\''),
  );
  static const VerificationMeta _yearMeta = const VerificationMeta('year');
  late final GeneratedColumn<int> year = GeneratedColumn<int>(
    'year',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _genreMeta = const VerificationMeta('genre');
  late final GeneratedColumn<String> genre = GeneratedColumn<String>(
    'genre',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'\'',
    defaultValue: const CustomExpression('\'\''),
  );
  static const VerificationMeta _trackNoMeta = const VerificationMeta('trackNo');
  late final GeneratedColumn<int> trackNo = GeneratedColumn<int>(
    'track_no',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _discNoMeta = const VerificationMeta('discNo');
  late final GeneratedColumn<int> discNo = GeneratedColumn<int>(
    'disc_no',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _formatMeta = const VerificationMeta('format');
  late final GeneratedColumn<String> format = GeneratedColumn<String>(
    'format',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'\'',
    defaultValue: const CustomExpression('\'\''),
  );
  static const VerificationMeta _bitrateMeta = const VerificationMeta('bitrate');
  late final GeneratedColumn<int> bitrate = GeneratedColumn<int>(
    'bitrate',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _sampleRateMeta = const VerificationMeta('sampleRate');
  late final GeneratedColumn<int> sampleRate = GeneratedColumn<int>(
    'sample_rate',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _coverRefMeta = const VerificationMeta('coverRef');
  late final GeneratedColumn<String> coverRef = GeneratedColumn<String>(
    'cover_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _folderIdMeta = const VerificationMeta('folderId');
  late final GeneratedColumn<int> folderId = GeneratedColumn<int>(
    'folder_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'REFERENCES folder(id)ON DELETE SET NULL',
  );
  late final GeneratedColumnWithTypeConverter<TrackKind, String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'music\'',
    defaultValue: const CustomExpression('\'music\''),
  ).withConverter<TrackKind>(Tracks.$converterkind);
  static const VerificationMeta _kindManualMeta = const VerificationMeta('kindManual');
  late final GeneratedColumn<bool> kindManual = GeneratedColumn<bool>(
    'kind_manual',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT FALSE',
    defaultValue: const CustomExpression('FALSE'),
  );
  static const VerificationMeta _hiddenMeta = const VerificationMeta('hidden');
  late final GeneratedColumn<bool> hidden = GeneratedColumn<bool>(
    'hidden',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT FALSE',
    defaultValue: const CustomExpression('FALSE'),
  );
  static const VerificationMeta _drmProtectedMeta = const VerificationMeta('drmProtected');
  late final GeneratedColumn<bool> drmProtected = GeneratedColumn<bool>(
    'drm_protected',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT FALSE',
    defaultValue: const CustomExpression('FALSE'),
  );
  static const VerificationMeta _rgTrackGainMeta = const VerificationMeta('rgTrackGain');
  late final GeneratedColumn<double> rgTrackGain = GeneratedColumn<double>(
    'rg_track_gain',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _rgAlbumGainMeta = const VerificationMeta('rgAlbumGain');
  late final GeneratedColumn<double> rgAlbumGain = GeneratedColumn<double>(
    'rg_album_gain',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _rgTrackPeakMeta = const VerificationMeta('rgTrackPeak');
  late final GeneratedColumn<double> rgTrackPeak = GeneratedColumn<double>(
    'rg_track_peak',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _rgAlbumPeakMeta = const VerificationMeta('rgAlbumPeak');
  late final GeneratedColumn<double> rgAlbumPeak = GeneratedColumn<double>(
    'rg_album_peak',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _addedAtMeta = const VerificationMeta('addedAt');
  late final GeneratedColumn<int> addedAt = GeneratedColumn<int>(
    'added_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _missingSinceMeta = const VerificationMeta('missingSince');
  late final GeneratedColumn<int> missingSince = GeneratedColumn<int>(
    'missing_since',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _searchTextMeta = const VerificationMeta('searchText');
  late final GeneratedColumn<String> searchText = GeneratedColumn<String>(
    'search_text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'\'',
    defaultValue: const CustomExpression('\'\''),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    path,
    size,
    mtime,
    headHash,
    durationMs,
    title,
    artist,
    albumArtist,
    album,
    year,
    genre,
    trackNo,
    discNo,
    format,
    bitrate,
    sampleRate,
    coverRef,
    folderId,
    kind,
    kindManual,
    hidden,
    drmProtected,
    rgTrackGain,
    rgAlbumGain,
    rgTrackPeak,
    rgAlbumPeak,
    addedAt,
    missingSince,
    searchText,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'track';
  @override
  VerificationContext validateIntegrity(Insertable<TrackRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('path')) {
      context.handle(_pathMeta, path.isAcceptableOrUnknown(data['path']!, _pathMeta));
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    if (data.containsKey('size')) {
      context.handle(_sizeMeta, size.isAcceptableOrUnknown(data['size']!, _sizeMeta));
    } else if (isInserting) {
      context.missing(_sizeMeta);
    }
    if (data.containsKey('mtime')) {
      context.handle(_mtimeMeta, mtime.isAcceptableOrUnknown(data['mtime']!, _mtimeMeta));
    } else if (isInserting) {
      context.missing(_mtimeMeta);
    }
    if (data.containsKey('head_hash')) {
      context.handle(_headHashMeta, headHash.isAcceptableOrUnknown(data['head_hash']!, _headHashMeta));
    }
    if (data.containsKey('duration_ms')) {
      context.handle(_durationMsMeta, durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta));
    } else if (isInserting) {
      context.missing(_durationMsMeta);
    }
    if (data.containsKey('title')) {
      context.handle(_titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('artist')) {
      context.handle(_artistMeta, artist.isAcceptableOrUnknown(data['artist']!, _artistMeta));
    }
    if (data.containsKey('album_artist')) {
      context.handle(_albumArtistMeta, albumArtist.isAcceptableOrUnknown(data['album_artist']!, _albumArtistMeta));
    }
    if (data.containsKey('album')) {
      context.handle(_albumMeta, album.isAcceptableOrUnknown(data['album']!, _albumMeta));
    }
    if (data.containsKey('year')) {
      context.handle(_yearMeta, year.isAcceptableOrUnknown(data['year']!, _yearMeta));
    }
    if (data.containsKey('genre')) {
      context.handle(_genreMeta, genre.isAcceptableOrUnknown(data['genre']!, _genreMeta));
    }
    if (data.containsKey('track_no')) {
      context.handle(_trackNoMeta, trackNo.isAcceptableOrUnknown(data['track_no']!, _trackNoMeta));
    }
    if (data.containsKey('disc_no')) {
      context.handle(_discNoMeta, discNo.isAcceptableOrUnknown(data['disc_no']!, _discNoMeta));
    }
    if (data.containsKey('format')) {
      context.handle(_formatMeta, format.isAcceptableOrUnknown(data['format']!, _formatMeta));
    }
    if (data.containsKey('bitrate')) {
      context.handle(_bitrateMeta, bitrate.isAcceptableOrUnknown(data['bitrate']!, _bitrateMeta));
    }
    if (data.containsKey('sample_rate')) {
      context.handle(_sampleRateMeta, sampleRate.isAcceptableOrUnknown(data['sample_rate']!, _sampleRateMeta));
    }
    if (data.containsKey('cover_ref')) {
      context.handle(_coverRefMeta, coverRef.isAcceptableOrUnknown(data['cover_ref']!, _coverRefMeta));
    }
    if (data.containsKey('folder_id')) {
      context.handle(_folderIdMeta, folderId.isAcceptableOrUnknown(data['folder_id']!, _folderIdMeta));
    }
    if (data.containsKey('kind_manual')) {
      context.handle(_kindManualMeta, kindManual.isAcceptableOrUnknown(data['kind_manual']!, _kindManualMeta));
    }
    if (data.containsKey('hidden')) {
      context.handle(_hiddenMeta, hidden.isAcceptableOrUnknown(data['hidden']!, _hiddenMeta));
    }
    if (data.containsKey('drm_protected')) {
      context.handle(_drmProtectedMeta, drmProtected.isAcceptableOrUnknown(data['drm_protected']!, _drmProtectedMeta));
    }
    if (data.containsKey('rg_track_gain')) {
      context.handle(_rgTrackGainMeta, rgTrackGain.isAcceptableOrUnknown(data['rg_track_gain']!, _rgTrackGainMeta));
    }
    if (data.containsKey('rg_album_gain')) {
      context.handle(_rgAlbumGainMeta, rgAlbumGain.isAcceptableOrUnknown(data['rg_album_gain']!, _rgAlbumGainMeta));
    }
    if (data.containsKey('rg_track_peak')) {
      context.handle(_rgTrackPeakMeta, rgTrackPeak.isAcceptableOrUnknown(data['rg_track_peak']!, _rgTrackPeakMeta));
    }
    if (data.containsKey('rg_album_peak')) {
      context.handle(_rgAlbumPeakMeta, rgAlbumPeak.isAcceptableOrUnknown(data['rg_album_peak']!, _rgAlbumPeakMeta));
    }
    if (data.containsKey('added_at')) {
      context.handle(_addedAtMeta, addedAt.isAcceptableOrUnknown(data['added_at']!, _addedAtMeta));
    } else if (isInserting) {
      context.missing(_addedAtMeta);
    }
    if (data.containsKey('missing_since')) {
      context.handle(_missingSinceMeta, missingSince.isAcceptableOrUnknown(data['missing_since']!, _missingSinceMeta));
    }
    if (data.containsKey('search_text')) {
      context.handle(_searchTextMeta, searchText.isAcceptableOrUnknown(data['search_text']!, _searchTextMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TrackRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TrackRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      path: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}path'])!,
      size: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}size'])!,
      mtime: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}mtime'])!,
      headHash: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}head_hash']),
      durationMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}duration_ms'])!,
      title: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      artist: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}artist'])!,
      albumArtist: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}album_artist'])!,
      album: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}album'])!,
      year: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}year']),
      genre: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}genre'])!,
      trackNo: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}track_no']),
      discNo: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}disc_no']),
      format: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}format'])!,
      bitrate: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}bitrate']),
      sampleRate: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}sample_rate']),
      coverRef: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}cover_ref']),
      folderId: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}folder_id']),
      kind: Tracks.$converterkind.fromSql(
        attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}kind'])!,
      ),
      kindManual: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}kind_manual'])!,
      hidden: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}hidden'])!,
      drmProtected: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}drm_protected'])!,
      rgTrackGain: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}rg_track_gain']),
      rgAlbumGain: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}rg_album_gain']),
      rgTrackPeak: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}rg_track_peak']),
      rgAlbumPeak: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}rg_album_peak']),
      addedAt: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}added_at'])!,
      missingSince: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}missing_since']),
      searchText: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}search_text'])!,
    );
  }

  @override
  Tracks createAlias(String alias) {
    return Tracks(attachedDatabase, alias);
  }

  static JsonTypeConverter2<TrackKind, String, String> $converterkind = const EnumNameConverter<TrackKind>(
    TrackKind.values,
  );
  @override
  bool get dontWriteConstraints => true;
}

class TrackRow extends DataClass implements Insertable<TrackRow> {
  final int id;
  final String path;
  final int size;
  final int mtime;
  final String? headHash;
  final int durationMs;
  final String title;
  final String artist;
  final String albumArtist;
  final String album;
  final int? year;
  final String genre;
  final int? trackNo;
  final int? discNo;
  final String format;
  final int? bitrate;
  final int? sampleRate;
  final String? coverRef;
  final int? folderId;
  final TrackKind kind;
  final bool kindManual;
  final bool hidden;
  final bool drmProtected;

  /// ReplayGain tags (dB / linear peak); NULL = untagged.
  final double? rgTrackGain;
  final double? rgAlbumGain;
  final double? rgTrackPeak;
  final double? rgAlbumPeak;
  final int addedAt;

  /// Soft delete: when the scanner last found the file gone (ms). NULL =
  /// present. Missing rows keep stats so a later move/re-insert restores them.
  final int? missingSince;

  /// Normalized (lower-cased, ё→е) "title artist album_artist album path",
  /// maintained by TracksDao for Unicode-safe search.
  final String searchText;
  const TrackRow({
    required this.id,
    required this.path,
    required this.size,
    required this.mtime,
    this.headHash,
    required this.durationMs,
    required this.title,
    required this.artist,
    required this.albumArtist,
    required this.album,
    this.year,
    required this.genre,
    this.trackNo,
    this.discNo,
    required this.format,
    this.bitrate,
    this.sampleRate,
    this.coverRef,
    this.folderId,
    required this.kind,
    required this.kindManual,
    required this.hidden,
    required this.drmProtected,
    this.rgTrackGain,
    this.rgAlbumGain,
    this.rgTrackPeak,
    this.rgAlbumPeak,
    required this.addedAt,
    this.missingSince,
    required this.searchText,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['path'] = Variable<String>(path);
    map['size'] = Variable<int>(size);
    map['mtime'] = Variable<int>(mtime);
    if (!nullToAbsent || headHash != null) {
      map['head_hash'] = Variable<String>(headHash);
    }
    map['duration_ms'] = Variable<int>(durationMs);
    map['title'] = Variable<String>(title);
    map['artist'] = Variable<String>(artist);
    map['album_artist'] = Variable<String>(albumArtist);
    map['album'] = Variable<String>(album);
    if (!nullToAbsent || year != null) {
      map['year'] = Variable<int>(year);
    }
    map['genre'] = Variable<String>(genre);
    if (!nullToAbsent || trackNo != null) {
      map['track_no'] = Variable<int>(trackNo);
    }
    if (!nullToAbsent || discNo != null) {
      map['disc_no'] = Variable<int>(discNo);
    }
    map['format'] = Variable<String>(format);
    if (!nullToAbsent || bitrate != null) {
      map['bitrate'] = Variable<int>(bitrate);
    }
    if (!nullToAbsent || sampleRate != null) {
      map['sample_rate'] = Variable<int>(sampleRate);
    }
    if (!nullToAbsent || coverRef != null) {
      map['cover_ref'] = Variable<String>(coverRef);
    }
    if (!nullToAbsent || folderId != null) {
      map['folder_id'] = Variable<int>(folderId);
    }
    {
      map['kind'] = Variable<String>(Tracks.$converterkind.toSql(kind));
    }
    map['kind_manual'] = Variable<bool>(kindManual);
    map['hidden'] = Variable<bool>(hidden);
    map['drm_protected'] = Variable<bool>(drmProtected);
    if (!nullToAbsent || rgTrackGain != null) {
      map['rg_track_gain'] = Variable<double>(rgTrackGain);
    }
    if (!nullToAbsent || rgAlbumGain != null) {
      map['rg_album_gain'] = Variable<double>(rgAlbumGain);
    }
    if (!nullToAbsent || rgTrackPeak != null) {
      map['rg_track_peak'] = Variable<double>(rgTrackPeak);
    }
    if (!nullToAbsent || rgAlbumPeak != null) {
      map['rg_album_peak'] = Variable<double>(rgAlbumPeak);
    }
    map['added_at'] = Variable<int>(addedAt);
    if (!nullToAbsent || missingSince != null) {
      map['missing_since'] = Variable<int>(missingSince);
    }
    map['search_text'] = Variable<String>(searchText);
    return map;
  }

  TracksCompanion toCompanion(bool nullToAbsent) {
    return TracksCompanion(
      id: Value(id),
      path: Value(path),
      size: Value(size),
      mtime: Value(mtime),
      headHash: headHash == null && nullToAbsent ? const Value.absent() : Value(headHash),
      durationMs: Value(durationMs),
      title: Value(title),
      artist: Value(artist),
      albumArtist: Value(albumArtist),
      album: Value(album),
      year: year == null && nullToAbsent ? const Value.absent() : Value(year),
      genre: Value(genre),
      trackNo: trackNo == null && nullToAbsent ? const Value.absent() : Value(trackNo),
      discNo: discNo == null && nullToAbsent ? const Value.absent() : Value(discNo),
      format: Value(format),
      bitrate: bitrate == null && nullToAbsent ? const Value.absent() : Value(bitrate),
      sampleRate: sampleRate == null && nullToAbsent ? const Value.absent() : Value(sampleRate),
      coverRef: coverRef == null && nullToAbsent ? const Value.absent() : Value(coverRef),
      folderId: folderId == null && nullToAbsent ? const Value.absent() : Value(folderId),
      kind: Value(kind),
      kindManual: Value(kindManual),
      hidden: Value(hidden),
      drmProtected: Value(drmProtected),
      rgTrackGain: rgTrackGain == null && nullToAbsent ? const Value.absent() : Value(rgTrackGain),
      rgAlbumGain: rgAlbumGain == null && nullToAbsent ? const Value.absent() : Value(rgAlbumGain),
      rgTrackPeak: rgTrackPeak == null && nullToAbsent ? const Value.absent() : Value(rgTrackPeak),
      rgAlbumPeak: rgAlbumPeak == null && nullToAbsent ? const Value.absent() : Value(rgAlbumPeak),
      addedAt: Value(addedAt),
      missingSince: missingSince == null && nullToAbsent ? const Value.absent() : Value(missingSince),
      searchText: Value(searchText),
    );
  }

  factory TrackRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TrackRow(
      id: serializer.fromJson<int>(json['id']),
      path: serializer.fromJson<String>(json['path']),
      size: serializer.fromJson<int>(json['size']),
      mtime: serializer.fromJson<int>(json['mtime']),
      headHash: serializer.fromJson<String?>(json['head_hash']),
      durationMs: serializer.fromJson<int>(json['duration_ms']),
      title: serializer.fromJson<String>(json['title']),
      artist: serializer.fromJson<String>(json['artist']),
      albumArtist: serializer.fromJson<String>(json['album_artist']),
      album: serializer.fromJson<String>(json['album']),
      year: serializer.fromJson<int?>(json['year']),
      genre: serializer.fromJson<String>(json['genre']),
      trackNo: serializer.fromJson<int?>(json['track_no']),
      discNo: serializer.fromJson<int?>(json['disc_no']),
      format: serializer.fromJson<String>(json['format']),
      bitrate: serializer.fromJson<int?>(json['bitrate']),
      sampleRate: serializer.fromJson<int?>(json['sample_rate']),
      coverRef: serializer.fromJson<String?>(json['cover_ref']),
      folderId: serializer.fromJson<int?>(json['folder_id']),
      kind: Tracks.$converterkind.fromJson(serializer.fromJson<String>(json['kind'])),
      kindManual: serializer.fromJson<bool>(json['kind_manual']),
      hidden: serializer.fromJson<bool>(json['hidden']),
      drmProtected: serializer.fromJson<bool>(json['drm_protected']),
      rgTrackGain: serializer.fromJson<double?>(json['rg_track_gain']),
      rgAlbumGain: serializer.fromJson<double?>(json['rg_album_gain']),
      rgTrackPeak: serializer.fromJson<double?>(json['rg_track_peak']),
      rgAlbumPeak: serializer.fromJson<double?>(json['rg_album_peak']),
      addedAt: serializer.fromJson<int>(json['added_at']),
      missingSince: serializer.fromJson<int?>(json['missing_since']),
      searchText: serializer.fromJson<String>(json['search_text']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'path': serializer.toJson<String>(path),
      'size': serializer.toJson<int>(size),
      'mtime': serializer.toJson<int>(mtime),
      'head_hash': serializer.toJson<String?>(headHash),
      'duration_ms': serializer.toJson<int>(durationMs),
      'title': serializer.toJson<String>(title),
      'artist': serializer.toJson<String>(artist),
      'album_artist': serializer.toJson<String>(albumArtist),
      'album': serializer.toJson<String>(album),
      'year': serializer.toJson<int?>(year),
      'genre': serializer.toJson<String>(genre),
      'track_no': serializer.toJson<int?>(trackNo),
      'disc_no': serializer.toJson<int?>(discNo),
      'format': serializer.toJson<String>(format),
      'bitrate': serializer.toJson<int?>(bitrate),
      'sample_rate': serializer.toJson<int?>(sampleRate),
      'cover_ref': serializer.toJson<String?>(coverRef),
      'folder_id': serializer.toJson<int?>(folderId),
      'kind': serializer.toJson<String>(Tracks.$converterkind.toJson(kind)),
      'kind_manual': serializer.toJson<bool>(kindManual),
      'hidden': serializer.toJson<bool>(hidden),
      'drm_protected': serializer.toJson<bool>(drmProtected),
      'rg_track_gain': serializer.toJson<double?>(rgTrackGain),
      'rg_album_gain': serializer.toJson<double?>(rgAlbumGain),
      'rg_track_peak': serializer.toJson<double?>(rgTrackPeak),
      'rg_album_peak': serializer.toJson<double?>(rgAlbumPeak),
      'added_at': serializer.toJson<int>(addedAt),
      'missing_since': serializer.toJson<int?>(missingSince),
      'search_text': serializer.toJson<String>(searchText),
    };
  }

  TrackRow copyWith({
    int? id,
    String? path,
    int? size,
    int? mtime,
    Value<String?> headHash = const Value.absent(),
    int? durationMs,
    String? title,
    String? artist,
    String? albumArtist,
    String? album,
    Value<int?> year = const Value.absent(),
    String? genre,
    Value<int?> trackNo = const Value.absent(),
    Value<int?> discNo = const Value.absent(),
    String? format,
    Value<int?> bitrate = const Value.absent(),
    Value<int?> sampleRate = const Value.absent(),
    Value<String?> coverRef = const Value.absent(),
    Value<int?> folderId = const Value.absent(),
    TrackKind? kind,
    bool? kindManual,
    bool? hidden,
    bool? drmProtected,
    Value<double?> rgTrackGain = const Value.absent(),
    Value<double?> rgAlbumGain = const Value.absent(),
    Value<double?> rgTrackPeak = const Value.absent(),
    Value<double?> rgAlbumPeak = const Value.absent(),
    int? addedAt,
    Value<int?> missingSince = const Value.absent(),
    String? searchText,
  }) => TrackRow(
    id: id ?? this.id,
    path: path ?? this.path,
    size: size ?? this.size,
    mtime: mtime ?? this.mtime,
    headHash: headHash.present ? headHash.value : this.headHash,
    durationMs: durationMs ?? this.durationMs,
    title: title ?? this.title,
    artist: artist ?? this.artist,
    albumArtist: albumArtist ?? this.albumArtist,
    album: album ?? this.album,
    year: year.present ? year.value : this.year,
    genre: genre ?? this.genre,
    trackNo: trackNo.present ? trackNo.value : this.trackNo,
    discNo: discNo.present ? discNo.value : this.discNo,
    format: format ?? this.format,
    bitrate: bitrate.present ? bitrate.value : this.bitrate,
    sampleRate: sampleRate.present ? sampleRate.value : this.sampleRate,
    coverRef: coverRef.present ? coverRef.value : this.coverRef,
    folderId: folderId.present ? folderId.value : this.folderId,
    kind: kind ?? this.kind,
    kindManual: kindManual ?? this.kindManual,
    hidden: hidden ?? this.hidden,
    drmProtected: drmProtected ?? this.drmProtected,
    rgTrackGain: rgTrackGain.present ? rgTrackGain.value : this.rgTrackGain,
    rgAlbumGain: rgAlbumGain.present ? rgAlbumGain.value : this.rgAlbumGain,
    rgTrackPeak: rgTrackPeak.present ? rgTrackPeak.value : this.rgTrackPeak,
    rgAlbumPeak: rgAlbumPeak.present ? rgAlbumPeak.value : this.rgAlbumPeak,
    addedAt: addedAt ?? this.addedAt,
    missingSince: missingSince.present ? missingSince.value : this.missingSince,
    searchText: searchText ?? this.searchText,
  );
  TrackRow copyWithCompanion(TracksCompanion data) {
    return TrackRow(
      id: data.id.present ? data.id.value : this.id,
      path: data.path.present ? data.path.value : this.path,
      size: data.size.present ? data.size.value : this.size,
      mtime: data.mtime.present ? data.mtime.value : this.mtime,
      headHash: data.headHash.present ? data.headHash.value : this.headHash,
      durationMs: data.durationMs.present ? data.durationMs.value : this.durationMs,
      title: data.title.present ? data.title.value : this.title,
      artist: data.artist.present ? data.artist.value : this.artist,
      albumArtist: data.albumArtist.present ? data.albumArtist.value : this.albumArtist,
      album: data.album.present ? data.album.value : this.album,
      year: data.year.present ? data.year.value : this.year,
      genre: data.genre.present ? data.genre.value : this.genre,
      trackNo: data.trackNo.present ? data.trackNo.value : this.trackNo,
      discNo: data.discNo.present ? data.discNo.value : this.discNo,
      format: data.format.present ? data.format.value : this.format,
      bitrate: data.bitrate.present ? data.bitrate.value : this.bitrate,
      sampleRate: data.sampleRate.present ? data.sampleRate.value : this.sampleRate,
      coverRef: data.coverRef.present ? data.coverRef.value : this.coverRef,
      folderId: data.folderId.present ? data.folderId.value : this.folderId,
      kind: data.kind.present ? data.kind.value : this.kind,
      kindManual: data.kindManual.present ? data.kindManual.value : this.kindManual,
      hidden: data.hidden.present ? data.hidden.value : this.hidden,
      drmProtected: data.drmProtected.present ? data.drmProtected.value : this.drmProtected,
      rgTrackGain: data.rgTrackGain.present ? data.rgTrackGain.value : this.rgTrackGain,
      rgAlbumGain: data.rgAlbumGain.present ? data.rgAlbumGain.value : this.rgAlbumGain,
      rgTrackPeak: data.rgTrackPeak.present ? data.rgTrackPeak.value : this.rgTrackPeak,
      rgAlbumPeak: data.rgAlbumPeak.present ? data.rgAlbumPeak.value : this.rgAlbumPeak,
      addedAt: data.addedAt.present ? data.addedAt.value : this.addedAt,
      missingSince: data.missingSince.present ? data.missingSince.value : this.missingSince,
      searchText: data.searchText.present ? data.searchText.value : this.searchText,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TrackRow(')
          ..write('id: $id, ')
          ..write('path: $path, ')
          ..write('size: $size, ')
          ..write('mtime: $mtime, ')
          ..write('headHash: $headHash, ')
          ..write('durationMs: $durationMs, ')
          ..write('title: $title, ')
          ..write('artist: $artist, ')
          ..write('albumArtist: $albumArtist, ')
          ..write('album: $album, ')
          ..write('year: $year, ')
          ..write('genre: $genre, ')
          ..write('trackNo: $trackNo, ')
          ..write('discNo: $discNo, ')
          ..write('format: $format, ')
          ..write('bitrate: $bitrate, ')
          ..write('sampleRate: $sampleRate, ')
          ..write('coverRef: $coverRef, ')
          ..write('folderId: $folderId, ')
          ..write('kind: $kind, ')
          ..write('kindManual: $kindManual, ')
          ..write('hidden: $hidden, ')
          ..write('drmProtected: $drmProtected, ')
          ..write('rgTrackGain: $rgTrackGain, ')
          ..write('rgAlbumGain: $rgAlbumGain, ')
          ..write('rgTrackPeak: $rgTrackPeak, ')
          ..write('rgAlbumPeak: $rgAlbumPeak, ')
          ..write('addedAt: $addedAt, ')
          ..write('missingSince: $missingSince, ')
          ..write('searchText: $searchText')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    path,
    size,
    mtime,
    headHash,
    durationMs,
    title,
    artist,
    albumArtist,
    album,
    year,
    genre,
    trackNo,
    discNo,
    format,
    bitrate,
    sampleRate,
    coverRef,
    folderId,
    kind,
    kindManual,
    hidden,
    drmProtected,
    rgTrackGain,
    rgAlbumGain,
    rgTrackPeak,
    rgAlbumPeak,
    addedAt,
    missingSince,
    searchText,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TrackRow &&
          other.id == this.id &&
          other.path == this.path &&
          other.size == this.size &&
          other.mtime == this.mtime &&
          other.headHash == this.headHash &&
          other.durationMs == this.durationMs &&
          other.title == this.title &&
          other.artist == this.artist &&
          other.albumArtist == this.albumArtist &&
          other.album == this.album &&
          other.year == this.year &&
          other.genre == this.genre &&
          other.trackNo == this.trackNo &&
          other.discNo == this.discNo &&
          other.format == this.format &&
          other.bitrate == this.bitrate &&
          other.sampleRate == this.sampleRate &&
          other.coverRef == this.coverRef &&
          other.folderId == this.folderId &&
          other.kind == this.kind &&
          other.kindManual == this.kindManual &&
          other.hidden == this.hidden &&
          other.drmProtected == this.drmProtected &&
          other.rgTrackGain == this.rgTrackGain &&
          other.rgAlbumGain == this.rgAlbumGain &&
          other.rgTrackPeak == this.rgTrackPeak &&
          other.rgAlbumPeak == this.rgAlbumPeak &&
          other.addedAt == this.addedAt &&
          other.missingSince == this.missingSince &&
          other.searchText == this.searchText);
}

class TracksCompanion extends UpdateCompanion<TrackRow> {
  final Value<int> id;
  final Value<String> path;
  final Value<int> size;
  final Value<int> mtime;
  final Value<String?> headHash;
  final Value<int> durationMs;
  final Value<String> title;
  final Value<String> artist;
  final Value<String> albumArtist;
  final Value<String> album;
  final Value<int?> year;
  final Value<String> genre;
  final Value<int?> trackNo;
  final Value<int?> discNo;
  final Value<String> format;
  final Value<int?> bitrate;
  final Value<int?> sampleRate;
  final Value<String?> coverRef;
  final Value<int?> folderId;
  final Value<TrackKind> kind;
  final Value<bool> kindManual;
  final Value<bool> hidden;
  final Value<bool> drmProtected;
  final Value<double?> rgTrackGain;
  final Value<double?> rgAlbumGain;
  final Value<double?> rgTrackPeak;
  final Value<double?> rgAlbumPeak;
  final Value<int> addedAt;
  final Value<int?> missingSince;
  final Value<String> searchText;
  const TracksCompanion({
    this.id = const Value.absent(),
    this.path = const Value.absent(),
    this.size = const Value.absent(),
    this.mtime = const Value.absent(),
    this.headHash = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.title = const Value.absent(),
    this.artist = const Value.absent(),
    this.albumArtist = const Value.absent(),
    this.album = const Value.absent(),
    this.year = const Value.absent(),
    this.genre = const Value.absent(),
    this.trackNo = const Value.absent(),
    this.discNo = const Value.absent(),
    this.format = const Value.absent(),
    this.bitrate = const Value.absent(),
    this.sampleRate = const Value.absent(),
    this.coverRef = const Value.absent(),
    this.folderId = const Value.absent(),
    this.kind = const Value.absent(),
    this.kindManual = const Value.absent(),
    this.hidden = const Value.absent(),
    this.drmProtected = const Value.absent(),
    this.rgTrackGain = const Value.absent(),
    this.rgAlbumGain = const Value.absent(),
    this.rgTrackPeak = const Value.absent(),
    this.rgAlbumPeak = const Value.absent(),
    this.addedAt = const Value.absent(),
    this.missingSince = const Value.absent(),
    this.searchText = const Value.absent(),
  });
  TracksCompanion.insert({
    this.id = const Value.absent(),
    required String path,
    required int size,
    required int mtime,
    this.headHash = const Value.absent(),
    required int durationMs,
    required String title,
    this.artist = const Value.absent(),
    this.albumArtist = const Value.absent(),
    this.album = const Value.absent(),
    this.year = const Value.absent(),
    this.genre = const Value.absent(),
    this.trackNo = const Value.absent(),
    this.discNo = const Value.absent(),
    this.format = const Value.absent(),
    this.bitrate = const Value.absent(),
    this.sampleRate = const Value.absent(),
    this.coverRef = const Value.absent(),
    this.folderId = const Value.absent(),
    this.kind = const Value.absent(),
    this.kindManual = const Value.absent(),
    this.hidden = const Value.absent(),
    this.drmProtected = const Value.absent(),
    this.rgTrackGain = const Value.absent(),
    this.rgAlbumGain = const Value.absent(),
    this.rgTrackPeak = const Value.absent(),
    this.rgAlbumPeak = const Value.absent(),
    required int addedAt,
    this.missingSince = const Value.absent(),
    this.searchText = const Value.absent(),
  }) : path = Value(path),
       size = Value(size),
       mtime = Value(mtime),
       durationMs = Value(durationMs),
       title = Value(title),
       addedAt = Value(addedAt);
  static Insertable<TrackRow> custom({
    Expression<int>? id,
    Expression<String>? path,
    Expression<int>? size,
    Expression<int>? mtime,
    Expression<String>? headHash,
    Expression<int>? durationMs,
    Expression<String>? title,
    Expression<String>? artist,
    Expression<String>? albumArtist,
    Expression<String>? album,
    Expression<int>? year,
    Expression<String>? genre,
    Expression<int>? trackNo,
    Expression<int>? discNo,
    Expression<String>? format,
    Expression<int>? bitrate,
    Expression<int>? sampleRate,
    Expression<String>? coverRef,
    Expression<int>? folderId,
    Expression<String>? kind,
    Expression<bool>? kindManual,
    Expression<bool>? hidden,
    Expression<bool>? drmProtected,
    Expression<double>? rgTrackGain,
    Expression<double>? rgAlbumGain,
    Expression<double>? rgTrackPeak,
    Expression<double>? rgAlbumPeak,
    Expression<int>? addedAt,
    Expression<int>? missingSince,
    Expression<String>? searchText,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (path != null) 'path': path,
      if (size != null) 'size': size,
      if (mtime != null) 'mtime': mtime,
      if (headHash != null) 'head_hash': headHash,
      if (durationMs != null) 'duration_ms': durationMs,
      if (title != null) 'title': title,
      if (artist != null) 'artist': artist,
      if (albumArtist != null) 'album_artist': albumArtist,
      if (album != null) 'album': album,
      if (year != null) 'year': year,
      if (genre != null) 'genre': genre,
      if (trackNo != null) 'track_no': trackNo,
      if (discNo != null) 'disc_no': discNo,
      if (format != null) 'format': format,
      if (bitrate != null) 'bitrate': bitrate,
      if (sampleRate != null) 'sample_rate': sampleRate,
      if (coverRef != null) 'cover_ref': coverRef,
      if (folderId != null) 'folder_id': folderId,
      if (kind != null) 'kind': kind,
      if (kindManual != null) 'kind_manual': kindManual,
      if (hidden != null) 'hidden': hidden,
      if (drmProtected != null) 'drm_protected': drmProtected,
      if (rgTrackGain != null) 'rg_track_gain': rgTrackGain,
      if (rgAlbumGain != null) 'rg_album_gain': rgAlbumGain,
      if (rgTrackPeak != null) 'rg_track_peak': rgTrackPeak,
      if (rgAlbumPeak != null) 'rg_album_peak': rgAlbumPeak,
      if (addedAt != null) 'added_at': addedAt,
      if (missingSince != null) 'missing_since': missingSince,
      if (searchText != null) 'search_text': searchText,
    });
  }

  TracksCompanion copyWith({
    Value<int>? id,
    Value<String>? path,
    Value<int>? size,
    Value<int>? mtime,
    Value<String?>? headHash,
    Value<int>? durationMs,
    Value<String>? title,
    Value<String>? artist,
    Value<String>? albumArtist,
    Value<String>? album,
    Value<int?>? year,
    Value<String>? genre,
    Value<int?>? trackNo,
    Value<int?>? discNo,
    Value<String>? format,
    Value<int?>? bitrate,
    Value<int?>? sampleRate,
    Value<String?>? coverRef,
    Value<int?>? folderId,
    Value<TrackKind>? kind,
    Value<bool>? kindManual,
    Value<bool>? hidden,
    Value<bool>? drmProtected,
    Value<double?>? rgTrackGain,
    Value<double?>? rgAlbumGain,
    Value<double?>? rgTrackPeak,
    Value<double?>? rgAlbumPeak,
    Value<int>? addedAt,
    Value<int?>? missingSince,
    Value<String>? searchText,
  }) {
    return TracksCompanion(
      id: id ?? this.id,
      path: path ?? this.path,
      size: size ?? this.size,
      mtime: mtime ?? this.mtime,
      headHash: headHash ?? this.headHash,
      durationMs: durationMs ?? this.durationMs,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      albumArtist: albumArtist ?? this.albumArtist,
      album: album ?? this.album,
      year: year ?? this.year,
      genre: genre ?? this.genre,
      trackNo: trackNo ?? this.trackNo,
      discNo: discNo ?? this.discNo,
      format: format ?? this.format,
      bitrate: bitrate ?? this.bitrate,
      sampleRate: sampleRate ?? this.sampleRate,
      coverRef: coverRef ?? this.coverRef,
      folderId: folderId ?? this.folderId,
      kind: kind ?? this.kind,
      kindManual: kindManual ?? this.kindManual,
      hidden: hidden ?? this.hidden,
      drmProtected: drmProtected ?? this.drmProtected,
      rgTrackGain: rgTrackGain ?? this.rgTrackGain,
      rgAlbumGain: rgAlbumGain ?? this.rgAlbumGain,
      rgTrackPeak: rgTrackPeak ?? this.rgTrackPeak,
      rgAlbumPeak: rgAlbumPeak ?? this.rgAlbumPeak,
      addedAt: addedAt ?? this.addedAt,
      missingSince: missingSince ?? this.missingSince,
      searchText: searchText ?? this.searchText,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (size.present) {
      map['size'] = Variable<int>(size.value);
    }
    if (mtime.present) {
      map['mtime'] = Variable<int>(mtime.value);
    }
    if (headHash.present) {
      map['head_hash'] = Variable<String>(headHash.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (artist.present) {
      map['artist'] = Variable<String>(artist.value);
    }
    if (albumArtist.present) {
      map['album_artist'] = Variable<String>(albumArtist.value);
    }
    if (album.present) {
      map['album'] = Variable<String>(album.value);
    }
    if (year.present) {
      map['year'] = Variable<int>(year.value);
    }
    if (genre.present) {
      map['genre'] = Variable<String>(genre.value);
    }
    if (trackNo.present) {
      map['track_no'] = Variable<int>(trackNo.value);
    }
    if (discNo.present) {
      map['disc_no'] = Variable<int>(discNo.value);
    }
    if (format.present) {
      map['format'] = Variable<String>(format.value);
    }
    if (bitrate.present) {
      map['bitrate'] = Variable<int>(bitrate.value);
    }
    if (sampleRate.present) {
      map['sample_rate'] = Variable<int>(sampleRate.value);
    }
    if (coverRef.present) {
      map['cover_ref'] = Variable<String>(coverRef.value);
    }
    if (folderId.present) {
      map['folder_id'] = Variable<int>(folderId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(Tracks.$converterkind.toSql(kind.value));
    }
    if (kindManual.present) {
      map['kind_manual'] = Variable<bool>(kindManual.value);
    }
    if (hidden.present) {
      map['hidden'] = Variable<bool>(hidden.value);
    }
    if (drmProtected.present) {
      map['drm_protected'] = Variable<bool>(drmProtected.value);
    }
    if (rgTrackGain.present) {
      map['rg_track_gain'] = Variable<double>(rgTrackGain.value);
    }
    if (rgAlbumGain.present) {
      map['rg_album_gain'] = Variable<double>(rgAlbumGain.value);
    }
    if (rgTrackPeak.present) {
      map['rg_track_peak'] = Variable<double>(rgTrackPeak.value);
    }
    if (rgAlbumPeak.present) {
      map['rg_album_peak'] = Variable<double>(rgAlbumPeak.value);
    }
    if (addedAt.present) {
      map['added_at'] = Variable<int>(addedAt.value);
    }
    if (missingSince.present) {
      map['missing_since'] = Variable<int>(missingSince.value);
    }
    if (searchText.present) {
      map['search_text'] = Variable<String>(searchText.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TracksCompanion(')
          ..write('id: $id, ')
          ..write('path: $path, ')
          ..write('size: $size, ')
          ..write('mtime: $mtime, ')
          ..write('headHash: $headHash, ')
          ..write('durationMs: $durationMs, ')
          ..write('title: $title, ')
          ..write('artist: $artist, ')
          ..write('albumArtist: $albumArtist, ')
          ..write('album: $album, ')
          ..write('year: $year, ')
          ..write('genre: $genre, ')
          ..write('trackNo: $trackNo, ')
          ..write('discNo: $discNo, ')
          ..write('format: $format, ')
          ..write('bitrate: $bitrate, ')
          ..write('sampleRate: $sampleRate, ')
          ..write('coverRef: $coverRef, ')
          ..write('folderId: $folderId, ')
          ..write('kind: $kind, ')
          ..write('kindManual: $kindManual, ')
          ..write('hidden: $hidden, ')
          ..write('drmProtected: $drmProtected, ')
          ..write('rgTrackGain: $rgTrackGain, ')
          ..write('rgAlbumGain: $rgAlbumGain, ')
          ..write('rgTrackPeak: $rgTrackPeak, ')
          ..write('rgAlbumPeak: $rgAlbumPeak, ')
          ..write('addedAt: $addedAt, ')
          ..write('missingSince: $missingSince, ')
          ..write('searchText: $searchText')
          ..write(')'))
        .toString();
  }
}

class Embeddings extends Table with TableInfo<Embeddings, EmbeddingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Embeddings(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _trackIdMeta = const VerificationMeta('trackId');
  late final GeneratedColumn<int> trackId = GeneratedColumn<int>(
    'track_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL PRIMARY KEY REFERENCES track(id)ON DELETE CASCADE',
  );
  static const VerificationMeta _backboneMeta = const VerificationMeta('backbone');
  late final GeneratedColumn<Uint8List> backbone = GeneratedColumn<Uint8List>(
    'backbone',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _moodMeta = const VerificationMeta('mood');
  late final GeneratedColumn<Uint8List> mood = GeneratedColumn<Uint8List>(
    'mood',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _styleMeta = const VerificationMeta('style');
  late final GeneratedColumn<Uint8List> style = GeneratedColumn<Uint8List>(
    'style',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _valenceMeta = const VerificationMeta('valence');
  late final GeneratedColumn<double> valence = GeneratedColumn<double>(
    'valence',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _arousalMeta = const VerificationMeta('arousal');
  late final GeneratedColumn<double> arousal = GeneratedColumn<double>(
    'arousal',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _modelVerMeta = const VerificationMeta('modelVer');
  late final GeneratedColumn<String> modelVer = GeneratedColumn<String>(
    'model_ver',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _analyzedAtMeta = const VerificationMeta('analyzedAt');
  late final GeneratedColumn<int> analyzedAt = GeneratedColumn<int>(
    'analyzed_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [trackId, backbone, mood, style, valence, arousal, modelVer, analyzedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'embedding';
  @override
  VerificationContext validateIntegrity(Insertable<EmbeddingRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('track_id')) {
      context.handle(_trackIdMeta, trackId.isAcceptableOrUnknown(data['track_id']!, _trackIdMeta));
    }
    if (data.containsKey('backbone')) {
      context.handle(_backboneMeta, backbone.isAcceptableOrUnknown(data['backbone']!, _backboneMeta));
    } else if (isInserting) {
      context.missing(_backboneMeta);
    }
    if (data.containsKey('mood')) {
      context.handle(_moodMeta, mood.isAcceptableOrUnknown(data['mood']!, _moodMeta));
    } else if (isInserting) {
      context.missing(_moodMeta);
    }
    if (data.containsKey('style')) {
      context.handle(_styleMeta, style.isAcceptableOrUnknown(data['style']!, _styleMeta));
    } else if (isInserting) {
      context.missing(_styleMeta);
    }
    if (data.containsKey('valence')) {
      context.handle(_valenceMeta, valence.isAcceptableOrUnknown(data['valence']!, _valenceMeta));
    } else if (isInserting) {
      context.missing(_valenceMeta);
    }
    if (data.containsKey('arousal')) {
      context.handle(_arousalMeta, arousal.isAcceptableOrUnknown(data['arousal']!, _arousalMeta));
    } else if (isInserting) {
      context.missing(_arousalMeta);
    }
    if (data.containsKey('model_ver')) {
      context.handle(_modelVerMeta, modelVer.isAcceptableOrUnknown(data['model_ver']!, _modelVerMeta));
    } else if (isInserting) {
      context.missing(_modelVerMeta);
    }
    if (data.containsKey('analyzed_at')) {
      context.handle(_analyzedAtMeta, analyzedAt.isAcceptableOrUnknown(data['analyzed_at']!, _analyzedAtMeta));
    } else if (isInserting) {
      context.missing(_analyzedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {trackId};
  @override
  EmbeddingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EmbeddingRow(
      trackId: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}track_id'])!,
      backbone: attachedDatabase.typeMapping.read(DriftSqlType.blob, data['${effectivePrefix}backbone'])!,
      mood: attachedDatabase.typeMapping.read(DriftSqlType.blob, data['${effectivePrefix}mood'])!,
      style: attachedDatabase.typeMapping.read(DriftSqlType.blob, data['${effectivePrefix}style'])!,
      valence: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}valence'])!,
      arousal: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}arousal'])!,
      modelVer: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}model_ver'])!,
      analyzedAt: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}analyzed_at'])!,
    );
  }

  @override
  Embeddings createAlias(String alias) {
    return Embeddings(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
}

class EmbeddingRow extends DataClass implements Insertable<EmbeddingRow> {
  final int trackId;
  final Uint8List backbone;
  final Uint8List mood;
  final Uint8List style;
  final double valence;
  final double arousal;
  final String modelVer;
  final int analyzedAt;
  const EmbeddingRow({
    required this.trackId,
    required this.backbone,
    required this.mood,
    required this.style,
    required this.valence,
    required this.arousal,
    required this.modelVer,
    required this.analyzedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['track_id'] = Variable<int>(trackId);
    map['backbone'] = Variable<Uint8List>(backbone);
    map['mood'] = Variable<Uint8List>(mood);
    map['style'] = Variable<Uint8List>(style);
    map['valence'] = Variable<double>(valence);
    map['arousal'] = Variable<double>(arousal);
    map['model_ver'] = Variable<String>(modelVer);
    map['analyzed_at'] = Variable<int>(analyzedAt);
    return map;
  }

  EmbeddingsCompanion toCompanion(bool nullToAbsent) {
    return EmbeddingsCompanion(
      trackId: Value(trackId),
      backbone: Value(backbone),
      mood: Value(mood),
      style: Value(style),
      valence: Value(valence),
      arousal: Value(arousal),
      modelVer: Value(modelVer),
      analyzedAt: Value(analyzedAt),
    );
  }

  factory EmbeddingRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EmbeddingRow(
      trackId: serializer.fromJson<int>(json['track_id']),
      backbone: serializer.fromJson<Uint8List>(json['backbone']),
      mood: serializer.fromJson<Uint8List>(json['mood']),
      style: serializer.fromJson<Uint8List>(json['style']),
      valence: serializer.fromJson<double>(json['valence']),
      arousal: serializer.fromJson<double>(json['arousal']),
      modelVer: serializer.fromJson<String>(json['model_ver']),
      analyzedAt: serializer.fromJson<int>(json['analyzed_at']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'track_id': serializer.toJson<int>(trackId),
      'backbone': serializer.toJson<Uint8List>(backbone),
      'mood': serializer.toJson<Uint8List>(mood),
      'style': serializer.toJson<Uint8List>(style),
      'valence': serializer.toJson<double>(valence),
      'arousal': serializer.toJson<double>(arousal),
      'model_ver': serializer.toJson<String>(modelVer),
      'analyzed_at': serializer.toJson<int>(analyzedAt),
    };
  }

  EmbeddingRow copyWith({
    int? trackId,
    Uint8List? backbone,
    Uint8List? mood,
    Uint8List? style,
    double? valence,
    double? arousal,
    String? modelVer,
    int? analyzedAt,
  }) => EmbeddingRow(
    trackId: trackId ?? this.trackId,
    backbone: backbone ?? this.backbone,
    mood: mood ?? this.mood,
    style: style ?? this.style,
    valence: valence ?? this.valence,
    arousal: arousal ?? this.arousal,
    modelVer: modelVer ?? this.modelVer,
    analyzedAt: analyzedAt ?? this.analyzedAt,
  );
  EmbeddingRow copyWithCompanion(EmbeddingsCompanion data) {
    return EmbeddingRow(
      trackId: data.trackId.present ? data.trackId.value : this.trackId,
      backbone: data.backbone.present ? data.backbone.value : this.backbone,
      mood: data.mood.present ? data.mood.value : this.mood,
      style: data.style.present ? data.style.value : this.style,
      valence: data.valence.present ? data.valence.value : this.valence,
      arousal: data.arousal.present ? data.arousal.value : this.arousal,
      modelVer: data.modelVer.present ? data.modelVer.value : this.modelVer,
      analyzedAt: data.analyzedAt.present ? data.analyzedAt.value : this.analyzedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('EmbeddingRow(')
          ..write('trackId: $trackId, ')
          ..write('backbone: $backbone, ')
          ..write('mood: $mood, ')
          ..write('style: $style, ')
          ..write('valence: $valence, ')
          ..write('arousal: $arousal, ')
          ..write('modelVer: $modelVer, ')
          ..write('analyzedAt: $analyzedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    trackId,
    $driftBlobEquality.hash(backbone),
    $driftBlobEquality.hash(mood),
    $driftBlobEquality.hash(style),
    valence,
    arousal,
    modelVer,
    analyzedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EmbeddingRow &&
          other.trackId == this.trackId &&
          $driftBlobEquality.equals(other.backbone, this.backbone) &&
          $driftBlobEquality.equals(other.mood, this.mood) &&
          $driftBlobEquality.equals(other.style, this.style) &&
          other.valence == this.valence &&
          other.arousal == this.arousal &&
          other.modelVer == this.modelVer &&
          other.analyzedAt == this.analyzedAt);
}

class EmbeddingsCompanion extends UpdateCompanion<EmbeddingRow> {
  final Value<int> trackId;
  final Value<Uint8List> backbone;
  final Value<Uint8List> mood;
  final Value<Uint8List> style;
  final Value<double> valence;
  final Value<double> arousal;
  final Value<String> modelVer;
  final Value<int> analyzedAt;
  const EmbeddingsCompanion({
    this.trackId = const Value.absent(),
    this.backbone = const Value.absent(),
    this.mood = const Value.absent(),
    this.style = const Value.absent(),
    this.valence = const Value.absent(),
    this.arousal = const Value.absent(),
    this.modelVer = const Value.absent(),
    this.analyzedAt = const Value.absent(),
  });
  EmbeddingsCompanion.insert({
    this.trackId = const Value.absent(),
    required Uint8List backbone,
    required Uint8List mood,
    required Uint8List style,
    required double valence,
    required double arousal,
    required String modelVer,
    required int analyzedAt,
  }) : backbone = Value(backbone),
       mood = Value(mood),
       style = Value(style),
       valence = Value(valence),
       arousal = Value(arousal),
       modelVer = Value(modelVer),
       analyzedAt = Value(analyzedAt);
  static Insertable<EmbeddingRow> custom({
    Expression<int>? trackId,
    Expression<Uint8List>? backbone,
    Expression<Uint8List>? mood,
    Expression<Uint8List>? style,
    Expression<double>? valence,
    Expression<double>? arousal,
    Expression<String>? modelVer,
    Expression<int>? analyzedAt,
  }) {
    return RawValuesInsertable({
      if (trackId != null) 'track_id': trackId,
      if (backbone != null) 'backbone': backbone,
      if (mood != null) 'mood': mood,
      if (style != null) 'style': style,
      if (valence != null) 'valence': valence,
      if (arousal != null) 'arousal': arousal,
      if (modelVer != null) 'model_ver': modelVer,
      if (analyzedAt != null) 'analyzed_at': analyzedAt,
    });
  }

  EmbeddingsCompanion copyWith({
    Value<int>? trackId,
    Value<Uint8List>? backbone,
    Value<Uint8List>? mood,
    Value<Uint8List>? style,
    Value<double>? valence,
    Value<double>? arousal,
    Value<String>? modelVer,
    Value<int>? analyzedAt,
  }) {
    return EmbeddingsCompanion(
      trackId: trackId ?? this.trackId,
      backbone: backbone ?? this.backbone,
      mood: mood ?? this.mood,
      style: style ?? this.style,
      valence: valence ?? this.valence,
      arousal: arousal ?? this.arousal,
      modelVer: modelVer ?? this.modelVer,
      analyzedAt: analyzedAt ?? this.analyzedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (trackId.present) {
      map['track_id'] = Variable<int>(trackId.value);
    }
    if (backbone.present) {
      map['backbone'] = Variable<Uint8List>(backbone.value);
    }
    if (mood.present) {
      map['mood'] = Variable<Uint8List>(mood.value);
    }
    if (style.present) {
      map['style'] = Variable<Uint8List>(style.value);
    }
    if (valence.present) {
      map['valence'] = Variable<double>(valence.value);
    }
    if (arousal.present) {
      map['arousal'] = Variable<double>(arousal.value);
    }
    if (modelVer.present) {
      map['model_ver'] = Variable<String>(modelVer.value);
    }
    if (analyzedAt.present) {
      map['analyzed_at'] = Variable<int>(analyzedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EmbeddingsCompanion(')
          ..write('trackId: $trackId, ')
          ..write('backbone: $backbone, ')
          ..write('mood: $mood, ')
          ..write('style: $style, ')
          ..write('valence: $valence, ')
          ..write('arousal: $arousal, ')
          ..write('modelVer: $modelVer, ')
          ..write('analyzedAt: $analyzedAt')
          ..write(')'))
        .toString();
  }
}

class PlayEvents extends Table with TableInfo<PlayEvents, PlayEventRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  PlayEvents(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY',
  );
  static const VerificationMeta _trackIdMeta = const VerificationMeta('trackId');
  late final GeneratedColumn<int> trackId = GeneratedColumn<int>(
    'track_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL REFERENCES track(id)ON DELETE CASCADE',
  );
  static const VerificationMeta _startedAtMeta = const VerificationMeta('startedAt');
  late final GeneratedColumn<int> startedAt = GeneratedColumn<int>(
    'started_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _endedAtMeta = const VerificationMeta('endedAt');
  late final GeneratedColumn<int> endedAt = GeneratedColumn<int>(
    'ended_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _playedMsMeta = const VerificationMeta('playedMs');
  late final GeneratedColumn<int> playedMs = GeneratedColumn<int>(
    'played_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta('durationMs');
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _exitPositionMsMeta = const VerificationMeta('exitPositionMs');
  late final GeneratedColumn<int> exitPositionMs = GeneratedColumn<int>(
    'exit_position_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  late final GeneratedColumnWithTypeConverter<EndReason, String> endReason = GeneratedColumn<String>(
    'end_reason',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  ).withConverter<EndReason>(PlayEvents.$converterendReason);
  late final GeneratedColumnWithTypeConverter<PlaySource, String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  ).withConverter<PlaySource>(PlayEvents.$convertersource);
  static const VerificationMeta _speedMeta = const VerificationMeta('speed');
  late final GeneratedColumn<double> speed = GeneratedColumn<double>(
    'speed',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1.0',
    defaultValue: const CustomExpression('1.0'),
  );
  static const VerificationMeta _countedMeta = const VerificationMeta('counted');
  late final GeneratedColumn<bool> counted = GeneratedColumn<bool>(
    'counted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _quickSkipMeta = const VerificationMeta('quickSkip');
  late final GeneratedColumn<bool> quickSkip = GeneratedColumn<bool>(
    'quick_skip',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  late final GeneratedColumnWithTypeConverter<DayPart?, String> ctxDaypart = GeneratedColumn<String>(
    'ctx_daypart',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  ).withConverter<DayPart?>(PlayEvents.$converterctxDaypartn);
  static const VerificationMeta _ctxHourMeta = const VerificationMeta('ctxHour');
  late final GeneratedColumn<int> ctxHour = GeneratedColumn<int>(
    'ctx_hour',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  late final GeneratedColumnWithTypeConverter<DayType?, String> ctxDaytype = GeneratedColumn<String>(
    'ctx_daytype',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  ).withConverter<DayType?>(PlayEvents.$converterctxDaytypen);
  late final GeneratedColumnWithTypeConverter<Season?, String> ctxSeason = GeneratedColumn<String>(
    'ctx_season',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  ).withConverter<Season?>(PlayEvents.$converterctxSeasonn);
  static const VerificationMeta _ctxDoyMeta = const VerificationMeta('ctxDoy');
  late final GeneratedColumn<int> ctxDoy = GeneratedColumn<int>(
    'ctx_doy',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  late final GeneratedColumnWithTypeConverter<Weather?, String> ctxWeather = GeneratedColumn<String>(
    'ctx_weather',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  ).withConverter<Weather?>(PlayEvents.$converterctxWeathern);
  static const VerificationMeta _ctxTempMeta = const VerificationMeta('ctxTemp');
  late final GeneratedColumn<int> ctxTemp = GeneratedColumn<int>(
    'ctx_temp',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _ctxDarkMeta = const VerificationMeta('ctxDark');
  late final GeneratedColumn<bool> ctxDark = GeneratedColumn<bool>(
    'ctx_dark',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  late final GeneratedColumnWithTypeConverter<Place?, String> ctxPlace = GeneratedColumn<String>(
    'ctx_place',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  ).withConverter<Place?>(PlayEvents.$converterctxPlacen);
  late final GeneratedColumnWithTypeConverter<AudioOutput?, String> ctxOutput = GeneratedColumn<String>(
    'ctx_output',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  ).withConverter<AudioOutput?>(PlayEvents.$converterctxOutputn);
  @override
  List<GeneratedColumn> get $columns => [
    id,
    trackId,
    startedAt,
    endedAt,
    playedMs,
    durationMs,
    exitPositionMs,
    endReason,
    source,
    speed,
    counted,
    quickSkip,
    ctxDaypart,
    ctxHour,
    ctxDaytype,
    ctxSeason,
    ctxDoy,
    ctxWeather,
    ctxTemp,
    ctxDark,
    ctxPlace,
    ctxOutput,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'play_event';
  @override
  VerificationContext validateIntegrity(Insertable<PlayEventRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('track_id')) {
      context.handle(_trackIdMeta, trackId.isAcceptableOrUnknown(data['track_id']!, _trackIdMeta));
    } else if (isInserting) {
      context.missing(_trackIdMeta);
    }
    if (data.containsKey('started_at')) {
      context.handle(_startedAtMeta, startedAt.isAcceptableOrUnknown(data['started_at']!, _startedAtMeta));
    } else if (isInserting) {
      context.missing(_startedAtMeta);
    }
    if (data.containsKey('ended_at')) {
      context.handle(_endedAtMeta, endedAt.isAcceptableOrUnknown(data['ended_at']!, _endedAtMeta));
    } else if (isInserting) {
      context.missing(_endedAtMeta);
    }
    if (data.containsKey('played_ms')) {
      context.handle(_playedMsMeta, playedMs.isAcceptableOrUnknown(data['played_ms']!, _playedMsMeta));
    } else if (isInserting) {
      context.missing(_playedMsMeta);
    }
    if (data.containsKey('duration_ms')) {
      context.handle(_durationMsMeta, durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta));
    } else if (isInserting) {
      context.missing(_durationMsMeta);
    }
    if (data.containsKey('exit_position_ms')) {
      context.handle(
        _exitPositionMsMeta,
        exitPositionMs.isAcceptableOrUnknown(data['exit_position_ms']!, _exitPositionMsMeta),
      );
    }
    if (data.containsKey('speed')) {
      context.handle(_speedMeta, speed.isAcceptableOrUnknown(data['speed']!, _speedMeta));
    }
    if (data.containsKey('counted')) {
      context.handle(_countedMeta, counted.isAcceptableOrUnknown(data['counted']!, _countedMeta));
    } else if (isInserting) {
      context.missing(_countedMeta);
    }
    if (data.containsKey('quick_skip')) {
      context.handle(_quickSkipMeta, quickSkip.isAcceptableOrUnknown(data['quick_skip']!, _quickSkipMeta));
    } else if (isInserting) {
      context.missing(_quickSkipMeta);
    }
    if (data.containsKey('ctx_hour')) {
      context.handle(_ctxHourMeta, ctxHour.isAcceptableOrUnknown(data['ctx_hour']!, _ctxHourMeta));
    }
    if (data.containsKey('ctx_doy')) {
      context.handle(_ctxDoyMeta, ctxDoy.isAcceptableOrUnknown(data['ctx_doy']!, _ctxDoyMeta));
    }
    if (data.containsKey('ctx_temp')) {
      context.handle(_ctxTempMeta, ctxTemp.isAcceptableOrUnknown(data['ctx_temp']!, _ctxTempMeta));
    }
    if (data.containsKey('ctx_dark')) {
      context.handle(_ctxDarkMeta, ctxDark.isAcceptableOrUnknown(data['ctx_dark']!, _ctxDarkMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PlayEventRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PlayEventRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      trackId: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}track_id'])!,
      startedAt: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}started_at'])!,
      endedAt: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}ended_at'])!,
      playedMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}played_ms'])!,
      durationMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}duration_ms'])!,
      exitPositionMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}exit_position_ms']),
      endReason: PlayEvents.$converterendReason.fromSql(
        attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}end_reason'])!,
      ),
      source: PlayEvents.$convertersource.fromSql(
        attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}source'])!,
      ),
      speed: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}speed'])!,
      counted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}counted'])!,
      quickSkip: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}quick_skip'])!,
      ctxDaypart: PlayEvents.$converterctxDaypartn.fromSql(
        attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}ctx_daypart']),
      ),
      ctxHour: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}ctx_hour']),
      ctxDaytype: PlayEvents.$converterctxDaytypen.fromSql(
        attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}ctx_daytype']),
      ),
      ctxSeason: PlayEvents.$converterctxSeasonn.fromSql(
        attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}ctx_season']),
      ),
      ctxDoy: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}ctx_doy']),
      ctxWeather: PlayEvents.$converterctxWeathern.fromSql(
        attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}ctx_weather']),
      ),
      ctxTemp: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}ctx_temp']),
      ctxDark: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}ctx_dark']),
      ctxPlace: PlayEvents.$converterctxPlacen.fromSql(
        attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}ctx_place']),
      ),
      ctxOutput: PlayEvents.$converterctxOutputn.fromSql(
        attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}ctx_output']),
      ),
    );
  }

  @override
  PlayEvents createAlias(String alias) {
    return PlayEvents(attachedDatabase, alias);
  }

  static JsonTypeConverter2<EndReason, String, String> $converterendReason = const EnumNameConverter<EndReason>(
    EndReason.values,
  );
  static JsonTypeConverter2<PlaySource, String, String> $convertersource = const EnumNameConverter<PlaySource>(
    PlaySource.values,
  );
  static JsonTypeConverter2<DayPart, String, String> $converterctxDaypart = const EnumNameConverter<DayPart>(
    DayPart.values,
  );
  static JsonTypeConverter2<DayPart?, String?, String?> $converterctxDaypartn = JsonTypeConverter2.asNullable(
    $converterctxDaypart,
  );
  static JsonTypeConverter2<DayType, String, String> $converterctxDaytype = const EnumNameConverter<DayType>(
    DayType.values,
  );
  static JsonTypeConverter2<DayType?, String?, String?> $converterctxDaytypen = JsonTypeConverter2.asNullable(
    $converterctxDaytype,
  );
  static JsonTypeConverter2<Season, String, String> $converterctxSeason = const EnumNameConverter<Season>(
    Season.values,
  );
  static JsonTypeConverter2<Season?, String?, String?> $converterctxSeasonn = JsonTypeConverter2.asNullable(
    $converterctxSeason,
  );
  static JsonTypeConverter2<Weather, String, String> $converterctxWeather = const EnumNameConverter<Weather>(
    Weather.values,
  );
  static JsonTypeConverter2<Weather?, String?, String?> $converterctxWeathern = JsonTypeConverter2.asNullable(
    $converterctxWeather,
  );
  static JsonTypeConverter2<Place, String, String> $converterctxPlace = const EnumNameConverter<Place>(Place.values);
  static JsonTypeConverter2<Place?, String?, String?> $converterctxPlacen = JsonTypeConverter2.asNullable(
    $converterctxPlace,
  );
  static JsonTypeConverter2<AudioOutput, String, String> $converterctxOutput = const EnumNameConverter<AudioOutput>(
    AudioOutput.values,
  );
  static JsonTypeConverter2<AudioOutput?, String?, String?> $converterctxOutputn = JsonTypeConverter2.asNullable(
    $converterctxOutput,
  );
  @override
  bool get dontWriteConstraints => true;
}

class PlayEventRow extends DataClass implements Insertable<PlayEventRow> {
  final String id;
  final int trackId;
  final int startedAt;
  final int endedAt;
  final int playedMs;
  final int durationMs;
  final int? exitPositionMs;
  final EndReason endReason;
  final PlaySource source;
  final double speed;
  final bool counted;
  final bool quickSkip;
  final DayPart? ctxDaypart;
  final int? ctxHour;
  final DayType? ctxDaytype;
  final Season? ctxSeason;
  final int? ctxDoy;
  final Weather? ctxWeather;
  final int? ctxTemp;
  final bool? ctxDark;
  final Place? ctxPlace;
  final AudioOutput? ctxOutput;
  const PlayEventRow({
    required this.id,
    required this.trackId,
    required this.startedAt,
    required this.endedAt,
    required this.playedMs,
    required this.durationMs,
    this.exitPositionMs,
    required this.endReason,
    required this.source,
    required this.speed,
    required this.counted,
    required this.quickSkip,
    this.ctxDaypart,
    this.ctxHour,
    this.ctxDaytype,
    this.ctxSeason,
    this.ctxDoy,
    this.ctxWeather,
    this.ctxTemp,
    this.ctxDark,
    this.ctxPlace,
    this.ctxOutput,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['track_id'] = Variable<int>(trackId);
    map['started_at'] = Variable<int>(startedAt);
    map['ended_at'] = Variable<int>(endedAt);
    map['played_ms'] = Variable<int>(playedMs);
    map['duration_ms'] = Variable<int>(durationMs);
    if (!nullToAbsent || exitPositionMs != null) {
      map['exit_position_ms'] = Variable<int>(exitPositionMs);
    }
    {
      map['end_reason'] = Variable<String>(PlayEvents.$converterendReason.toSql(endReason));
    }
    {
      map['source'] = Variable<String>(PlayEvents.$convertersource.toSql(source));
    }
    map['speed'] = Variable<double>(speed);
    map['counted'] = Variable<bool>(counted);
    map['quick_skip'] = Variable<bool>(quickSkip);
    if (!nullToAbsent || ctxDaypart != null) {
      map['ctx_daypart'] = Variable<String>(PlayEvents.$converterctxDaypartn.toSql(ctxDaypart));
    }
    if (!nullToAbsent || ctxHour != null) {
      map['ctx_hour'] = Variable<int>(ctxHour);
    }
    if (!nullToAbsent || ctxDaytype != null) {
      map['ctx_daytype'] = Variable<String>(PlayEvents.$converterctxDaytypen.toSql(ctxDaytype));
    }
    if (!nullToAbsent || ctxSeason != null) {
      map['ctx_season'] = Variable<String>(PlayEvents.$converterctxSeasonn.toSql(ctxSeason));
    }
    if (!nullToAbsent || ctxDoy != null) {
      map['ctx_doy'] = Variable<int>(ctxDoy);
    }
    if (!nullToAbsent || ctxWeather != null) {
      map['ctx_weather'] = Variable<String>(PlayEvents.$converterctxWeathern.toSql(ctxWeather));
    }
    if (!nullToAbsent || ctxTemp != null) {
      map['ctx_temp'] = Variable<int>(ctxTemp);
    }
    if (!nullToAbsent || ctxDark != null) {
      map['ctx_dark'] = Variable<bool>(ctxDark);
    }
    if (!nullToAbsent || ctxPlace != null) {
      map['ctx_place'] = Variable<String>(PlayEvents.$converterctxPlacen.toSql(ctxPlace));
    }
    if (!nullToAbsent || ctxOutput != null) {
      map['ctx_output'] = Variable<String>(PlayEvents.$converterctxOutputn.toSql(ctxOutput));
    }
    return map;
  }

  PlayEventsCompanion toCompanion(bool nullToAbsent) {
    return PlayEventsCompanion(
      id: Value(id),
      trackId: Value(trackId),
      startedAt: Value(startedAt),
      endedAt: Value(endedAt),
      playedMs: Value(playedMs),
      durationMs: Value(durationMs),
      exitPositionMs: exitPositionMs == null && nullToAbsent ? const Value.absent() : Value(exitPositionMs),
      endReason: Value(endReason),
      source: Value(source),
      speed: Value(speed),
      counted: Value(counted),
      quickSkip: Value(quickSkip),
      ctxDaypart: ctxDaypart == null && nullToAbsent ? const Value.absent() : Value(ctxDaypart),
      ctxHour: ctxHour == null && nullToAbsent ? const Value.absent() : Value(ctxHour),
      ctxDaytype: ctxDaytype == null && nullToAbsent ? const Value.absent() : Value(ctxDaytype),
      ctxSeason: ctxSeason == null && nullToAbsent ? const Value.absent() : Value(ctxSeason),
      ctxDoy: ctxDoy == null && nullToAbsent ? const Value.absent() : Value(ctxDoy),
      ctxWeather: ctxWeather == null && nullToAbsent ? const Value.absent() : Value(ctxWeather),
      ctxTemp: ctxTemp == null && nullToAbsent ? const Value.absent() : Value(ctxTemp),
      ctxDark: ctxDark == null && nullToAbsent ? const Value.absent() : Value(ctxDark),
      ctxPlace: ctxPlace == null && nullToAbsent ? const Value.absent() : Value(ctxPlace),
      ctxOutput: ctxOutput == null && nullToAbsent ? const Value.absent() : Value(ctxOutput),
    );
  }

  factory PlayEventRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PlayEventRow(
      id: serializer.fromJson<String>(json['id']),
      trackId: serializer.fromJson<int>(json['track_id']),
      startedAt: serializer.fromJson<int>(json['started_at']),
      endedAt: serializer.fromJson<int>(json['ended_at']),
      playedMs: serializer.fromJson<int>(json['played_ms']),
      durationMs: serializer.fromJson<int>(json['duration_ms']),
      exitPositionMs: serializer.fromJson<int?>(json['exit_position_ms']),
      endReason: PlayEvents.$converterendReason.fromJson(serializer.fromJson<String>(json['end_reason'])),
      source: PlayEvents.$convertersource.fromJson(serializer.fromJson<String>(json['source'])),
      speed: serializer.fromJson<double>(json['speed']),
      counted: serializer.fromJson<bool>(json['counted']),
      quickSkip: serializer.fromJson<bool>(json['quick_skip']),
      ctxDaypart: PlayEvents.$converterctxDaypartn.fromJson(serializer.fromJson<String?>(json['ctx_daypart'])),
      ctxHour: serializer.fromJson<int?>(json['ctx_hour']),
      ctxDaytype: PlayEvents.$converterctxDaytypen.fromJson(serializer.fromJson<String?>(json['ctx_daytype'])),
      ctxSeason: PlayEvents.$converterctxSeasonn.fromJson(serializer.fromJson<String?>(json['ctx_season'])),
      ctxDoy: serializer.fromJson<int?>(json['ctx_doy']),
      ctxWeather: PlayEvents.$converterctxWeathern.fromJson(serializer.fromJson<String?>(json['ctx_weather'])),
      ctxTemp: serializer.fromJson<int?>(json['ctx_temp']),
      ctxDark: serializer.fromJson<bool?>(json['ctx_dark']),
      ctxPlace: PlayEvents.$converterctxPlacen.fromJson(serializer.fromJson<String?>(json['ctx_place'])),
      ctxOutput: PlayEvents.$converterctxOutputn.fromJson(serializer.fromJson<String?>(json['ctx_output'])),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'track_id': serializer.toJson<int>(trackId),
      'started_at': serializer.toJson<int>(startedAt),
      'ended_at': serializer.toJson<int>(endedAt),
      'played_ms': serializer.toJson<int>(playedMs),
      'duration_ms': serializer.toJson<int>(durationMs),
      'exit_position_ms': serializer.toJson<int?>(exitPositionMs),
      'end_reason': serializer.toJson<String>(PlayEvents.$converterendReason.toJson(endReason)),
      'source': serializer.toJson<String>(PlayEvents.$convertersource.toJson(source)),
      'speed': serializer.toJson<double>(speed),
      'counted': serializer.toJson<bool>(counted),
      'quick_skip': serializer.toJson<bool>(quickSkip),
      'ctx_daypart': serializer.toJson<String?>(PlayEvents.$converterctxDaypartn.toJson(ctxDaypart)),
      'ctx_hour': serializer.toJson<int?>(ctxHour),
      'ctx_daytype': serializer.toJson<String?>(PlayEvents.$converterctxDaytypen.toJson(ctxDaytype)),
      'ctx_season': serializer.toJson<String?>(PlayEvents.$converterctxSeasonn.toJson(ctxSeason)),
      'ctx_doy': serializer.toJson<int?>(ctxDoy),
      'ctx_weather': serializer.toJson<String?>(PlayEvents.$converterctxWeathern.toJson(ctxWeather)),
      'ctx_temp': serializer.toJson<int?>(ctxTemp),
      'ctx_dark': serializer.toJson<bool?>(ctxDark),
      'ctx_place': serializer.toJson<String?>(PlayEvents.$converterctxPlacen.toJson(ctxPlace)),
      'ctx_output': serializer.toJson<String?>(PlayEvents.$converterctxOutputn.toJson(ctxOutput)),
    };
  }

  PlayEventRow copyWith({
    String? id,
    int? trackId,
    int? startedAt,
    int? endedAt,
    int? playedMs,
    int? durationMs,
    Value<int?> exitPositionMs = const Value.absent(),
    EndReason? endReason,
    PlaySource? source,
    double? speed,
    bool? counted,
    bool? quickSkip,
    Value<DayPart?> ctxDaypart = const Value.absent(),
    Value<int?> ctxHour = const Value.absent(),
    Value<DayType?> ctxDaytype = const Value.absent(),
    Value<Season?> ctxSeason = const Value.absent(),
    Value<int?> ctxDoy = const Value.absent(),
    Value<Weather?> ctxWeather = const Value.absent(),
    Value<int?> ctxTemp = const Value.absent(),
    Value<bool?> ctxDark = const Value.absent(),
    Value<Place?> ctxPlace = const Value.absent(),
    Value<AudioOutput?> ctxOutput = const Value.absent(),
  }) => PlayEventRow(
    id: id ?? this.id,
    trackId: trackId ?? this.trackId,
    startedAt: startedAt ?? this.startedAt,
    endedAt: endedAt ?? this.endedAt,
    playedMs: playedMs ?? this.playedMs,
    durationMs: durationMs ?? this.durationMs,
    exitPositionMs: exitPositionMs.present ? exitPositionMs.value : this.exitPositionMs,
    endReason: endReason ?? this.endReason,
    source: source ?? this.source,
    speed: speed ?? this.speed,
    counted: counted ?? this.counted,
    quickSkip: quickSkip ?? this.quickSkip,
    ctxDaypart: ctxDaypart.present ? ctxDaypart.value : this.ctxDaypart,
    ctxHour: ctxHour.present ? ctxHour.value : this.ctxHour,
    ctxDaytype: ctxDaytype.present ? ctxDaytype.value : this.ctxDaytype,
    ctxSeason: ctxSeason.present ? ctxSeason.value : this.ctxSeason,
    ctxDoy: ctxDoy.present ? ctxDoy.value : this.ctxDoy,
    ctxWeather: ctxWeather.present ? ctxWeather.value : this.ctxWeather,
    ctxTemp: ctxTemp.present ? ctxTemp.value : this.ctxTemp,
    ctxDark: ctxDark.present ? ctxDark.value : this.ctxDark,
    ctxPlace: ctxPlace.present ? ctxPlace.value : this.ctxPlace,
    ctxOutput: ctxOutput.present ? ctxOutput.value : this.ctxOutput,
  );
  PlayEventRow copyWithCompanion(PlayEventsCompanion data) {
    return PlayEventRow(
      id: data.id.present ? data.id.value : this.id,
      trackId: data.trackId.present ? data.trackId.value : this.trackId,
      startedAt: data.startedAt.present ? data.startedAt.value : this.startedAt,
      endedAt: data.endedAt.present ? data.endedAt.value : this.endedAt,
      playedMs: data.playedMs.present ? data.playedMs.value : this.playedMs,
      durationMs: data.durationMs.present ? data.durationMs.value : this.durationMs,
      exitPositionMs: data.exitPositionMs.present ? data.exitPositionMs.value : this.exitPositionMs,
      endReason: data.endReason.present ? data.endReason.value : this.endReason,
      source: data.source.present ? data.source.value : this.source,
      speed: data.speed.present ? data.speed.value : this.speed,
      counted: data.counted.present ? data.counted.value : this.counted,
      quickSkip: data.quickSkip.present ? data.quickSkip.value : this.quickSkip,
      ctxDaypart: data.ctxDaypart.present ? data.ctxDaypart.value : this.ctxDaypart,
      ctxHour: data.ctxHour.present ? data.ctxHour.value : this.ctxHour,
      ctxDaytype: data.ctxDaytype.present ? data.ctxDaytype.value : this.ctxDaytype,
      ctxSeason: data.ctxSeason.present ? data.ctxSeason.value : this.ctxSeason,
      ctxDoy: data.ctxDoy.present ? data.ctxDoy.value : this.ctxDoy,
      ctxWeather: data.ctxWeather.present ? data.ctxWeather.value : this.ctxWeather,
      ctxTemp: data.ctxTemp.present ? data.ctxTemp.value : this.ctxTemp,
      ctxDark: data.ctxDark.present ? data.ctxDark.value : this.ctxDark,
      ctxPlace: data.ctxPlace.present ? data.ctxPlace.value : this.ctxPlace,
      ctxOutput: data.ctxOutput.present ? data.ctxOutput.value : this.ctxOutput,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PlayEventRow(')
          ..write('id: $id, ')
          ..write('trackId: $trackId, ')
          ..write('startedAt: $startedAt, ')
          ..write('endedAt: $endedAt, ')
          ..write('playedMs: $playedMs, ')
          ..write('durationMs: $durationMs, ')
          ..write('exitPositionMs: $exitPositionMs, ')
          ..write('endReason: $endReason, ')
          ..write('source: $source, ')
          ..write('speed: $speed, ')
          ..write('counted: $counted, ')
          ..write('quickSkip: $quickSkip, ')
          ..write('ctxDaypart: $ctxDaypart, ')
          ..write('ctxHour: $ctxHour, ')
          ..write('ctxDaytype: $ctxDaytype, ')
          ..write('ctxSeason: $ctxSeason, ')
          ..write('ctxDoy: $ctxDoy, ')
          ..write('ctxWeather: $ctxWeather, ')
          ..write('ctxTemp: $ctxTemp, ')
          ..write('ctxDark: $ctxDark, ')
          ..write('ctxPlace: $ctxPlace, ')
          ..write('ctxOutput: $ctxOutput')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    trackId,
    startedAt,
    endedAt,
    playedMs,
    durationMs,
    exitPositionMs,
    endReason,
    source,
    speed,
    counted,
    quickSkip,
    ctxDaypart,
    ctxHour,
    ctxDaytype,
    ctxSeason,
    ctxDoy,
    ctxWeather,
    ctxTemp,
    ctxDark,
    ctxPlace,
    ctxOutput,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlayEventRow &&
          other.id == this.id &&
          other.trackId == this.trackId &&
          other.startedAt == this.startedAt &&
          other.endedAt == this.endedAt &&
          other.playedMs == this.playedMs &&
          other.durationMs == this.durationMs &&
          other.exitPositionMs == this.exitPositionMs &&
          other.endReason == this.endReason &&
          other.source == this.source &&
          other.speed == this.speed &&
          other.counted == this.counted &&
          other.quickSkip == this.quickSkip &&
          other.ctxDaypart == this.ctxDaypart &&
          other.ctxHour == this.ctxHour &&
          other.ctxDaytype == this.ctxDaytype &&
          other.ctxSeason == this.ctxSeason &&
          other.ctxDoy == this.ctxDoy &&
          other.ctxWeather == this.ctxWeather &&
          other.ctxTemp == this.ctxTemp &&
          other.ctxDark == this.ctxDark &&
          other.ctxPlace == this.ctxPlace &&
          other.ctxOutput == this.ctxOutput);
}

class PlayEventsCompanion extends UpdateCompanion<PlayEventRow> {
  final Value<String> id;
  final Value<int> trackId;
  final Value<int> startedAt;
  final Value<int> endedAt;
  final Value<int> playedMs;
  final Value<int> durationMs;
  final Value<int?> exitPositionMs;
  final Value<EndReason> endReason;
  final Value<PlaySource> source;
  final Value<double> speed;
  final Value<bool> counted;
  final Value<bool> quickSkip;
  final Value<DayPart?> ctxDaypart;
  final Value<int?> ctxHour;
  final Value<DayType?> ctxDaytype;
  final Value<Season?> ctxSeason;
  final Value<int?> ctxDoy;
  final Value<Weather?> ctxWeather;
  final Value<int?> ctxTemp;
  final Value<bool?> ctxDark;
  final Value<Place?> ctxPlace;
  final Value<AudioOutput?> ctxOutput;
  final Value<int> rowid;
  const PlayEventsCompanion({
    this.id = const Value.absent(),
    this.trackId = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.endedAt = const Value.absent(),
    this.playedMs = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.exitPositionMs = const Value.absent(),
    this.endReason = const Value.absent(),
    this.source = const Value.absent(),
    this.speed = const Value.absent(),
    this.counted = const Value.absent(),
    this.quickSkip = const Value.absent(),
    this.ctxDaypart = const Value.absent(),
    this.ctxHour = const Value.absent(),
    this.ctxDaytype = const Value.absent(),
    this.ctxSeason = const Value.absent(),
    this.ctxDoy = const Value.absent(),
    this.ctxWeather = const Value.absent(),
    this.ctxTemp = const Value.absent(),
    this.ctxDark = const Value.absent(),
    this.ctxPlace = const Value.absent(),
    this.ctxOutput = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PlayEventsCompanion.insert({
    required String id,
    required int trackId,
    required int startedAt,
    required int endedAt,
    required int playedMs,
    required int durationMs,
    this.exitPositionMs = const Value.absent(),
    required EndReason endReason,
    required PlaySource source,
    this.speed = const Value.absent(),
    required bool counted,
    required bool quickSkip,
    this.ctxDaypart = const Value.absent(),
    this.ctxHour = const Value.absent(),
    this.ctxDaytype = const Value.absent(),
    this.ctxSeason = const Value.absent(),
    this.ctxDoy = const Value.absent(),
    this.ctxWeather = const Value.absent(),
    this.ctxTemp = const Value.absent(),
    this.ctxDark = const Value.absent(),
    this.ctxPlace = const Value.absent(),
    this.ctxOutput = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       trackId = Value(trackId),
       startedAt = Value(startedAt),
       endedAt = Value(endedAt),
       playedMs = Value(playedMs),
       durationMs = Value(durationMs),
       endReason = Value(endReason),
       source = Value(source),
       counted = Value(counted),
       quickSkip = Value(quickSkip);
  static Insertable<PlayEventRow> custom({
    Expression<String>? id,
    Expression<int>? trackId,
    Expression<int>? startedAt,
    Expression<int>? endedAt,
    Expression<int>? playedMs,
    Expression<int>? durationMs,
    Expression<int>? exitPositionMs,
    Expression<String>? endReason,
    Expression<String>? source,
    Expression<double>? speed,
    Expression<bool>? counted,
    Expression<bool>? quickSkip,
    Expression<String>? ctxDaypart,
    Expression<int>? ctxHour,
    Expression<String>? ctxDaytype,
    Expression<String>? ctxSeason,
    Expression<int>? ctxDoy,
    Expression<String>? ctxWeather,
    Expression<int>? ctxTemp,
    Expression<bool>? ctxDark,
    Expression<String>? ctxPlace,
    Expression<String>? ctxOutput,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (trackId != null) 'track_id': trackId,
      if (startedAt != null) 'started_at': startedAt,
      if (endedAt != null) 'ended_at': endedAt,
      if (playedMs != null) 'played_ms': playedMs,
      if (durationMs != null) 'duration_ms': durationMs,
      if (exitPositionMs != null) 'exit_position_ms': exitPositionMs,
      if (endReason != null) 'end_reason': endReason,
      if (source != null) 'source': source,
      if (speed != null) 'speed': speed,
      if (counted != null) 'counted': counted,
      if (quickSkip != null) 'quick_skip': quickSkip,
      if (ctxDaypart != null) 'ctx_daypart': ctxDaypart,
      if (ctxHour != null) 'ctx_hour': ctxHour,
      if (ctxDaytype != null) 'ctx_daytype': ctxDaytype,
      if (ctxSeason != null) 'ctx_season': ctxSeason,
      if (ctxDoy != null) 'ctx_doy': ctxDoy,
      if (ctxWeather != null) 'ctx_weather': ctxWeather,
      if (ctxTemp != null) 'ctx_temp': ctxTemp,
      if (ctxDark != null) 'ctx_dark': ctxDark,
      if (ctxPlace != null) 'ctx_place': ctxPlace,
      if (ctxOutput != null) 'ctx_output': ctxOutput,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PlayEventsCompanion copyWith({
    Value<String>? id,
    Value<int>? trackId,
    Value<int>? startedAt,
    Value<int>? endedAt,
    Value<int>? playedMs,
    Value<int>? durationMs,
    Value<int?>? exitPositionMs,
    Value<EndReason>? endReason,
    Value<PlaySource>? source,
    Value<double>? speed,
    Value<bool>? counted,
    Value<bool>? quickSkip,
    Value<DayPart?>? ctxDaypart,
    Value<int?>? ctxHour,
    Value<DayType?>? ctxDaytype,
    Value<Season?>? ctxSeason,
    Value<int?>? ctxDoy,
    Value<Weather?>? ctxWeather,
    Value<int?>? ctxTemp,
    Value<bool?>? ctxDark,
    Value<Place?>? ctxPlace,
    Value<AudioOutput?>? ctxOutput,
    Value<int>? rowid,
  }) {
    return PlayEventsCompanion(
      id: id ?? this.id,
      trackId: trackId ?? this.trackId,
      startedAt: startedAt ?? this.startedAt,
      endedAt: endedAt ?? this.endedAt,
      playedMs: playedMs ?? this.playedMs,
      durationMs: durationMs ?? this.durationMs,
      exitPositionMs: exitPositionMs ?? this.exitPositionMs,
      endReason: endReason ?? this.endReason,
      source: source ?? this.source,
      speed: speed ?? this.speed,
      counted: counted ?? this.counted,
      quickSkip: quickSkip ?? this.quickSkip,
      ctxDaypart: ctxDaypart ?? this.ctxDaypart,
      ctxHour: ctxHour ?? this.ctxHour,
      ctxDaytype: ctxDaytype ?? this.ctxDaytype,
      ctxSeason: ctxSeason ?? this.ctxSeason,
      ctxDoy: ctxDoy ?? this.ctxDoy,
      ctxWeather: ctxWeather ?? this.ctxWeather,
      ctxTemp: ctxTemp ?? this.ctxTemp,
      ctxDark: ctxDark ?? this.ctxDark,
      ctxPlace: ctxPlace ?? this.ctxPlace,
      ctxOutput: ctxOutput ?? this.ctxOutput,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (trackId.present) {
      map['track_id'] = Variable<int>(trackId.value);
    }
    if (startedAt.present) {
      map['started_at'] = Variable<int>(startedAt.value);
    }
    if (endedAt.present) {
      map['ended_at'] = Variable<int>(endedAt.value);
    }
    if (playedMs.present) {
      map['played_ms'] = Variable<int>(playedMs.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (exitPositionMs.present) {
      map['exit_position_ms'] = Variable<int>(exitPositionMs.value);
    }
    if (endReason.present) {
      map['end_reason'] = Variable<String>(PlayEvents.$converterendReason.toSql(endReason.value));
    }
    if (source.present) {
      map['source'] = Variable<String>(PlayEvents.$convertersource.toSql(source.value));
    }
    if (speed.present) {
      map['speed'] = Variable<double>(speed.value);
    }
    if (counted.present) {
      map['counted'] = Variable<bool>(counted.value);
    }
    if (quickSkip.present) {
      map['quick_skip'] = Variable<bool>(quickSkip.value);
    }
    if (ctxDaypart.present) {
      map['ctx_daypart'] = Variable<String>(PlayEvents.$converterctxDaypartn.toSql(ctxDaypart.value));
    }
    if (ctxHour.present) {
      map['ctx_hour'] = Variable<int>(ctxHour.value);
    }
    if (ctxDaytype.present) {
      map['ctx_daytype'] = Variable<String>(PlayEvents.$converterctxDaytypen.toSql(ctxDaytype.value));
    }
    if (ctxSeason.present) {
      map['ctx_season'] = Variable<String>(PlayEvents.$converterctxSeasonn.toSql(ctxSeason.value));
    }
    if (ctxDoy.present) {
      map['ctx_doy'] = Variable<int>(ctxDoy.value);
    }
    if (ctxWeather.present) {
      map['ctx_weather'] = Variable<String>(PlayEvents.$converterctxWeathern.toSql(ctxWeather.value));
    }
    if (ctxTemp.present) {
      map['ctx_temp'] = Variable<int>(ctxTemp.value);
    }
    if (ctxDark.present) {
      map['ctx_dark'] = Variable<bool>(ctxDark.value);
    }
    if (ctxPlace.present) {
      map['ctx_place'] = Variable<String>(PlayEvents.$converterctxPlacen.toSql(ctxPlace.value));
    }
    if (ctxOutput.present) {
      map['ctx_output'] = Variable<String>(PlayEvents.$converterctxOutputn.toSql(ctxOutput.value));
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PlayEventsCompanion(')
          ..write('id: $id, ')
          ..write('trackId: $trackId, ')
          ..write('startedAt: $startedAt, ')
          ..write('endedAt: $endedAt, ')
          ..write('playedMs: $playedMs, ')
          ..write('durationMs: $durationMs, ')
          ..write('exitPositionMs: $exitPositionMs, ')
          ..write('endReason: $endReason, ')
          ..write('source: $source, ')
          ..write('speed: $speed, ')
          ..write('counted: $counted, ')
          ..write('quickSkip: $quickSkip, ')
          ..write('ctxDaypart: $ctxDaypart, ')
          ..write('ctxHour: $ctxHour, ')
          ..write('ctxDaytype: $ctxDaytype, ')
          ..write('ctxSeason: $ctxSeason, ')
          ..write('ctxDoy: $ctxDoy, ')
          ..write('ctxWeather: $ctxWeather, ')
          ..write('ctxTemp: $ctxTemp, ')
          ..write('ctxDark: $ctxDark, ')
          ..write('ctxPlace: $ctxPlace, ')
          ..write('ctxOutput: $ctxOutput, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class TrackStats extends Table with TableInfo<TrackStats, TrackStatsRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  TrackStats(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _trackIdMeta = const VerificationMeta('trackId');
  late final GeneratedColumn<int> trackId = GeneratedColumn<int>(
    'track_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL PRIMARY KEY REFERENCES track(id)ON DELETE CASCADE',
  );
  static const VerificationMeta _playsMeta = const VerificationMeta('plays');
  late final GeneratedColumn<int> plays = GeneratedColumn<int>(
    'plays',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _quickSkipsMeta = const VerificationMeta('quickSkips');
  late final GeneratedColumn<int> quickSkips = GeneratedColumn<int>(
    'quick_skips',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _totalMsMeta = const VerificationMeta('totalMs');
  late final GeneratedColumn<int> totalMs = GeneratedColumn<int>(
    'total_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _firstPlayedMeta = const VerificationMeta('firstPlayed');
  late final GeneratedColumn<int> firstPlayed = GeneratedColumn<int>(
    'first_played',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _lastPlayedMeta = const VerificationMeta('lastPlayed');
  late final GeneratedColumn<int> lastPlayed = GeneratedColumn<int>(
    'last_played',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  late final GeneratedColumnWithTypeConverter<Rating, int> rating = GeneratedColumn<int>(
    'rating',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0',
    defaultValue: const CustomExpression('0'),
  ).withConverter<Rating>(TrackStats.$converterrating);
  @override
  List<GeneratedColumn> get $columns => [trackId, plays, quickSkips, totalMs, firstPlayed, lastPlayed, rating];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'track_stats';
  @override
  VerificationContext validateIntegrity(Insertable<TrackStatsRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('track_id')) {
      context.handle(_trackIdMeta, trackId.isAcceptableOrUnknown(data['track_id']!, _trackIdMeta));
    }
    if (data.containsKey('plays')) {
      context.handle(_playsMeta, plays.isAcceptableOrUnknown(data['plays']!, _playsMeta));
    }
    if (data.containsKey('quick_skips')) {
      context.handle(_quickSkipsMeta, quickSkips.isAcceptableOrUnknown(data['quick_skips']!, _quickSkipsMeta));
    }
    if (data.containsKey('total_ms')) {
      context.handle(_totalMsMeta, totalMs.isAcceptableOrUnknown(data['total_ms']!, _totalMsMeta));
    }
    if (data.containsKey('first_played')) {
      context.handle(_firstPlayedMeta, firstPlayed.isAcceptableOrUnknown(data['first_played']!, _firstPlayedMeta));
    }
    if (data.containsKey('last_played')) {
      context.handle(_lastPlayedMeta, lastPlayed.isAcceptableOrUnknown(data['last_played']!, _lastPlayedMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {trackId};
  @override
  TrackStatsRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TrackStatsRow(
      trackId: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}track_id'])!,
      plays: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}plays'])!,
      quickSkips: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}quick_skips'])!,
      totalMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}total_ms'])!,
      firstPlayed: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}first_played']),
      lastPlayed: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}last_played']),
      rating: TrackStats.$converterrating.fromSql(
        attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}rating'])!,
      ),
    );
  }

  @override
  TrackStats createAlias(String alias) {
    return TrackStats(attachedDatabase, alias);
  }

  static TypeConverter<Rating, int> $converterrating = const RatingConverter();
  @override
  bool get dontWriteConstraints => true;
}

class TrackStatsRow extends DataClass implements Insertable<TrackStatsRow> {
  final int trackId;
  final int plays;
  final int quickSkips;
  final int totalMs;
  final int? firstPlayed;
  final int? lastPlayed;
  final Rating rating;
  const TrackStatsRow({
    required this.trackId,
    required this.plays,
    required this.quickSkips,
    required this.totalMs,
    this.firstPlayed,
    this.lastPlayed,
    required this.rating,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['track_id'] = Variable<int>(trackId);
    map['plays'] = Variable<int>(plays);
    map['quick_skips'] = Variable<int>(quickSkips);
    map['total_ms'] = Variable<int>(totalMs);
    if (!nullToAbsent || firstPlayed != null) {
      map['first_played'] = Variable<int>(firstPlayed);
    }
    if (!nullToAbsent || lastPlayed != null) {
      map['last_played'] = Variable<int>(lastPlayed);
    }
    {
      map['rating'] = Variable<int>(TrackStats.$converterrating.toSql(rating));
    }
    return map;
  }

  TrackStatsCompanion toCompanion(bool nullToAbsent) {
    return TrackStatsCompanion(
      trackId: Value(trackId),
      plays: Value(plays),
      quickSkips: Value(quickSkips),
      totalMs: Value(totalMs),
      firstPlayed: firstPlayed == null && nullToAbsent ? const Value.absent() : Value(firstPlayed),
      lastPlayed: lastPlayed == null && nullToAbsent ? const Value.absent() : Value(lastPlayed),
      rating: Value(rating),
    );
  }

  factory TrackStatsRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TrackStatsRow(
      trackId: serializer.fromJson<int>(json['track_id']),
      plays: serializer.fromJson<int>(json['plays']),
      quickSkips: serializer.fromJson<int>(json['quick_skips']),
      totalMs: serializer.fromJson<int>(json['total_ms']),
      firstPlayed: serializer.fromJson<int?>(json['first_played']),
      lastPlayed: serializer.fromJson<int?>(json['last_played']),
      rating: serializer.fromJson<Rating>(json['rating']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'track_id': serializer.toJson<int>(trackId),
      'plays': serializer.toJson<int>(plays),
      'quick_skips': serializer.toJson<int>(quickSkips),
      'total_ms': serializer.toJson<int>(totalMs),
      'first_played': serializer.toJson<int?>(firstPlayed),
      'last_played': serializer.toJson<int?>(lastPlayed),
      'rating': serializer.toJson<Rating>(rating),
    };
  }

  TrackStatsRow copyWith({
    int? trackId,
    int? plays,
    int? quickSkips,
    int? totalMs,
    Value<int?> firstPlayed = const Value.absent(),
    Value<int?> lastPlayed = const Value.absent(),
    Rating? rating,
  }) => TrackStatsRow(
    trackId: trackId ?? this.trackId,
    plays: plays ?? this.plays,
    quickSkips: quickSkips ?? this.quickSkips,
    totalMs: totalMs ?? this.totalMs,
    firstPlayed: firstPlayed.present ? firstPlayed.value : this.firstPlayed,
    lastPlayed: lastPlayed.present ? lastPlayed.value : this.lastPlayed,
    rating: rating ?? this.rating,
  );
  TrackStatsRow copyWithCompanion(TrackStatsCompanion data) {
    return TrackStatsRow(
      trackId: data.trackId.present ? data.trackId.value : this.trackId,
      plays: data.plays.present ? data.plays.value : this.plays,
      quickSkips: data.quickSkips.present ? data.quickSkips.value : this.quickSkips,
      totalMs: data.totalMs.present ? data.totalMs.value : this.totalMs,
      firstPlayed: data.firstPlayed.present ? data.firstPlayed.value : this.firstPlayed,
      lastPlayed: data.lastPlayed.present ? data.lastPlayed.value : this.lastPlayed,
      rating: data.rating.present ? data.rating.value : this.rating,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TrackStatsRow(')
          ..write('trackId: $trackId, ')
          ..write('plays: $plays, ')
          ..write('quickSkips: $quickSkips, ')
          ..write('totalMs: $totalMs, ')
          ..write('firstPlayed: $firstPlayed, ')
          ..write('lastPlayed: $lastPlayed, ')
          ..write('rating: $rating')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(trackId, plays, quickSkips, totalMs, firstPlayed, lastPlayed, rating);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TrackStatsRow &&
          other.trackId == this.trackId &&
          other.plays == this.plays &&
          other.quickSkips == this.quickSkips &&
          other.totalMs == this.totalMs &&
          other.firstPlayed == this.firstPlayed &&
          other.lastPlayed == this.lastPlayed &&
          other.rating == this.rating);
}

class TrackStatsCompanion extends UpdateCompanion<TrackStatsRow> {
  final Value<int> trackId;
  final Value<int> plays;
  final Value<int> quickSkips;
  final Value<int> totalMs;
  final Value<int?> firstPlayed;
  final Value<int?> lastPlayed;
  final Value<Rating> rating;
  const TrackStatsCompanion({
    this.trackId = const Value.absent(),
    this.plays = const Value.absent(),
    this.quickSkips = const Value.absent(),
    this.totalMs = const Value.absent(),
    this.firstPlayed = const Value.absent(),
    this.lastPlayed = const Value.absent(),
    this.rating = const Value.absent(),
  });
  TrackStatsCompanion.insert({
    this.trackId = const Value.absent(),
    this.plays = const Value.absent(),
    this.quickSkips = const Value.absent(),
    this.totalMs = const Value.absent(),
    this.firstPlayed = const Value.absent(),
    this.lastPlayed = const Value.absent(),
    this.rating = const Value.absent(),
  });
  static Insertable<TrackStatsRow> custom({
    Expression<int>? trackId,
    Expression<int>? plays,
    Expression<int>? quickSkips,
    Expression<int>? totalMs,
    Expression<int>? firstPlayed,
    Expression<int>? lastPlayed,
    Expression<int>? rating,
  }) {
    return RawValuesInsertable({
      if (trackId != null) 'track_id': trackId,
      if (plays != null) 'plays': plays,
      if (quickSkips != null) 'quick_skips': quickSkips,
      if (totalMs != null) 'total_ms': totalMs,
      if (firstPlayed != null) 'first_played': firstPlayed,
      if (lastPlayed != null) 'last_played': lastPlayed,
      if (rating != null) 'rating': rating,
    });
  }

  TrackStatsCompanion copyWith({
    Value<int>? trackId,
    Value<int>? plays,
    Value<int>? quickSkips,
    Value<int>? totalMs,
    Value<int?>? firstPlayed,
    Value<int?>? lastPlayed,
    Value<Rating>? rating,
  }) {
    return TrackStatsCompanion(
      trackId: trackId ?? this.trackId,
      plays: plays ?? this.plays,
      quickSkips: quickSkips ?? this.quickSkips,
      totalMs: totalMs ?? this.totalMs,
      firstPlayed: firstPlayed ?? this.firstPlayed,
      lastPlayed: lastPlayed ?? this.lastPlayed,
      rating: rating ?? this.rating,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (trackId.present) {
      map['track_id'] = Variable<int>(trackId.value);
    }
    if (plays.present) {
      map['plays'] = Variable<int>(plays.value);
    }
    if (quickSkips.present) {
      map['quick_skips'] = Variable<int>(quickSkips.value);
    }
    if (totalMs.present) {
      map['total_ms'] = Variable<int>(totalMs.value);
    }
    if (firstPlayed.present) {
      map['first_played'] = Variable<int>(firstPlayed.value);
    }
    if (lastPlayed.present) {
      map['last_played'] = Variable<int>(lastPlayed.value);
    }
    if (rating.present) {
      map['rating'] = Variable<int>(TrackStats.$converterrating.toSql(rating.value));
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TrackStatsCompanion(')
          ..write('trackId: $trackId, ')
          ..write('plays: $plays, ')
          ..write('quickSkips: $quickSkips, ')
          ..write('totalMs: $totalMs, ')
          ..write('firstPlayed: $firstPlayed, ')
          ..write('lastPlayed: $lastPlayed, ')
          ..write('rating: $rating')
          ..write(')'))
        .toString();
  }
}

class Playlists extends Table with TableInfo<Playlists, PlaylistRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Playlists(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL PRIMARY KEY AUTOINCREMENT',
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _coverMeta = const VerificationMeta('cover');
  late final GeneratedColumn<String> cover = GeneratedColumn<String>(
    'cover',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _isAutoMeta = const VerificationMeta('isAuto');
  late final GeneratedColumn<bool> isAuto = GeneratedColumn<bool>(
    'is_auto',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT FALSE',
    defaultValue: const CustomExpression('FALSE'),
  );
  static const VerificationMeta _ruleMeta = const VerificationMeta('rule');
  late final GeneratedColumn<String> rule = GeneratedColumn<String>(
    'rule',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta('createdAt');
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta('updatedAt');
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, cover, isAuto, rule, createdAt, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'playlist';
  @override
  VerificationContext validateIntegrity(Insertable<PlaylistRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(_nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('cover')) {
      context.handle(_coverMeta, cover.isAcceptableOrUnknown(data['cover']!, _coverMeta));
    }
    if (data.containsKey('is_auto')) {
      context.handle(_isAutoMeta, isAuto.isAcceptableOrUnknown(data['is_auto']!, _isAutoMeta));
    }
    if (data.containsKey('rule')) {
      context.handle(_ruleMeta, rule.isAcceptableOrUnknown(data['rule']!, _ruleMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta, createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta, updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PlaylistRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PlaylistRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      cover: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}cover']),
      isAuto: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}is_auto'])!,
      rule: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}rule']),
      createdAt: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  Playlists createAlias(String alias) {
    return Playlists(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
}

class PlaylistRow extends DataClass implements Insertable<PlaylistRow> {
  final int id;
  final String name;
  final String? cover;
  final bool isAuto;
  final String? rule;
  final int createdAt;
  final int updatedAt;
  const PlaylistRow({
    required this.id,
    required this.name,
    this.cover,
    required this.isAuto,
    this.rule,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || cover != null) {
      map['cover'] = Variable<String>(cover);
    }
    map['is_auto'] = Variable<bool>(isAuto);
    if (!nullToAbsent || rule != null) {
      map['rule'] = Variable<String>(rule);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  PlaylistsCompanion toCompanion(bool nullToAbsent) {
    return PlaylistsCompanion(
      id: Value(id),
      name: Value(name),
      cover: cover == null && nullToAbsent ? const Value.absent() : Value(cover),
      isAuto: Value(isAuto),
      rule: rule == null && nullToAbsent ? const Value.absent() : Value(rule),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory PlaylistRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PlaylistRow(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      cover: serializer.fromJson<String?>(json['cover']),
      isAuto: serializer.fromJson<bool>(json['is_auto']),
      rule: serializer.fromJson<String?>(json['rule']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'cover': serializer.toJson<String?>(cover),
      'is_auto': serializer.toJson<bool>(isAuto),
      'rule': serializer.toJson<String?>(rule),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
    };
  }

  PlaylistRow copyWith({
    int? id,
    String? name,
    Value<String?> cover = const Value.absent(),
    bool? isAuto,
    Value<String?> rule = const Value.absent(),
    int? createdAt,
    int? updatedAt,
  }) => PlaylistRow(
    id: id ?? this.id,
    name: name ?? this.name,
    cover: cover.present ? cover.value : this.cover,
    isAuto: isAuto ?? this.isAuto,
    rule: rule.present ? rule.value : this.rule,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  PlaylistRow copyWithCompanion(PlaylistsCompanion data) {
    return PlaylistRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      cover: data.cover.present ? data.cover.value : this.cover,
      isAuto: data.isAuto.present ? data.isAuto.value : this.isAuto,
      rule: data.rule.present ? data.rule.value : this.rule,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PlaylistRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('cover: $cover, ')
          ..write('isAuto: $isAuto, ')
          ..write('rule: $rule, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, cover, isAuto, rule, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlaylistRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.cover == this.cover &&
          other.isAuto == this.isAuto &&
          other.rule == this.rule &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class PlaylistsCompanion extends UpdateCompanion<PlaylistRow> {
  final Value<int> id;
  final Value<String> name;
  final Value<String?> cover;
  final Value<bool> isAuto;
  final Value<String?> rule;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  const PlaylistsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.cover = const Value.absent(),
    this.isAuto = const Value.absent(),
    this.rule = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  PlaylistsCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    this.cover = const Value.absent(),
    this.isAuto = const Value.absent(),
    this.rule = const Value.absent(),
    required int createdAt,
    required int updatedAt,
  }) : name = Value(name),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<PlaylistRow> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<String>? cover,
    Expression<bool>? isAuto,
    Expression<String>? rule,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (cover != null) 'cover': cover,
      if (isAuto != null) 'is_auto': isAuto,
      if (rule != null) 'rule': rule,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  PlaylistsCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<String?>? cover,
    Value<bool>? isAuto,
    Value<String?>? rule,
    Value<int>? createdAt,
    Value<int>? updatedAt,
  }) {
    return PlaylistsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      cover: cover ?? this.cover,
      isAuto: isAuto ?? this.isAuto,
      rule: rule ?? this.rule,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (cover.present) {
      map['cover'] = Variable<String>(cover.value);
    }
    if (isAuto.present) {
      map['is_auto'] = Variable<bool>(isAuto.value);
    }
    if (rule.present) {
      map['rule'] = Variable<String>(rule.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PlaylistsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('cover: $cover, ')
          ..write('isAuto: $isAuto, ')
          ..write('rule: $rule, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class PlaylistItems extends Table with TableInfo<PlaylistItems, PlaylistItemRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  PlaylistItems(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL PRIMARY KEY AUTOINCREMENT',
  );
  static const VerificationMeta _playlistIdMeta = const VerificationMeta('playlistId');
  late final GeneratedColumn<int> playlistId = GeneratedColumn<int>(
    'playlist_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL REFERENCES playlist(id)ON DELETE CASCADE',
  );
  static const VerificationMeta _trackIdMeta = const VerificationMeta('trackId');
  late final GeneratedColumn<int> trackId = GeneratedColumn<int>(
    'track_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL REFERENCES track(id)ON DELETE CASCADE',
  );
  static const VerificationMeta _posMeta = const VerificationMeta('pos');
  late final GeneratedColumn<String> pos = GeneratedColumn<String>(
    'pos',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [id, playlistId, trackId, pos];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'playlist_item';
  @override
  VerificationContext validateIntegrity(Insertable<PlaylistItemRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('playlist_id')) {
      context.handle(_playlistIdMeta, playlistId.isAcceptableOrUnknown(data['playlist_id']!, _playlistIdMeta));
    } else if (isInserting) {
      context.missing(_playlistIdMeta);
    }
    if (data.containsKey('track_id')) {
      context.handle(_trackIdMeta, trackId.isAcceptableOrUnknown(data['track_id']!, _trackIdMeta));
    } else if (isInserting) {
      context.missing(_trackIdMeta);
    }
    if (data.containsKey('pos')) {
      context.handle(_posMeta, pos.isAcceptableOrUnknown(data['pos']!, _posMeta));
    } else if (isInserting) {
      context.missing(_posMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PlaylistItemRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PlaylistItemRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      playlistId: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}playlist_id'])!,
      trackId: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}track_id'])!,
      pos: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}pos'])!,
    );
  }

  @override
  PlaylistItems createAlias(String alias) {
    return PlaylistItems(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
}

class PlaylistItemRow extends DataClass implements Insertable<PlaylistItemRow> {
  final int id;
  final int playlistId;
  final int trackId;
  final String pos;
  const PlaylistItemRow({required this.id, required this.playlistId, required this.trackId, required this.pos});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['playlist_id'] = Variable<int>(playlistId);
    map['track_id'] = Variable<int>(trackId);
    map['pos'] = Variable<String>(pos);
    return map;
  }

  PlaylistItemsCompanion toCompanion(bool nullToAbsent) {
    return PlaylistItemsCompanion(
      id: Value(id),
      playlistId: Value(playlistId),
      trackId: Value(trackId),
      pos: Value(pos),
    );
  }

  factory PlaylistItemRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PlaylistItemRow(
      id: serializer.fromJson<int>(json['id']),
      playlistId: serializer.fromJson<int>(json['playlist_id']),
      trackId: serializer.fromJson<int>(json['track_id']),
      pos: serializer.fromJson<String>(json['pos']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'playlist_id': serializer.toJson<int>(playlistId),
      'track_id': serializer.toJson<int>(trackId),
      'pos': serializer.toJson<String>(pos),
    };
  }

  PlaylistItemRow copyWith({int? id, int? playlistId, int? trackId, String? pos}) => PlaylistItemRow(
    id: id ?? this.id,
    playlistId: playlistId ?? this.playlistId,
    trackId: trackId ?? this.trackId,
    pos: pos ?? this.pos,
  );
  PlaylistItemRow copyWithCompanion(PlaylistItemsCompanion data) {
    return PlaylistItemRow(
      id: data.id.present ? data.id.value : this.id,
      playlistId: data.playlistId.present ? data.playlistId.value : this.playlistId,
      trackId: data.trackId.present ? data.trackId.value : this.trackId,
      pos: data.pos.present ? data.pos.value : this.pos,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PlaylistItemRow(')
          ..write('id: $id, ')
          ..write('playlistId: $playlistId, ')
          ..write('trackId: $trackId, ')
          ..write('pos: $pos')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, playlistId, trackId, pos);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlaylistItemRow &&
          other.id == this.id &&
          other.playlistId == this.playlistId &&
          other.trackId == this.trackId &&
          other.pos == this.pos);
}

class PlaylistItemsCompanion extends UpdateCompanion<PlaylistItemRow> {
  final Value<int> id;
  final Value<int> playlistId;
  final Value<int> trackId;
  final Value<String> pos;
  const PlaylistItemsCompanion({
    this.id = const Value.absent(),
    this.playlistId = const Value.absent(),
    this.trackId = const Value.absent(),
    this.pos = const Value.absent(),
  });
  PlaylistItemsCompanion.insert({
    this.id = const Value.absent(),
    required int playlistId,
    required int trackId,
    required String pos,
  }) : playlistId = Value(playlistId),
       trackId = Value(trackId),
       pos = Value(pos);
  static Insertable<PlaylistItemRow> custom({
    Expression<int>? id,
    Expression<int>? playlistId,
    Expression<int>? trackId,
    Expression<String>? pos,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (playlistId != null) 'playlist_id': playlistId,
      if (trackId != null) 'track_id': trackId,
      if (pos != null) 'pos': pos,
    });
  }

  PlaylistItemsCompanion copyWith({Value<int>? id, Value<int>? playlistId, Value<int>? trackId, Value<String>? pos}) {
    return PlaylistItemsCompanion(
      id: id ?? this.id,
      playlistId: playlistId ?? this.playlistId,
      trackId: trackId ?? this.trackId,
      pos: pos ?? this.pos,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (playlistId.present) {
      map['playlist_id'] = Variable<int>(playlistId.value);
    }
    if (trackId.present) {
      map['track_id'] = Variable<int>(trackId.value);
    }
    if (pos.present) {
      map['pos'] = Variable<String>(pos.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PlaylistItemsCompanion(')
          ..write('id: $id, ')
          ..write('playlistId: $playlistId, ')
          ..write('trackId: $trackId, ')
          ..write('pos: $pos')
          ..write(')'))
        .toString();
  }
}

class Books extends Table with TableInfo<Books, BookRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Books(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL PRIMARY KEY AUTOINCREMENT',
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _authorMeta = const VerificationMeta('author');
  late final GeneratedColumn<String> author = GeneratedColumn<String>(
    'author',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'\'',
    defaultValue: const CustomExpression('\'\''),
  );
  static const VerificationMeta _folderIdMeta = const VerificationMeta('folderId');
  late final GeneratedColumn<int> folderId = GeneratedColumn<int>(
    'folder_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'REFERENCES folder(id)ON DELETE SET NULL',
  );
  static const VerificationMeta _coverMeta = const VerificationMeta('cover');
  late final GeneratedColumn<String> cover = GeneratedColumn<String>(
    'cover',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _totalMsMeta = const VerificationMeta('totalMs');
  late final GeneratedColumn<int> totalMs = GeneratedColumn<int>(
    'total_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _speedMeta = const VerificationMeta('speed');
  late final GeneratedColumn<double> speed = GeneratedColumn<double>(
    'speed',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1.0',
    defaultValue: const CustomExpression('1.0'),
  );
  late final GeneratedColumnWithTypeConverter<BookStatus, String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'notStarted\'',
    defaultValue: const CustomExpression('\'notStarted\''),
  ).withConverter<BookStatus>(Books.$converterstatus);
  static const VerificationMeta _positionMsMeta = const VerificationMeta('positionMs');
  late final GeneratedColumn<int> positionMs = GeneratedColumn<int>(
    'position_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _chapterIdxMeta = const VerificationMeta('chapterIdx');
  late final GeneratedColumn<int> chapterIdx = GeneratedColumn<int>(
    'chapter_idx',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta('updatedAt');
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    author,
    folderId,
    cover,
    totalMs,
    speed,
    status,
    positionMs,
    chapterIdx,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'book';
  @override
  VerificationContext validateIntegrity(Insertable<BookRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('title')) {
      context.handle(_titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('author')) {
      context.handle(_authorMeta, author.isAcceptableOrUnknown(data['author']!, _authorMeta));
    }
    if (data.containsKey('folder_id')) {
      context.handle(_folderIdMeta, folderId.isAcceptableOrUnknown(data['folder_id']!, _folderIdMeta));
    }
    if (data.containsKey('cover')) {
      context.handle(_coverMeta, cover.isAcceptableOrUnknown(data['cover']!, _coverMeta));
    }
    if (data.containsKey('total_ms')) {
      context.handle(_totalMsMeta, totalMs.isAcceptableOrUnknown(data['total_ms']!, _totalMsMeta));
    } else if (isInserting) {
      context.missing(_totalMsMeta);
    }
    if (data.containsKey('speed')) {
      context.handle(_speedMeta, speed.isAcceptableOrUnknown(data['speed']!, _speedMeta));
    }
    if (data.containsKey('position_ms')) {
      context.handle(_positionMsMeta, positionMs.isAcceptableOrUnknown(data['position_ms']!, _positionMsMeta));
    }
    if (data.containsKey('chapter_idx')) {
      context.handle(_chapterIdxMeta, chapterIdx.isAcceptableOrUnknown(data['chapter_idx']!, _chapterIdxMeta));
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta, updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  BookRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BookRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      title: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      author: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}author'])!,
      folderId: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}folder_id']),
      cover: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}cover']),
      totalMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}total_ms'])!,
      speed: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}speed'])!,
      status: Books.$converterstatus.fromSql(
        attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}status'])!,
      ),
      positionMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}position_ms'])!,
      chapterIdx: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}chapter_idx'])!,
      updatedAt: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  Books createAlias(String alias) {
    return Books(attachedDatabase, alias);
  }

  static JsonTypeConverter2<BookStatus, String, String> $converterstatus = const EnumNameConverter<BookStatus>(
    BookStatus.values,
  );
  @override
  bool get dontWriteConstraints => true;
}

class BookRow extends DataClass implements Insertable<BookRow> {
  final int id;
  final String title;
  final String author;
  final int? folderId;
  final String? cover;
  final int totalMs;
  final double speed;
  final BookStatus status;
  final int positionMs;
  final int chapterIdx;
  final int updatedAt;
  const BookRow({
    required this.id,
    required this.title,
    required this.author,
    this.folderId,
    this.cover,
    required this.totalMs,
    required this.speed,
    required this.status,
    required this.positionMs,
    required this.chapterIdx,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['title'] = Variable<String>(title);
    map['author'] = Variable<String>(author);
    if (!nullToAbsent || folderId != null) {
      map['folder_id'] = Variable<int>(folderId);
    }
    if (!nullToAbsent || cover != null) {
      map['cover'] = Variable<String>(cover);
    }
    map['total_ms'] = Variable<int>(totalMs);
    map['speed'] = Variable<double>(speed);
    {
      map['status'] = Variable<String>(Books.$converterstatus.toSql(status));
    }
    map['position_ms'] = Variable<int>(positionMs);
    map['chapter_idx'] = Variable<int>(chapterIdx);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  BooksCompanion toCompanion(bool nullToAbsent) {
    return BooksCompanion(
      id: Value(id),
      title: Value(title),
      author: Value(author),
      folderId: folderId == null && nullToAbsent ? const Value.absent() : Value(folderId),
      cover: cover == null && nullToAbsent ? const Value.absent() : Value(cover),
      totalMs: Value(totalMs),
      speed: Value(speed),
      status: Value(status),
      positionMs: Value(positionMs),
      chapterIdx: Value(chapterIdx),
      updatedAt: Value(updatedAt),
    );
  }

  factory BookRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BookRow(
      id: serializer.fromJson<int>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      author: serializer.fromJson<String>(json['author']),
      folderId: serializer.fromJson<int?>(json['folder_id']),
      cover: serializer.fromJson<String?>(json['cover']),
      totalMs: serializer.fromJson<int>(json['total_ms']),
      speed: serializer.fromJson<double>(json['speed']),
      status: Books.$converterstatus.fromJson(serializer.fromJson<String>(json['status'])),
      positionMs: serializer.fromJson<int>(json['position_ms']),
      chapterIdx: serializer.fromJson<int>(json['chapter_idx']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'title': serializer.toJson<String>(title),
      'author': serializer.toJson<String>(author),
      'folder_id': serializer.toJson<int?>(folderId),
      'cover': serializer.toJson<String?>(cover),
      'total_ms': serializer.toJson<int>(totalMs),
      'speed': serializer.toJson<double>(speed),
      'status': serializer.toJson<String>(Books.$converterstatus.toJson(status)),
      'position_ms': serializer.toJson<int>(positionMs),
      'chapter_idx': serializer.toJson<int>(chapterIdx),
      'updated_at': serializer.toJson<int>(updatedAt),
    };
  }

  BookRow copyWith({
    int? id,
    String? title,
    String? author,
    Value<int?> folderId = const Value.absent(),
    Value<String?> cover = const Value.absent(),
    int? totalMs,
    double? speed,
    BookStatus? status,
    int? positionMs,
    int? chapterIdx,
    int? updatedAt,
  }) => BookRow(
    id: id ?? this.id,
    title: title ?? this.title,
    author: author ?? this.author,
    folderId: folderId.present ? folderId.value : this.folderId,
    cover: cover.present ? cover.value : this.cover,
    totalMs: totalMs ?? this.totalMs,
    speed: speed ?? this.speed,
    status: status ?? this.status,
    positionMs: positionMs ?? this.positionMs,
    chapterIdx: chapterIdx ?? this.chapterIdx,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  BookRow copyWithCompanion(BooksCompanion data) {
    return BookRow(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      author: data.author.present ? data.author.value : this.author,
      folderId: data.folderId.present ? data.folderId.value : this.folderId,
      cover: data.cover.present ? data.cover.value : this.cover,
      totalMs: data.totalMs.present ? data.totalMs.value : this.totalMs,
      speed: data.speed.present ? data.speed.value : this.speed,
      status: data.status.present ? data.status.value : this.status,
      positionMs: data.positionMs.present ? data.positionMs.value : this.positionMs,
      chapterIdx: data.chapterIdx.present ? data.chapterIdx.value : this.chapterIdx,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BookRow(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('author: $author, ')
          ..write('folderId: $folderId, ')
          ..write('cover: $cover, ')
          ..write('totalMs: $totalMs, ')
          ..write('speed: $speed, ')
          ..write('status: $status, ')
          ..write('positionMs: $positionMs, ')
          ..write('chapterIdx: $chapterIdx, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, title, author, folderId, cover, totalMs, speed, status, positionMs, chapterIdx, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BookRow &&
          other.id == this.id &&
          other.title == this.title &&
          other.author == this.author &&
          other.folderId == this.folderId &&
          other.cover == this.cover &&
          other.totalMs == this.totalMs &&
          other.speed == this.speed &&
          other.status == this.status &&
          other.positionMs == this.positionMs &&
          other.chapterIdx == this.chapterIdx &&
          other.updatedAt == this.updatedAt);
}

class BooksCompanion extends UpdateCompanion<BookRow> {
  final Value<int> id;
  final Value<String> title;
  final Value<String> author;
  final Value<int?> folderId;
  final Value<String?> cover;
  final Value<int> totalMs;
  final Value<double> speed;
  final Value<BookStatus> status;
  final Value<int> positionMs;
  final Value<int> chapterIdx;
  final Value<int> updatedAt;
  const BooksCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.author = const Value.absent(),
    this.folderId = const Value.absent(),
    this.cover = const Value.absent(),
    this.totalMs = const Value.absent(),
    this.speed = const Value.absent(),
    this.status = const Value.absent(),
    this.positionMs = const Value.absent(),
    this.chapterIdx = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  BooksCompanion.insert({
    this.id = const Value.absent(),
    required String title,
    this.author = const Value.absent(),
    this.folderId = const Value.absent(),
    this.cover = const Value.absent(),
    required int totalMs,
    this.speed = const Value.absent(),
    this.status = const Value.absent(),
    this.positionMs = const Value.absent(),
    this.chapterIdx = const Value.absent(),
    required int updatedAt,
  }) : title = Value(title),
       totalMs = Value(totalMs),
       updatedAt = Value(updatedAt);
  static Insertable<BookRow> custom({
    Expression<int>? id,
    Expression<String>? title,
    Expression<String>? author,
    Expression<int>? folderId,
    Expression<String>? cover,
    Expression<int>? totalMs,
    Expression<double>? speed,
    Expression<String>? status,
    Expression<int>? positionMs,
    Expression<int>? chapterIdx,
    Expression<int>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (author != null) 'author': author,
      if (folderId != null) 'folder_id': folderId,
      if (cover != null) 'cover': cover,
      if (totalMs != null) 'total_ms': totalMs,
      if (speed != null) 'speed': speed,
      if (status != null) 'status': status,
      if (positionMs != null) 'position_ms': positionMs,
      if (chapterIdx != null) 'chapter_idx': chapterIdx,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  BooksCompanion copyWith({
    Value<int>? id,
    Value<String>? title,
    Value<String>? author,
    Value<int?>? folderId,
    Value<String?>? cover,
    Value<int>? totalMs,
    Value<double>? speed,
    Value<BookStatus>? status,
    Value<int>? positionMs,
    Value<int>? chapterIdx,
    Value<int>? updatedAt,
  }) {
    return BooksCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      author: author ?? this.author,
      folderId: folderId ?? this.folderId,
      cover: cover ?? this.cover,
      totalMs: totalMs ?? this.totalMs,
      speed: speed ?? this.speed,
      status: status ?? this.status,
      positionMs: positionMs ?? this.positionMs,
      chapterIdx: chapterIdx ?? this.chapterIdx,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (author.present) {
      map['author'] = Variable<String>(author.value);
    }
    if (folderId.present) {
      map['folder_id'] = Variable<int>(folderId.value);
    }
    if (cover.present) {
      map['cover'] = Variable<String>(cover.value);
    }
    if (totalMs.present) {
      map['total_ms'] = Variable<int>(totalMs.value);
    }
    if (speed.present) {
      map['speed'] = Variable<double>(speed.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(Books.$converterstatus.toSql(status.value));
    }
    if (positionMs.present) {
      map['position_ms'] = Variable<int>(positionMs.value);
    }
    if (chapterIdx.present) {
      map['chapter_idx'] = Variable<int>(chapterIdx.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BooksCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('author: $author, ')
          ..write('folderId: $folderId, ')
          ..write('cover: $cover, ')
          ..write('totalMs: $totalMs, ')
          ..write('speed: $speed, ')
          ..write('status: $status, ')
          ..write('positionMs: $positionMs, ')
          ..write('chapterIdx: $chapterIdx, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class BookChapters extends Table with TableInfo<BookChapters, BookChapterRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  BookChapters(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  late final GeneratedColumn<int> bookId = GeneratedColumn<int>(
    'book_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL REFERENCES book(id)ON DELETE CASCADE',
  );
  static const VerificationMeta _idxMeta = const VerificationMeta('idx');
  late final GeneratedColumn<int> idx = GeneratedColumn<int>(
    'idx',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _trackIdMeta = const VerificationMeta('trackId');
  late final GeneratedColumn<int> trackId = GeneratedColumn<int>(
    'track_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'REFERENCES track(id)ON DELETE SET NULL',
  );
  static const VerificationMeta _startMsMeta = const VerificationMeta('startMs');
  late final GeneratedColumn<int> startMs = GeneratedColumn<int>(
    'start_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _endMsMeta = const VerificationMeta('endMs');
  late final GeneratedColumn<int> endMs = GeneratedColumn<int>(
    'end_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [bookId, idx, title, trackId, startMs, endMs];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'book_chapter';
  @override
  VerificationContext validateIntegrity(Insertable<BookChapterRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('book_id')) {
      context.handle(_bookIdMeta, bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta));
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('idx')) {
      context.handle(_idxMeta, idx.isAcceptableOrUnknown(data['idx']!, _idxMeta));
    } else if (isInserting) {
      context.missing(_idxMeta);
    }
    if (data.containsKey('title')) {
      context.handle(_titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('track_id')) {
      context.handle(_trackIdMeta, trackId.isAcceptableOrUnknown(data['track_id']!, _trackIdMeta));
    }
    if (data.containsKey('start_ms')) {
      context.handle(_startMsMeta, startMs.isAcceptableOrUnknown(data['start_ms']!, _startMsMeta));
    } else if (isInserting) {
      context.missing(_startMsMeta);
    }
    if (data.containsKey('end_ms')) {
      context.handle(_endMsMeta, endMs.isAcceptableOrUnknown(data['end_ms']!, _endMsMeta));
    } else if (isInserting) {
      context.missing(_endMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {bookId, idx};
  @override
  BookChapterRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BookChapterRow(
      bookId: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}book_id'])!,
      idx: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}idx'])!,
      title: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      trackId: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}track_id']),
      startMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}start_ms'])!,
      endMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}end_ms'])!,
    );
  }

  @override
  BookChapters createAlias(String alias) {
    return BookChapters(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const ['PRIMARY KEY(book_id, idx)'];
  @override
  bool get dontWriteConstraints => true;
}

class BookChapterRow extends DataClass implements Insertable<BookChapterRow> {
  final int bookId;
  final int idx;
  final String title;
  final int? trackId;
  final int startMs;
  final int endMs;
  const BookChapterRow({
    required this.bookId,
    required this.idx,
    required this.title,
    this.trackId,
    required this.startMs,
    required this.endMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['book_id'] = Variable<int>(bookId);
    map['idx'] = Variable<int>(idx);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || trackId != null) {
      map['track_id'] = Variable<int>(trackId);
    }
    map['start_ms'] = Variable<int>(startMs);
    map['end_ms'] = Variable<int>(endMs);
    return map;
  }

  BookChaptersCompanion toCompanion(bool nullToAbsent) {
    return BookChaptersCompanion(
      bookId: Value(bookId),
      idx: Value(idx),
      title: Value(title),
      trackId: trackId == null && nullToAbsent ? const Value.absent() : Value(trackId),
      startMs: Value(startMs),
      endMs: Value(endMs),
    );
  }

  factory BookChapterRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BookChapterRow(
      bookId: serializer.fromJson<int>(json['book_id']),
      idx: serializer.fromJson<int>(json['idx']),
      title: serializer.fromJson<String>(json['title']),
      trackId: serializer.fromJson<int?>(json['track_id']),
      startMs: serializer.fromJson<int>(json['start_ms']),
      endMs: serializer.fromJson<int>(json['end_ms']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'book_id': serializer.toJson<int>(bookId),
      'idx': serializer.toJson<int>(idx),
      'title': serializer.toJson<String>(title),
      'track_id': serializer.toJson<int?>(trackId),
      'start_ms': serializer.toJson<int>(startMs),
      'end_ms': serializer.toJson<int>(endMs),
    };
  }

  BookChapterRow copyWith({
    int? bookId,
    int? idx,
    String? title,
    Value<int?> trackId = const Value.absent(),
    int? startMs,
    int? endMs,
  }) => BookChapterRow(
    bookId: bookId ?? this.bookId,
    idx: idx ?? this.idx,
    title: title ?? this.title,
    trackId: trackId.present ? trackId.value : this.trackId,
    startMs: startMs ?? this.startMs,
    endMs: endMs ?? this.endMs,
  );
  BookChapterRow copyWithCompanion(BookChaptersCompanion data) {
    return BookChapterRow(
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      idx: data.idx.present ? data.idx.value : this.idx,
      title: data.title.present ? data.title.value : this.title,
      trackId: data.trackId.present ? data.trackId.value : this.trackId,
      startMs: data.startMs.present ? data.startMs.value : this.startMs,
      endMs: data.endMs.present ? data.endMs.value : this.endMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BookChapterRow(')
          ..write('bookId: $bookId, ')
          ..write('idx: $idx, ')
          ..write('title: $title, ')
          ..write('trackId: $trackId, ')
          ..write('startMs: $startMs, ')
          ..write('endMs: $endMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(bookId, idx, title, trackId, startMs, endMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BookChapterRow &&
          other.bookId == this.bookId &&
          other.idx == this.idx &&
          other.title == this.title &&
          other.trackId == this.trackId &&
          other.startMs == this.startMs &&
          other.endMs == this.endMs);
}

class BookChaptersCompanion extends UpdateCompanion<BookChapterRow> {
  final Value<int> bookId;
  final Value<int> idx;
  final Value<String> title;
  final Value<int?> trackId;
  final Value<int> startMs;
  final Value<int> endMs;
  final Value<int> rowid;
  const BookChaptersCompanion({
    this.bookId = const Value.absent(),
    this.idx = const Value.absent(),
    this.title = const Value.absent(),
    this.trackId = const Value.absent(),
    this.startMs = const Value.absent(),
    this.endMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BookChaptersCompanion.insert({
    required int bookId,
    required int idx,
    required String title,
    this.trackId = const Value.absent(),
    required int startMs,
    required int endMs,
    this.rowid = const Value.absent(),
  }) : bookId = Value(bookId),
       idx = Value(idx),
       title = Value(title),
       startMs = Value(startMs),
       endMs = Value(endMs);
  static Insertable<BookChapterRow> custom({
    Expression<int>? bookId,
    Expression<int>? idx,
    Expression<String>? title,
    Expression<int>? trackId,
    Expression<int>? startMs,
    Expression<int>? endMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (bookId != null) 'book_id': bookId,
      if (idx != null) 'idx': idx,
      if (title != null) 'title': title,
      if (trackId != null) 'track_id': trackId,
      if (startMs != null) 'start_ms': startMs,
      if (endMs != null) 'end_ms': endMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BookChaptersCompanion copyWith({
    Value<int>? bookId,
    Value<int>? idx,
    Value<String>? title,
    Value<int?>? trackId,
    Value<int>? startMs,
    Value<int>? endMs,
    Value<int>? rowid,
  }) {
    return BookChaptersCompanion(
      bookId: bookId ?? this.bookId,
      idx: idx ?? this.idx,
      title: title ?? this.title,
      trackId: trackId ?? this.trackId,
      startMs: startMs ?? this.startMs,
      endMs: endMs ?? this.endMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (bookId.present) {
      map['book_id'] = Variable<int>(bookId.value);
    }
    if (idx.present) {
      map['idx'] = Variable<int>(idx.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (trackId.present) {
      map['track_id'] = Variable<int>(trackId.value);
    }
    if (startMs.present) {
      map['start_ms'] = Variable<int>(startMs.value);
    }
    if (endMs.present) {
      map['end_ms'] = Variable<int>(endMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BookChaptersCompanion(')
          ..write('bookId: $bookId, ')
          ..write('idx: $idx, ')
          ..write('title: $title, ')
          ..write('trackId: $trackId, ')
          ..write('startMs: $startMs, ')
          ..write('endMs: $endMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Bookmarks extends Table with TableInfo<Bookmarks, BookmarkRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Bookmarks(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL PRIMARY KEY AUTOINCREMENT',
  );
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  late final GeneratedColumn<int> bookId = GeneratedColumn<int>(
    'book_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL REFERENCES book(id)ON DELETE CASCADE',
  );
  static const VerificationMeta _positionMsMeta = const VerificationMeta('positionMs');
  late final GeneratedColumn<int> positionMs = GeneratedColumn<int>(
    'position_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'\'',
    defaultValue: const CustomExpression('\'\''),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta('createdAt');
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [id, bookId, positionMs, note, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bookmark';
  @override
  VerificationContext validateIntegrity(Insertable<BookmarkRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('book_id')) {
      context.handle(_bookIdMeta, bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta));
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('position_ms')) {
      context.handle(_positionMsMeta, positionMs.isAcceptableOrUnknown(data['position_ms']!, _positionMsMeta));
    } else if (isInserting) {
      context.missing(_positionMsMeta);
    }
    if (data.containsKey('note')) {
      context.handle(_noteMeta, note.isAcceptableOrUnknown(data['note']!, _noteMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta, createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  BookmarkRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BookmarkRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      bookId: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}book_id'])!,
      positionMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}position_ms'])!,
      note: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}note'])!,
      createdAt: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}created_at'])!,
    );
  }

  @override
  Bookmarks createAlias(String alias) {
    return Bookmarks(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
}

class BookmarkRow extends DataClass implements Insertable<BookmarkRow> {
  final int id;
  final int bookId;
  final int positionMs;
  final String note;
  final int createdAt;
  const BookmarkRow({
    required this.id,
    required this.bookId,
    required this.positionMs,
    required this.note,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['book_id'] = Variable<int>(bookId);
    map['position_ms'] = Variable<int>(positionMs);
    map['note'] = Variable<String>(note);
    map['created_at'] = Variable<int>(createdAt);
    return map;
  }

  BookmarksCompanion toCompanion(bool nullToAbsent) {
    return BookmarksCompanion(
      id: Value(id),
      bookId: Value(bookId),
      positionMs: Value(positionMs),
      note: Value(note),
      createdAt: Value(createdAt),
    );
  }

  factory BookmarkRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BookmarkRow(
      id: serializer.fromJson<int>(json['id']),
      bookId: serializer.fromJson<int>(json['book_id']),
      positionMs: serializer.fromJson<int>(json['position_ms']),
      note: serializer.fromJson<String>(json['note']),
      createdAt: serializer.fromJson<int>(json['created_at']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'book_id': serializer.toJson<int>(bookId),
      'position_ms': serializer.toJson<int>(positionMs),
      'note': serializer.toJson<String>(note),
      'created_at': serializer.toJson<int>(createdAt),
    };
  }

  BookmarkRow copyWith({int? id, int? bookId, int? positionMs, String? note, int? createdAt}) => BookmarkRow(
    id: id ?? this.id,
    bookId: bookId ?? this.bookId,
    positionMs: positionMs ?? this.positionMs,
    note: note ?? this.note,
    createdAt: createdAt ?? this.createdAt,
  );
  BookmarkRow copyWithCompanion(BookmarksCompanion data) {
    return BookmarkRow(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      positionMs: data.positionMs.present ? data.positionMs.value : this.positionMs,
      note: data.note.present ? data.note.value : this.note,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BookmarkRow(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('positionMs: $positionMs, ')
          ..write('note: $note, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, bookId, positionMs, note, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BookmarkRow &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.positionMs == this.positionMs &&
          other.note == this.note &&
          other.createdAt == this.createdAt);
}

class BookmarksCompanion extends UpdateCompanion<BookmarkRow> {
  final Value<int> id;
  final Value<int> bookId;
  final Value<int> positionMs;
  final Value<String> note;
  final Value<int> createdAt;
  const BookmarksCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.positionMs = const Value.absent(),
    this.note = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  BookmarksCompanion.insert({
    this.id = const Value.absent(),
    required int bookId,
    required int positionMs,
    this.note = const Value.absent(),
    required int createdAt,
  }) : bookId = Value(bookId),
       positionMs = Value(positionMs),
       createdAt = Value(createdAt);
  static Insertable<BookmarkRow> custom({
    Expression<int>? id,
    Expression<int>? bookId,
    Expression<int>? positionMs,
    Expression<String>? note,
    Expression<int>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (positionMs != null) 'position_ms': positionMs,
      if (note != null) 'note': note,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  BookmarksCompanion copyWith({
    Value<int>? id,
    Value<int>? bookId,
    Value<int>? positionMs,
    Value<String>? note,
    Value<int>? createdAt,
  }) {
    return BookmarksCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      positionMs: positionMs ?? this.positionMs,
      note: note ?? this.note,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (bookId.present) {
      map['book_id'] = Variable<int>(bookId.value);
    }
    if (positionMs.present) {
      map['position_ms'] = Variable<int>(positionMs.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BookmarksCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('positionMs: $positionMs, ')
          ..write('note: $note, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class QueueStates extends Table with TableInfo<QueueStates, QueueStateRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  QueueStates(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL PRIMARY KEY DEFAULT 1 CHECK (id = 1)',
    defaultValue: const CustomExpression('1'),
  );
  static const VerificationMeta _itemsJsonMeta = const VerificationMeta('itemsJson');
  late final GeneratedColumn<String> itemsJson = GeneratedColumn<String>(
    'items_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _shuffleItemsJsonMeta = const VerificationMeta('shuffleItemsJson');
  late final GeneratedColumn<String> shuffleItemsJson = GeneratedColumn<String>(
    'shuffle_items_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _currentIdxMeta = const VerificationMeta('currentIdx');
  late final GeneratedColumn<int> currentIdx = GeneratedColumn<int>(
    'current_idx',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _seedsJsonMeta = const VerificationMeta('seedsJson');
  late final GeneratedColumn<String> seedsJson = GeneratedColumn<String>(
    'seeds_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _seenUntilMeta = const VerificationMeta('seenUntil');
  late final GeneratedColumn<int> seenUntil = GeneratedColumn<int>(
    'seen_until',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _modesJsonMeta = const VerificationMeta('modesJson');
  late final GeneratedColumn<String> modesJson = GeneratedColumn<String>(
    'modes_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _positionMsMeta = const VerificationMeta('positionMs');
  late final GeneratedColumn<int> positionMs = GeneratedColumn<int>(
    'position_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    itemsJson,
    shuffleItemsJson,
    currentIdx,
    seedsJson,
    seenUntil,
    modesJson,
    positionMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'queue_state';
  @override
  VerificationContext validateIntegrity(Insertable<QueueStateRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('items_json')) {
      context.handle(_itemsJsonMeta, itemsJson.isAcceptableOrUnknown(data['items_json']!, _itemsJsonMeta));
    } else if (isInserting) {
      context.missing(_itemsJsonMeta);
    }
    if (data.containsKey('shuffle_items_json')) {
      context.handle(
        _shuffleItemsJsonMeta,
        shuffleItemsJson.isAcceptableOrUnknown(data['shuffle_items_json']!, _shuffleItemsJsonMeta),
      );
    }
    if (data.containsKey('current_idx')) {
      context.handle(_currentIdxMeta, currentIdx.isAcceptableOrUnknown(data['current_idx']!, _currentIdxMeta));
    } else if (isInserting) {
      context.missing(_currentIdxMeta);
    }
    if (data.containsKey('seeds_json')) {
      context.handle(_seedsJsonMeta, seedsJson.isAcceptableOrUnknown(data['seeds_json']!, _seedsJsonMeta));
    }
    if (data.containsKey('seen_until')) {
      context.handle(_seenUntilMeta, seenUntil.isAcceptableOrUnknown(data['seen_until']!, _seenUntilMeta));
    }
    if (data.containsKey('modes_json')) {
      context.handle(_modesJsonMeta, modesJson.isAcceptableOrUnknown(data['modes_json']!, _modesJsonMeta));
    } else if (isInserting) {
      context.missing(_modesJsonMeta);
    }
    if (data.containsKey('position_ms')) {
      context.handle(_positionMsMeta, positionMs.isAcceptableOrUnknown(data['position_ms']!, _positionMsMeta));
    } else if (isInserting) {
      context.missing(_positionMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  QueueStateRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return QueueStateRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      itemsJson: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}items_json'])!,
      shuffleItemsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}shuffle_items_json'],
      ),
      currentIdx: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}current_idx'])!,
      seedsJson: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}seeds_json']),
      seenUntil: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}seen_until']),
      modesJson: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}modes_json'])!,
      positionMs: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}position_ms'])!,
    );
  }

  @override
  QueueStates createAlias(String alias) {
    return QueueStates(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
}

class QueueStateRow extends DataClass implements Insertable<QueueStateRow> {
  final int id;
  final String itemsJson;
  final String? shuffleItemsJson;
  final int currentIdx;
  final String? seedsJson;
  final int? seenUntil;
  final String modesJson;
  final int positionMs;
  const QueueStateRow({
    required this.id,
    required this.itemsJson,
    this.shuffleItemsJson,
    required this.currentIdx,
    this.seedsJson,
    this.seenUntil,
    required this.modesJson,
    required this.positionMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['items_json'] = Variable<String>(itemsJson);
    if (!nullToAbsent || shuffleItemsJson != null) {
      map['shuffle_items_json'] = Variable<String>(shuffleItemsJson);
    }
    map['current_idx'] = Variable<int>(currentIdx);
    if (!nullToAbsent || seedsJson != null) {
      map['seeds_json'] = Variable<String>(seedsJson);
    }
    if (!nullToAbsent || seenUntil != null) {
      map['seen_until'] = Variable<int>(seenUntil);
    }
    map['modes_json'] = Variable<String>(modesJson);
    map['position_ms'] = Variable<int>(positionMs);
    return map;
  }

  QueueStatesCompanion toCompanion(bool nullToAbsent) {
    return QueueStatesCompanion(
      id: Value(id),
      itemsJson: Value(itemsJson),
      shuffleItemsJson: shuffleItemsJson == null && nullToAbsent ? const Value.absent() : Value(shuffleItemsJson),
      currentIdx: Value(currentIdx),
      seedsJson: seedsJson == null && nullToAbsent ? const Value.absent() : Value(seedsJson),
      seenUntil: seenUntil == null && nullToAbsent ? const Value.absent() : Value(seenUntil),
      modesJson: Value(modesJson),
      positionMs: Value(positionMs),
    );
  }

  factory QueueStateRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return QueueStateRow(
      id: serializer.fromJson<int>(json['id']),
      itemsJson: serializer.fromJson<String>(json['items_json']),
      shuffleItemsJson: serializer.fromJson<String?>(json['shuffle_items_json']),
      currentIdx: serializer.fromJson<int>(json['current_idx']),
      seedsJson: serializer.fromJson<String?>(json['seeds_json']),
      seenUntil: serializer.fromJson<int?>(json['seen_until']),
      modesJson: serializer.fromJson<String>(json['modes_json']),
      positionMs: serializer.fromJson<int>(json['position_ms']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'items_json': serializer.toJson<String>(itemsJson),
      'shuffle_items_json': serializer.toJson<String?>(shuffleItemsJson),
      'current_idx': serializer.toJson<int>(currentIdx),
      'seeds_json': serializer.toJson<String?>(seedsJson),
      'seen_until': serializer.toJson<int?>(seenUntil),
      'modes_json': serializer.toJson<String>(modesJson),
      'position_ms': serializer.toJson<int>(positionMs),
    };
  }

  QueueStateRow copyWith({
    int? id,
    String? itemsJson,
    Value<String?> shuffleItemsJson = const Value.absent(),
    int? currentIdx,
    Value<String?> seedsJson = const Value.absent(),
    Value<int?> seenUntil = const Value.absent(),
    String? modesJson,
    int? positionMs,
  }) => QueueStateRow(
    id: id ?? this.id,
    itemsJson: itemsJson ?? this.itemsJson,
    shuffleItemsJson: shuffleItemsJson.present ? shuffleItemsJson.value : this.shuffleItemsJson,
    currentIdx: currentIdx ?? this.currentIdx,
    seedsJson: seedsJson.present ? seedsJson.value : this.seedsJson,
    seenUntil: seenUntil.present ? seenUntil.value : this.seenUntil,
    modesJson: modesJson ?? this.modesJson,
    positionMs: positionMs ?? this.positionMs,
  );
  QueueStateRow copyWithCompanion(QueueStatesCompanion data) {
    return QueueStateRow(
      id: data.id.present ? data.id.value : this.id,
      itemsJson: data.itemsJson.present ? data.itemsJson.value : this.itemsJson,
      shuffleItemsJson: data.shuffleItemsJson.present ? data.shuffleItemsJson.value : this.shuffleItemsJson,
      currentIdx: data.currentIdx.present ? data.currentIdx.value : this.currentIdx,
      seedsJson: data.seedsJson.present ? data.seedsJson.value : this.seedsJson,
      seenUntil: data.seenUntil.present ? data.seenUntil.value : this.seenUntil,
      modesJson: data.modesJson.present ? data.modesJson.value : this.modesJson,
      positionMs: data.positionMs.present ? data.positionMs.value : this.positionMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('QueueStateRow(')
          ..write('id: $id, ')
          ..write('itemsJson: $itemsJson, ')
          ..write('shuffleItemsJson: $shuffleItemsJson, ')
          ..write('currentIdx: $currentIdx, ')
          ..write('seedsJson: $seedsJson, ')
          ..write('seenUntil: $seenUntil, ')
          ..write('modesJson: $modesJson, ')
          ..write('positionMs: $positionMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, itemsJson, shuffleItemsJson, currentIdx, seedsJson, seenUntil, modesJson, positionMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is QueueStateRow &&
          other.id == this.id &&
          other.itemsJson == this.itemsJson &&
          other.shuffleItemsJson == this.shuffleItemsJson &&
          other.currentIdx == this.currentIdx &&
          other.seedsJson == this.seedsJson &&
          other.seenUntil == this.seenUntil &&
          other.modesJson == this.modesJson &&
          other.positionMs == this.positionMs);
}

class QueueStatesCompanion extends UpdateCompanion<QueueStateRow> {
  final Value<int> id;
  final Value<String> itemsJson;
  final Value<String?> shuffleItemsJson;
  final Value<int> currentIdx;
  final Value<String?> seedsJson;
  final Value<int?> seenUntil;
  final Value<String> modesJson;
  final Value<int> positionMs;
  const QueueStatesCompanion({
    this.id = const Value.absent(),
    this.itemsJson = const Value.absent(),
    this.shuffleItemsJson = const Value.absent(),
    this.currentIdx = const Value.absent(),
    this.seedsJson = const Value.absent(),
    this.seenUntil = const Value.absent(),
    this.modesJson = const Value.absent(),
    this.positionMs = const Value.absent(),
  });
  QueueStatesCompanion.insert({
    this.id = const Value.absent(),
    required String itemsJson,
    this.shuffleItemsJson = const Value.absent(),
    required int currentIdx,
    this.seedsJson = const Value.absent(),
    this.seenUntil = const Value.absent(),
    required String modesJson,
    required int positionMs,
  }) : itemsJson = Value(itemsJson),
       currentIdx = Value(currentIdx),
       modesJson = Value(modesJson),
       positionMs = Value(positionMs);
  static Insertable<QueueStateRow> custom({
    Expression<int>? id,
    Expression<String>? itemsJson,
    Expression<String>? shuffleItemsJson,
    Expression<int>? currentIdx,
    Expression<String>? seedsJson,
    Expression<int>? seenUntil,
    Expression<String>? modesJson,
    Expression<int>? positionMs,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (itemsJson != null) 'items_json': itemsJson,
      if (shuffleItemsJson != null) 'shuffle_items_json': shuffleItemsJson,
      if (currentIdx != null) 'current_idx': currentIdx,
      if (seedsJson != null) 'seeds_json': seedsJson,
      if (seenUntil != null) 'seen_until': seenUntil,
      if (modesJson != null) 'modes_json': modesJson,
      if (positionMs != null) 'position_ms': positionMs,
    });
  }

  QueueStatesCompanion copyWith({
    Value<int>? id,
    Value<String>? itemsJson,
    Value<String?>? shuffleItemsJson,
    Value<int>? currentIdx,
    Value<String?>? seedsJson,
    Value<int?>? seenUntil,
    Value<String>? modesJson,
    Value<int>? positionMs,
  }) {
    return QueueStatesCompanion(
      id: id ?? this.id,
      itemsJson: itemsJson ?? this.itemsJson,
      shuffleItemsJson: shuffleItemsJson ?? this.shuffleItemsJson,
      currentIdx: currentIdx ?? this.currentIdx,
      seedsJson: seedsJson ?? this.seedsJson,
      seenUntil: seenUntil ?? this.seenUntil,
      modesJson: modesJson ?? this.modesJson,
      positionMs: positionMs ?? this.positionMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (itemsJson.present) {
      map['items_json'] = Variable<String>(itemsJson.value);
    }
    if (shuffleItemsJson.present) {
      map['shuffle_items_json'] = Variable<String>(shuffleItemsJson.value);
    }
    if (currentIdx.present) {
      map['current_idx'] = Variable<int>(currentIdx.value);
    }
    if (seedsJson.present) {
      map['seeds_json'] = Variable<String>(seedsJson.value);
    }
    if (seenUntil.present) {
      map['seen_until'] = Variable<int>(seenUntil.value);
    }
    if (modesJson.present) {
      map['modes_json'] = Variable<String>(modesJson.value);
    }
    if (positionMs.present) {
      map['position_ms'] = Variable<int>(positionMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('QueueStatesCompanion(')
          ..write('id: $id, ')
          ..write('itemsJson: $itemsJson, ')
          ..write('shuffleItemsJson: $shuffleItemsJson, ')
          ..write('currentIdx: $currentIdx, ')
          ..write('seedsJson: $seedsJson, ')
          ..write('seenUntil: $seenUntil, ')
          ..write('modesJson: $modesJson, ')
          ..write('positionMs: $positionMs')
          ..write(')'))
        .toString();
  }
}

class TagBackups extends Table with TableInfo<TagBackups, TagBackupRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  TagBackups(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _batchIdMeta = const VerificationMeta('batchId');
  late final GeneratedColumn<String> batchId = GeneratedColumn<String>(
    'batch_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _trackIdMeta = const VerificationMeta('trackId');
  late final GeneratedColumn<int> trackId = GeneratedColumn<int>(
    'track_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _oldTagsJsonMeta = const VerificationMeta('oldTagsJson');
  late final GeneratedColumn<String> oldTagsJson = GeneratedColumn<String>(
    'old_tags_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta('createdAt');
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [batchId, trackId, oldTagsJson, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tag_backup';
  @override
  VerificationContext validateIntegrity(Insertable<TagBackupRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('batch_id')) {
      context.handle(_batchIdMeta, batchId.isAcceptableOrUnknown(data['batch_id']!, _batchIdMeta));
    } else if (isInserting) {
      context.missing(_batchIdMeta);
    }
    if (data.containsKey('track_id')) {
      context.handle(_trackIdMeta, trackId.isAcceptableOrUnknown(data['track_id']!, _trackIdMeta));
    } else if (isInserting) {
      context.missing(_trackIdMeta);
    }
    if (data.containsKey('old_tags_json')) {
      context.handle(_oldTagsJsonMeta, oldTagsJson.isAcceptableOrUnknown(data['old_tags_json']!, _oldTagsJsonMeta));
    } else if (isInserting) {
      context.missing(_oldTagsJsonMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta, createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {batchId, trackId};
  @override
  TagBackupRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TagBackupRow(
      batchId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}batch_id'])!,
      trackId: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}track_id'])!,
      oldTagsJson: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}old_tags_json'])!,
      createdAt: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}created_at'])!,
    );
  }

  @override
  TagBackups createAlias(String alias) {
    return TagBackups(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const ['PRIMARY KEY(batch_id, track_id)'];
  @override
  bool get dontWriteConstraints => true;
}

class TagBackupRow extends DataClass implements Insertable<TagBackupRow> {
  final String batchId;
  final int trackId;
  final String oldTagsJson;
  final int createdAt;
  const TagBackupRow({
    required this.batchId,
    required this.trackId,
    required this.oldTagsJson,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['batch_id'] = Variable<String>(batchId);
    map['track_id'] = Variable<int>(trackId);
    map['old_tags_json'] = Variable<String>(oldTagsJson);
    map['created_at'] = Variable<int>(createdAt);
    return map;
  }

  TagBackupsCompanion toCompanion(bool nullToAbsent) {
    return TagBackupsCompanion(
      batchId: Value(batchId),
      trackId: Value(trackId),
      oldTagsJson: Value(oldTagsJson),
      createdAt: Value(createdAt),
    );
  }

  factory TagBackupRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TagBackupRow(
      batchId: serializer.fromJson<String>(json['batch_id']),
      trackId: serializer.fromJson<int>(json['track_id']),
      oldTagsJson: serializer.fromJson<String>(json['old_tags_json']),
      createdAt: serializer.fromJson<int>(json['created_at']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'batch_id': serializer.toJson<String>(batchId),
      'track_id': serializer.toJson<int>(trackId),
      'old_tags_json': serializer.toJson<String>(oldTagsJson),
      'created_at': serializer.toJson<int>(createdAt),
    };
  }

  TagBackupRow copyWith({String? batchId, int? trackId, String? oldTagsJson, int? createdAt}) => TagBackupRow(
    batchId: batchId ?? this.batchId,
    trackId: trackId ?? this.trackId,
    oldTagsJson: oldTagsJson ?? this.oldTagsJson,
    createdAt: createdAt ?? this.createdAt,
  );
  TagBackupRow copyWithCompanion(TagBackupsCompanion data) {
    return TagBackupRow(
      batchId: data.batchId.present ? data.batchId.value : this.batchId,
      trackId: data.trackId.present ? data.trackId.value : this.trackId,
      oldTagsJson: data.oldTagsJson.present ? data.oldTagsJson.value : this.oldTagsJson,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TagBackupRow(')
          ..write('batchId: $batchId, ')
          ..write('trackId: $trackId, ')
          ..write('oldTagsJson: $oldTagsJson, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(batchId, trackId, oldTagsJson, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TagBackupRow &&
          other.batchId == this.batchId &&
          other.trackId == this.trackId &&
          other.oldTagsJson == this.oldTagsJson &&
          other.createdAt == this.createdAt);
}

class TagBackupsCompanion extends UpdateCompanion<TagBackupRow> {
  final Value<String> batchId;
  final Value<int> trackId;
  final Value<String> oldTagsJson;
  final Value<int> createdAt;
  final Value<int> rowid;
  const TagBackupsCompanion({
    this.batchId = const Value.absent(),
    this.trackId = const Value.absent(),
    this.oldTagsJson = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TagBackupsCompanion.insert({
    required String batchId,
    required int trackId,
    required String oldTagsJson,
    required int createdAt,
    this.rowid = const Value.absent(),
  }) : batchId = Value(batchId),
       trackId = Value(trackId),
       oldTagsJson = Value(oldTagsJson),
       createdAt = Value(createdAt);
  static Insertable<TagBackupRow> custom({
    Expression<String>? batchId,
    Expression<int>? trackId,
    Expression<String>? oldTagsJson,
    Expression<int>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (batchId != null) 'batch_id': batchId,
      if (trackId != null) 'track_id': trackId,
      if (oldTagsJson != null) 'old_tags_json': oldTagsJson,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TagBackupsCompanion copyWith({
    Value<String>? batchId,
    Value<int>? trackId,
    Value<String>? oldTagsJson,
    Value<int>? createdAt,
    Value<int>? rowid,
  }) {
    return TagBackupsCompanion(
      batchId: batchId ?? this.batchId,
      trackId: trackId ?? this.trackId,
      oldTagsJson: oldTagsJson ?? this.oldTagsJson,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (batchId.present) {
      map['batch_id'] = Variable<String>(batchId.value);
    }
    if (trackId.present) {
      map['track_id'] = Variable<int>(trackId.value);
    }
    if (oldTagsJson.present) {
      map['old_tags_json'] = Variable<String>(oldTagsJson.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TagBackupsCompanion(')
          ..write('batchId: $batchId, ')
          ..write('trackId: $trackId, ')
          ..write('oldTagsJson: $oldTagsJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class DownloadCache extends Table with TableInfo<DownloadCache, DownloadCacheRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  DownloadCache(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY',
  );
  static const VerificationMeta _jsonMeta = const VerificationMeta('json');
  late final GeneratedColumn<String> json = GeneratedColumn<String>(
    'json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _fetchedAtMeta = const VerificationMeta('fetchedAt');
  late final GeneratedColumn<int> fetchedAt = GeneratedColumn<int>(
    'fetched_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [key, json, fetchedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'download_cache';
  @override
  VerificationContext validateIntegrity(Insertable<DownloadCacheRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(_keyMeta, key.isAcceptableOrUnknown(data['key']!, _keyMeta));
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('json')) {
      context.handle(_jsonMeta, json.isAcceptableOrUnknown(data['json']!, _jsonMeta));
    } else if (isInserting) {
      context.missing(_jsonMeta);
    }
    if (data.containsKey('fetched_at')) {
      context.handle(_fetchedAtMeta, fetchedAt.isAcceptableOrUnknown(data['fetched_at']!, _fetchedAtMeta));
    } else if (isInserting) {
      context.missing(_fetchedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  DownloadCacheRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DownloadCacheRow(
      key: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}key'])!,
      json: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}json'])!,
      fetchedAt: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}fetched_at'])!,
    );
  }

  @override
  DownloadCache createAlias(String alias) {
    return DownloadCache(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
}

class DownloadCacheRow extends DataClass implements Insertable<DownloadCacheRow> {
  final String key;
  final String json;
  final int fetchedAt;
  const DownloadCacheRow({required this.key, required this.json, required this.fetchedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['json'] = Variable<String>(json);
    map['fetched_at'] = Variable<int>(fetchedAt);
    return map;
  }

  DownloadCacheCompanion toCompanion(bool nullToAbsent) {
    return DownloadCacheCompanion(key: Value(key), json: Value(json), fetchedAt: Value(fetchedAt));
  }

  factory DownloadCacheRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DownloadCacheRow(
      key: serializer.fromJson<String>(json['key']),
      json: serializer.fromJson<String>(json['json']),
      fetchedAt: serializer.fromJson<int>(json['fetched_at']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'json': serializer.toJson<String>(json),
      'fetched_at': serializer.toJson<int>(fetchedAt),
    };
  }

  DownloadCacheRow copyWith({String? key, String? json, int? fetchedAt}) =>
      DownloadCacheRow(key: key ?? this.key, json: json ?? this.json, fetchedAt: fetchedAt ?? this.fetchedAt);
  DownloadCacheRow copyWithCompanion(DownloadCacheCompanion data) {
    return DownloadCacheRow(
      key: data.key.present ? data.key.value : this.key,
      json: data.json.present ? data.json.value : this.json,
      fetchedAt: data.fetchedAt.present ? data.fetchedAt.value : this.fetchedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DownloadCacheRow(')
          ..write('key: $key, ')
          ..write('json: $json, ')
          ..write('fetchedAt: $fetchedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, json, fetchedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DownloadCacheRow &&
          other.key == this.key &&
          other.json == this.json &&
          other.fetchedAt == this.fetchedAt);
}

class DownloadCacheCompanion extends UpdateCompanion<DownloadCacheRow> {
  final Value<String> key;
  final Value<String> json;
  final Value<int> fetchedAt;
  final Value<int> rowid;
  const DownloadCacheCompanion({
    this.key = const Value.absent(),
    this.json = const Value.absent(),
    this.fetchedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DownloadCacheCompanion.insert({
    required String key,
    required String json,
    required int fetchedAt,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       json = Value(json),
       fetchedAt = Value(fetchedAt);
  static Insertable<DownloadCacheRow> custom({
    Expression<String>? key,
    Expression<String>? json,
    Expression<int>? fetchedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (json != null) 'json': json,
      if (fetchedAt != null) 'fetched_at': fetchedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DownloadCacheCompanion copyWith({Value<String>? key, Value<String>? json, Value<int>? fetchedAt, Value<int>? rowid}) {
    return DownloadCacheCompanion(
      key: key ?? this.key,
      json: json ?? this.json,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (json.present) {
      map['json'] = Variable<String>(json.value);
    }
    if (fetchedAt.present) {
      map['fetched_at'] = Variable<int>(fetchedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DownloadCacheCompanion(')
          ..write('key: $key, ')
          ..write('json: $json, ')
          ..write('fetchedAt: $fetchedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Settings extends Table with TableInfo<Settings, SettingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Settings(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY',
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'settings';
  @override
  VerificationContext validateIntegrity(Insertable<SettingRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(_keyMeta, key.isAcceptableOrUnknown(data['key']!, _keyMeta));
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(_valueMeta, value.isAcceptableOrUnknown(data['value']!, _valueMeta));
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  SettingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SettingRow(
      key: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}key'])!,
      value: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}value'])!,
    );
  }

  @override
  Settings createAlias(String alias) {
    return Settings(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
}

class SettingRow extends DataClass implements Insertable<SettingRow> {
  final String key;
  final String value;
  const SettingRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  SettingsCompanion toCompanion(bool nullToAbsent) {
    return SettingsCompanion(key: Value(key), value: Value(value));
  }

  factory SettingRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SettingRow(key: serializer.fromJson<String>(json['key']), value: serializer.fromJson<String>(json['value']));
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{'key': serializer.toJson<String>(key), 'value': serializer.toJson<String>(value)};
  }

  SettingRow copyWith({String? key, String? value}) => SettingRow(key: key ?? this.key, value: value ?? this.value);
  SettingRow copyWithCompanion(SettingsCompanion data) {
    return SettingRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SettingRow(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is SettingRow && other.key == this.key && other.value == this.value);
}

class SettingsCompanion extends UpdateCompanion<SettingRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const SettingsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SettingsCompanion.insert({required String key, required String value, this.rowid = const Value.absent()})
    : key = Value(key),
      value = Value(value);
  static Insertable<SettingRow> custom({Expression<String>? key, Expression<String>? value, Expression<int>? rowid}) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SettingsCompanion copyWith({Value<String>? key, Value<String>? value, Value<int>? rowid}) {
    return SettingsCompanion(key: key ?? this.key, value: value ?? this.value, rowid: rowid ?? this.rowid);
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SettingsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$OxwaldDatabase extends GeneratedDatabase {
  _$OxwaldDatabase(QueryExecutor e) : super(e);
  $OxwaldDatabaseManager get managers => $OxwaldDatabaseManager(this);
  late final Folders folders = Folders(this);
  late final Tracks tracks = Tracks(this);
  late final Index trackFolderIdx = Index('track_folder_idx', 'CREATE INDEX track_folder_idx ON track (folder_id)');
  late final Index trackHeadHashIdx = Index(
    'track_head_hash_idx',
    'CREATE INDEX track_head_hash_idx ON track (head_hash)',
  );
  late final Index trackArtistIdx = Index('track_artist_idx', 'CREATE INDEX track_artist_idx ON track (artist)');
  late final Index trackAlbumIdx = Index('track_album_idx', 'CREATE INDEX track_album_idx ON track (album)');
  late final Index trackMissingIdx = Index(
    'track_missing_idx',
    'CREATE INDEX track_missing_idx ON track (missing_since)',
  );
  late final Embeddings embeddings = Embeddings(this);
  late final PlayEvents playEvents = PlayEvents(this);
  late final Index playEventTrackIdx = Index(
    'play_event_track_idx',
    'CREATE INDEX play_event_track_idx ON play_event (track_id)',
  );
  late final Index playEventStartedIdx = Index(
    'play_event_started_idx',
    'CREATE INDEX play_event_started_idx ON play_event (started_at)',
  );
  late final TrackStats trackStats = TrackStats(this);
  late final Playlists playlists = Playlists(this);
  late final PlaylistItems playlistItems = PlaylistItems(this);
  late final Index playlistItemPosIdx = Index(
    'playlist_item_pos_idx',
    'CREATE INDEX playlist_item_pos_idx ON playlist_item (playlist_id, pos)',
  );
  late final Books books = Books(this);
  late final BookChapters bookChapters = BookChapters(this);
  late final Bookmarks bookmarks = Bookmarks(this);
  late final QueueStates queueStates = QueueStates(this);
  late final TagBackups tagBackups = TagBackups(this);
  late final DownloadCache downloadCache = DownloadCache(this);
  late final Settings settings = Settings(this);
  late final TracksDao tracksDao = TracksDao(this as OxwaldDatabase);
  late final FoldersDao foldersDao = FoldersDao(this as OxwaldDatabase);
  late final EmbeddingsDao embeddingsDao = EmbeddingsDao(this as OxwaldDatabase);
  late final PlayEventsDao playEventsDao = PlayEventsDao(this as OxwaldDatabase);
  late final StatsDao statsDao = StatsDao(this as OxwaldDatabase);
  late final PlaylistsDao playlistsDao = PlaylistsDao(this as OxwaldDatabase);
  late final BooksDao booksDao = BooksDao(this as OxwaldDatabase);
  late final QueueStateDao queueStateDao = QueueStateDao(this as OxwaldDatabase);
  late final SettingsDao settingsDao = SettingsDao(this as OxwaldDatabase);
  late final TagBackupDao tagBackupDao = TagBackupDao(this as OxwaldDatabase);
  late final DownloadCacheDao downloadCacheDao = DownloadCacheDao(this as OxwaldDatabase);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    folders,
    tracks,
    trackFolderIdx,
    trackHeadHashIdx,
    trackArtistIdx,
    trackAlbumIdx,
    trackMissingIdx,
    embeddings,
    playEvents,
    playEventTrackIdx,
    playEventStartedIdx,
    trackStats,
    playlists,
    playlistItems,
    playlistItemPosIdx,
    books,
    bookChapters,
    bookmarks,
    queueStates,
    tagBackups,
    downloadCache,
    settings,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName('folder', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('folder', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('folder', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('track', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('track', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('embedding', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('track', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('play_event', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('track', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('track_stats', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('playlist', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('playlist_item', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('track', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('playlist_item', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('folder', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('book', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('book', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('book_chapter', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('track', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('book_chapter', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('book', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('bookmark', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $FoldersCreateCompanionBuilder =
    FoldersCompanion Function({Value<int> id, required String path, Value<int?> parentId, Value<int?> mtime});
typedef $FoldersUpdateCompanionBuilder =
    FoldersCompanion Function({Value<int> id, Value<String> path, Value<int?> parentId, Value<int?> mtime});

final class $FoldersReferences extends BaseReferences<_$OxwaldDatabase, Folders, FolderRow> {
  $FoldersReferences(super.$_db, super.$_table, super.$_typedResult);

  static Folders _parentIdTable(_$OxwaldDatabase db) => db.folders.createAlias('folder__parent_id__folder__id');

  $FoldersProcessedTableManager? get parentId {
    final $_column = $_itemColumn<int>('parent_id');
    if ($_column == null) return null;
    final manager = $FoldersTableManager($_db, $_db.folders).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_parentIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static MultiTypedResultKey<Tracks, List<TrackRow>> _tracksRefsTable(_$OxwaldDatabase db) =>
      MultiTypedResultKey.fromTable(db.tracks, aliasName: 'folder__id__track__folder_id');

  $TracksProcessedTableManager get tracksRefs {
    final manager = $TracksTableManager(
      $_db,
      $_db.tracks,
    ).filter((f) => f.folderId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_tracksRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<Books, List<BookRow>> _booksRefsTable(_$OxwaldDatabase db) =>
      MultiTypedResultKey.fromTable(db.books, aliasName: 'folder__id__book__folder_id');

  $BooksProcessedTableManager get booksRefs {
    final manager = $BooksTableManager(
      $_db,
      $_db.books,
    ).filter((f) => f.folderId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_booksRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }
}

class $FoldersFilterComposer extends Composer<_$OxwaldDatabase, Folders> {
  $FoldersFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get path => $composableBuilder(column: $table.path, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get mtime => $composableBuilder(column: $table.mtime, builder: (column) => ColumnFilters(column));

  $FoldersFilterComposer get parentId {
    final $FoldersFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.folders,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $FoldersFilterComposer(
            $db: $db,
            $table: $db.folders,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> tracksRefs(Expression<bool> Function($TracksFilterComposer f) f) {
    final $TracksFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.folderId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksFilterComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> booksRefs(Expression<bool> Function($BooksFilterComposer f) f) {
    final $BooksFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.folderId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $BooksFilterComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $FoldersOrderingComposer extends Composer<_$OxwaldDatabase, Folders> {
  $FoldersOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get mtime =>
      $composableBuilder(column: $table.mtime, builder: (column) => ColumnOrderings(column));

  $FoldersOrderingComposer get parentId {
    final $FoldersOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.folders,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $FoldersOrderingComposer(
            $db: $db,
            $table: $db.folders,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $FoldersAnnotationComposer extends Composer<_$OxwaldDatabase, Folders> {
  $FoldersAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get path => $composableBuilder(column: $table.path, builder: (column) => column);

  GeneratedColumn<int> get mtime => $composableBuilder(column: $table.mtime, builder: (column) => column);

  $FoldersAnnotationComposer get parentId {
    final $FoldersAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.folders,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $FoldersAnnotationComposer(
            $db: $db,
            $table: $db.folders,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> tracksRefs<T extends Object>(Expression<T> Function($TracksAnnotationComposer a) f) {
    final $TracksAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.folderId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksAnnotationComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> booksRefs<T extends Object>(Expression<T> Function($BooksAnnotationComposer a) f) {
    final $BooksAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.folderId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $BooksAnnotationComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $FoldersTableManager
    extends
        RootTableManager<
          _$OxwaldDatabase,
          Folders,
          FolderRow,
          $FoldersFilterComposer,
          $FoldersOrderingComposer,
          $FoldersAnnotationComposer,
          $FoldersCreateCompanionBuilder,
          $FoldersUpdateCompanionBuilder,
          (FolderRow, $FoldersReferences),
          FolderRow,
          PrefetchHooks Function({bool parentId, bool tracksRefs, bool booksRefs})
        > {
  $FoldersTableManager(_$OxwaldDatabase db, Folders table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $FoldersFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $FoldersOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $FoldersAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> path = const Value.absent(),
                Value<int?> parentId = const Value.absent(),
                Value<int?> mtime = const Value.absent(),
              }) => FoldersCompanion(id: id, path: path, parentId: parentId, mtime: mtime),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String path,
                Value<int?> parentId = const Value.absent(),
                Value<int?> mtime = const Value.absent(),
              }) => FoldersCompanion.insert(id: id, path: path, parentId: parentId, mtime: mtime),
          withReferenceMapper: (p0) =>
              p0.map((e) => (e.readTable<Folders, FolderRow>(table), $FoldersReferences(db, table, e))).toList(),
          prefetchHooksCallback: ({parentId = false, tracksRefs = false, booksRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (tracksRefs) db.tracks, if (booksRefs) db.books],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (parentId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.parentId,
                                referencedTable: $FoldersReferences._parentIdTable(db),
                                referencedColumn: $FoldersReferences._parentIdTable(db).id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (tracksRefs)
                    await $_getPrefetchedDataByColumns<FolderRow, Folders, TrackRow, Tracks>(
                      currentTable: table,
                      referencedTable: $FoldersReferences._tracksRefsTable(db),
                      managerFromTypedResult: (p0) => $FoldersReferences(db, table, p0).tracksRefs,
                      currentColumn: 'id',
                      referencedColumn: 'folder_id',
                      typedResults: items,
                    ),
                  if (booksRefs)
                    await $_getPrefetchedDataByColumns<FolderRow, Folders, BookRow, Books>(
                      currentTable: table,
                      referencedTable: $FoldersReferences._booksRefsTable(db),
                      managerFromTypedResult: (p0) => $FoldersReferences(db, table, p0).booksRefs,
                      currentColumn: 'id',
                      referencedColumn: 'folder_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $FoldersProcessedTableManager =
    ProcessedTableManager<
      _$OxwaldDatabase,
      Folders,
      FolderRow,
      $FoldersFilterComposer,
      $FoldersOrderingComposer,
      $FoldersAnnotationComposer,
      $FoldersCreateCompanionBuilder,
      $FoldersUpdateCompanionBuilder,
      (FolderRow, $FoldersReferences),
      FolderRow,
      PrefetchHooks Function({bool parentId, bool tracksRefs, bool booksRefs})
    >;
typedef $TracksCreateCompanionBuilder =
    TracksCompanion Function({
      Value<int> id,
      required String path,
      required int size,
      required int mtime,
      Value<String?> headHash,
      required int durationMs,
      required String title,
      Value<String> artist,
      Value<String> albumArtist,
      Value<String> album,
      Value<int?> year,
      Value<String> genre,
      Value<int?> trackNo,
      Value<int?> discNo,
      Value<String> format,
      Value<int?> bitrate,
      Value<int?> sampleRate,
      Value<String?> coverRef,
      Value<int?> folderId,
      Value<TrackKind> kind,
      Value<bool> kindManual,
      Value<bool> hidden,
      Value<bool> drmProtected,
      Value<double?> rgTrackGain,
      Value<double?> rgAlbumGain,
      Value<double?> rgTrackPeak,
      Value<double?> rgAlbumPeak,
      required int addedAt,
      Value<int?> missingSince,
      Value<String> searchText,
    });
typedef $TracksUpdateCompanionBuilder =
    TracksCompanion Function({
      Value<int> id,
      Value<String> path,
      Value<int> size,
      Value<int> mtime,
      Value<String?> headHash,
      Value<int> durationMs,
      Value<String> title,
      Value<String> artist,
      Value<String> albumArtist,
      Value<String> album,
      Value<int?> year,
      Value<String> genre,
      Value<int?> trackNo,
      Value<int?> discNo,
      Value<String> format,
      Value<int?> bitrate,
      Value<int?> sampleRate,
      Value<String?> coverRef,
      Value<int?> folderId,
      Value<TrackKind> kind,
      Value<bool> kindManual,
      Value<bool> hidden,
      Value<bool> drmProtected,
      Value<double?> rgTrackGain,
      Value<double?> rgAlbumGain,
      Value<double?> rgTrackPeak,
      Value<double?> rgAlbumPeak,
      Value<int> addedAt,
      Value<int?> missingSince,
      Value<String> searchText,
    });

final class $TracksReferences extends BaseReferences<_$OxwaldDatabase, Tracks, TrackRow> {
  $TracksReferences(super.$_db, super.$_table, super.$_typedResult);

  static Folders _folderIdTable(_$OxwaldDatabase db) => db.folders.createAlias('track__folder_id__folder__id');

  $FoldersProcessedTableManager? get folderId {
    final $_column = $_itemColumn<int>('folder_id');
    if ($_column == null) return null;
    final manager = $FoldersTableManager($_db, $_db.folders).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_folderIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static MultiTypedResultKey<Embeddings, List<EmbeddingRow>> _embeddingsRefsTable(_$OxwaldDatabase db) =>
      MultiTypedResultKey.fromTable(db.embeddings, aliasName: 'track__id__embedding__track_id');

  $EmbeddingsProcessedTableManager get embeddingsRefs {
    final manager = $EmbeddingsTableManager(
      $_db,
      $_db.embeddings,
    ).filter((f) => f.trackId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_embeddingsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<PlayEvents, List<PlayEventRow>> _playEventsRefsTable(_$OxwaldDatabase db) =>
      MultiTypedResultKey.fromTable(db.playEvents, aliasName: 'track__id__play_event__track_id');

  $PlayEventsProcessedTableManager get playEventsRefs {
    final manager = $PlayEventsTableManager(
      $_db,
      $_db.playEvents,
    ).filter((f) => f.trackId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_playEventsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<TrackStats, List<TrackStatsRow>> _trackStatsRefsTable(_$OxwaldDatabase db) =>
      MultiTypedResultKey.fromTable(db.trackStats, aliasName: 'track__id__track_stats__track_id');

  $TrackStatsProcessedTableManager get trackStatsRefs {
    final manager = $TrackStatsTableManager(
      $_db,
      $_db.trackStats,
    ).filter((f) => f.trackId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_trackStatsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<PlaylistItems, List<PlaylistItemRow>> _playlistItemsRefsTable(_$OxwaldDatabase db) =>
      MultiTypedResultKey.fromTable(db.playlistItems, aliasName: 'track__id__playlist_item__track_id');

  $PlaylistItemsProcessedTableManager get playlistItemsRefs {
    final manager = $PlaylistItemsTableManager(
      $_db,
      $_db.playlistItems,
    ).filter((f) => f.trackId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_playlistItemsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<BookChapters, List<BookChapterRow>> _bookChaptersRefsTable(_$OxwaldDatabase db) =>
      MultiTypedResultKey.fromTable(db.bookChapters, aliasName: 'track__id__book_chapter__track_id');

  $BookChaptersProcessedTableManager get bookChaptersRefs {
    final manager = $BookChaptersTableManager(
      $_db,
      $_db.bookChapters,
    ).filter((f) => f.trackId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_bookChaptersRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }
}

class $TracksFilterComposer extends Composer<_$OxwaldDatabase, Tracks> {
  $TracksFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get path => $composableBuilder(column: $table.path, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get size => $composableBuilder(column: $table.size, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get mtime => $composableBuilder(column: $table.mtime, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get headHash =>
      $composableBuilder(column: $table.headHash, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get durationMs =>
      $composableBuilder(column: $table.durationMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get artist =>
      $composableBuilder(column: $table.artist, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get albumArtist =>
      $composableBuilder(column: $table.albumArtist, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get album =>
      $composableBuilder(column: $table.album, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get year => $composableBuilder(column: $table.year, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get genre =>
      $composableBuilder(column: $table.genre, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get trackNo =>
      $composableBuilder(column: $table.trackNo, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get discNo =>
      $composableBuilder(column: $table.discNo, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get format =>
      $composableBuilder(column: $table.format, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get bitrate =>
      $composableBuilder(column: $table.bitrate, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get sampleRate =>
      $composableBuilder(column: $table.sampleRate, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get coverRef =>
      $composableBuilder(column: $table.coverRef, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<TrackKind, TrackKind, String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<bool> get kindManual =>
      $composableBuilder(column: $table.kindManual, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get hidden =>
      $composableBuilder(column: $table.hidden, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get drmProtected =>
      $composableBuilder(column: $table.drmProtected, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get rgTrackGain =>
      $composableBuilder(column: $table.rgTrackGain, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get rgAlbumGain =>
      $composableBuilder(column: $table.rgAlbumGain, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get rgTrackPeak =>
      $composableBuilder(column: $table.rgTrackPeak, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get rgAlbumPeak =>
      $composableBuilder(column: $table.rgAlbumPeak, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get addedAt =>
      $composableBuilder(column: $table.addedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get missingSince =>
      $composableBuilder(column: $table.missingSince, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get searchText =>
      $composableBuilder(column: $table.searchText, builder: (column) => ColumnFilters(column));

  $FoldersFilterComposer get folderId {
    final $FoldersFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.folderId,
      referencedTable: $db.folders,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $FoldersFilterComposer(
            $db: $db,
            $table: $db.folders,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> embeddingsRefs(Expression<bool> Function($EmbeddingsFilterComposer f) f) {
    final $EmbeddingsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.embeddings,
      getReferencedColumn: (t) => t.trackId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $EmbeddingsFilterComposer(
            $db: $db,
            $table: $db.embeddings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> playEventsRefs(Expression<bool> Function($PlayEventsFilterComposer f) f) {
    final $PlayEventsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.playEvents,
      getReferencedColumn: (t) => t.trackId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $PlayEventsFilterComposer(
            $db: $db,
            $table: $db.playEvents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> trackStatsRefs(Expression<bool> Function($TrackStatsFilterComposer f) f) {
    final $TrackStatsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.trackStats,
      getReferencedColumn: (t) => t.trackId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TrackStatsFilterComposer(
            $db: $db,
            $table: $db.trackStats,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> playlistItemsRefs(Expression<bool> Function($PlaylistItemsFilterComposer f) f) {
    final $PlaylistItemsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.playlistItems,
      getReferencedColumn: (t) => t.trackId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $PlaylistItemsFilterComposer(
            $db: $db,
            $table: $db.playlistItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> bookChaptersRefs(Expression<bool> Function($BookChaptersFilterComposer f) f) {
    final $BookChaptersFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.bookChapters,
      getReferencedColumn: (t) => t.trackId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $BookChaptersFilterComposer(
            $db: $db,
            $table: $db.bookChapters,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $TracksOrderingComposer extends Composer<_$OxwaldDatabase, Tracks> {
  $TracksOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get size =>
      $composableBuilder(column: $table.size, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get mtime =>
      $composableBuilder(column: $table.mtime, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get headHash =>
      $composableBuilder(column: $table.headHash, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get durationMs =>
      $composableBuilder(column: $table.durationMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get artist =>
      $composableBuilder(column: $table.artist, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get albumArtist =>
      $composableBuilder(column: $table.albumArtist, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get album =>
      $composableBuilder(column: $table.album, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get year =>
      $composableBuilder(column: $table.year, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get genre =>
      $composableBuilder(column: $table.genre, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get trackNo =>
      $composableBuilder(column: $table.trackNo, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get discNo =>
      $composableBuilder(column: $table.discNo, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get format =>
      $composableBuilder(column: $table.format, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get bitrate =>
      $composableBuilder(column: $table.bitrate, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get sampleRate =>
      $composableBuilder(column: $table.sampleRate, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get coverRef =>
      $composableBuilder(column: $table.coverRef, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get kindManual =>
      $composableBuilder(column: $table.kindManual, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get hidden =>
      $composableBuilder(column: $table.hidden, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get drmProtected =>
      $composableBuilder(column: $table.drmProtected, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get rgTrackGain =>
      $composableBuilder(column: $table.rgTrackGain, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get rgAlbumGain =>
      $composableBuilder(column: $table.rgAlbumGain, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get rgTrackPeak =>
      $composableBuilder(column: $table.rgTrackPeak, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get rgAlbumPeak =>
      $composableBuilder(column: $table.rgAlbumPeak, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get addedAt =>
      $composableBuilder(column: $table.addedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get missingSince =>
      $composableBuilder(column: $table.missingSince, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get searchText =>
      $composableBuilder(column: $table.searchText, builder: (column) => ColumnOrderings(column));

  $FoldersOrderingComposer get folderId {
    final $FoldersOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.folderId,
      referencedTable: $db.folders,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $FoldersOrderingComposer(
            $db: $db,
            $table: $db.folders,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $TracksAnnotationComposer extends Composer<_$OxwaldDatabase, Tracks> {
  $TracksAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get path => $composableBuilder(column: $table.path, builder: (column) => column);

  GeneratedColumn<int> get size => $composableBuilder(column: $table.size, builder: (column) => column);

  GeneratedColumn<int> get mtime => $composableBuilder(column: $table.mtime, builder: (column) => column);

  GeneratedColumn<String> get headHash => $composableBuilder(column: $table.headHash, builder: (column) => column);

  GeneratedColumn<int> get durationMs => $composableBuilder(column: $table.durationMs, builder: (column) => column);

  GeneratedColumn<String> get title => $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get artist => $composableBuilder(column: $table.artist, builder: (column) => column);

  GeneratedColumn<String> get albumArtist =>
      $composableBuilder(column: $table.albumArtist, builder: (column) => column);

  GeneratedColumn<String> get album => $composableBuilder(column: $table.album, builder: (column) => column);

  GeneratedColumn<int> get year => $composableBuilder(column: $table.year, builder: (column) => column);

  GeneratedColumn<String> get genre => $composableBuilder(column: $table.genre, builder: (column) => column);

  GeneratedColumn<int> get trackNo => $composableBuilder(column: $table.trackNo, builder: (column) => column);

  GeneratedColumn<int> get discNo => $composableBuilder(column: $table.discNo, builder: (column) => column);

  GeneratedColumn<String> get format => $composableBuilder(column: $table.format, builder: (column) => column);

  GeneratedColumn<int> get bitrate => $composableBuilder(column: $table.bitrate, builder: (column) => column);

  GeneratedColumn<int> get sampleRate => $composableBuilder(column: $table.sampleRate, builder: (column) => column);

  GeneratedColumn<String> get coverRef => $composableBuilder(column: $table.coverRef, builder: (column) => column);

  GeneratedColumnWithTypeConverter<TrackKind, String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<bool> get kindManual => $composableBuilder(column: $table.kindManual, builder: (column) => column);

  GeneratedColumn<bool> get hidden => $composableBuilder(column: $table.hidden, builder: (column) => column);

  GeneratedColumn<bool> get drmProtected =>
      $composableBuilder(column: $table.drmProtected, builder: (column) => column);

  GeneratedColumn<double> get rgTrackGain =>
      $composableBuilder(column: $table.rgTrackGain, builder: (column) => column);

  GeneratedColumn<double> get rgAlbumGain =>
      $composableBuilder(column: $table.rgAlbumGain, builder: (column) => column);

  GeneratedColumn<double> get rgTrackPeak =>
      $composableBuilder(column: $table.rgTrackPeak, builder: (column) => column);

  GeneratedColumn<double> get rgAlbumPeak =>
      $composableBuilder(column: $table.rgAlbumPeak, builder: (column) => column);

  GeneratedColumn<int> get addedAt => $composableBuilder(column: $table.addedAt, builder: (column) => column);

  GeneratedColumn<int> get missingSince => $composableBuilder(column: $table.missingSince, builder: (column) => column);

  GeneratedColumn<String> get searchText => $composableBuilder(column: $table.searchText, builder: (column) => column);

  $FoldersAnnotationComposer get folderId {
    final $FoldersAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.folderId,
      referencedTable: $db.folders,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $FoldersAnnotationComposer(
            $db: $db,
            $table: $db.folders,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> embeddingsRefs<T extends Object>(Expression<T> Function($EmbeddingsAnnotationComposer a) f) {
    final $EmbeddingsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.embeddings,
      getReferencedColumn: (t) => t.trackId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $EmbeddingsAnnotationComposer(
            $db: $db,
            $table: $db.embeddings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> playEventsRefs<T extends Object>(Expression<T> Function($PlayEventsAnnotationComposer a) f) {
    final $PlayEventsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.playEvents,
      getReferencedColumn: (t) => t.trackId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $PlayEventsAnnotationComposer(
            $db: $db,
            $table: $db.playEvents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> trackStatsRefs<T extends Object>(Expression<T> Function($TrackStatsAnnotationComposer a) f) {
    final $TrackStatsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.trackStats,
      getReferencedColumn: (t) => t.trackId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TrackStatsAnnotationComposer(
            $db: $db,
            $table: $db.trackStats,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> playlistItemsRefs<T extends Object>(Expression<T> Function($PlaylistItemsAnnotationComposer a) f) {
    final $PlaylistItemsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.playlistItems,
      getReferencedColumn: (t) => t.trackId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $PlaylistItemsAnnotationComposer(
            $db: $db,
            $table: $db.playlistItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> bookChaptersRefs<T extends Object>(Expression<T> Function($BookChaptersAnnotationComposer a) f) {
    final $BookChaptersAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.bookChapters,
      getReferencedColumn: (t) => t.trackId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $BookChaptersAnnotationComposer(
            $db: $db,
            $table: $db.bookChapters,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $TracksTableManager
    extends
        RootTableManager<
          _$OxwaldDatabase,
          Tracks,
          TrackRow,
          $TracksFilterComposer,
          $TracksOrderingComposer,
          $TracksAnnotationComposer,
          $TracksCreateCompanionBuilder,
          $TracksUpdateCompanionBuilder,
          (TrackRow, $TracksReferences),
          TrackRow,
          PrefetchHooks Function({
            bool folderId,
            bool embeddingsRefs,
            bool playEventsRefs,
            bool trackStatsRefs,
            bool playlistItemsRefs,
            bool bookChaptersRefs,
          })
        > {
  $TracksTableManager(_$OxwaldDatabase db, Tracks table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $TracksFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $TracksOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $TracksAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> path = const Value.absent(),
                Value<int> size = const Value.absent(),
                Value<int> mtime = const Value.absent(),
                Value<String?> headHash = const Value.absent(),
                Value<int> durationMs = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> artist = const Value.absent(),
                Value<String> albumArtist = const Value.absent(),
                Value<String> album = const Value.absent(),
                Value<int?> year = const Value.absent(),
                Value<String> genre = const Value.absent(),
                Value<int?> trackNo = const Value.absent(),
                Value<int?> discNo = const Value.absent(),
                Value<String> format = const Value.absent(),
                Value<int?> bitrate = const Value.absent(),
                Value<int?> sampleRate = const Value.absent(),
                Value<String?> coverRef = const Value.absent(),
                Value<int?> folderId = const Value.absent(),
                Value<TrackKind> kind = const Value.absent(),
                Value<bool> kindManual = const Value.absent(),
                Value<bool> hidden = const Value.absent(),
                Value<bool> drmProtected = const Value.absent(),
                Value<double?> rgTrackGain = const Value.absent(),
                Value<double?> rgAlbumGain = const Value.absent(),
                Value<double?> rgTrackPeak = const Value.absent(),
                Value<double?> rgAlbumPeak = const Value.absent(),
                Value<int> addedAt = const Value.absent(),
                Value<int?> missingSince = const Value.absent(),
                Value<String> searchText = const Value.absent(),
              }) => TracksCompanion(
                id: id,
                path: path,
                size: size,
                mtime: mtime,
                headHash: headHash,
                durationMs: durationMs,
                title: title,
                artist: artist,
                albumArtist: albumArtist,
                album: album,
                year: year,
                genre: genre,
                trackNo: trackNo,
                discNo: discNo,
                format: format,
                bitrate: bitrate,
                sampleRate: sampleRate,
                coverRef: coverRef,
                folderId: folderId,
                kind: kind,
                kindManual: kindManual,
                hidden: hidden,
                drmProtected: drmProtected,
                rgTrackGain: rgTrackGain,
                rgAlbumGain: rgAlbumGain,
                rgTrackPeak: rgTrackPeak,
                rgAlbumPeak: rgAlbumPeak,
                addedAt: addedAt,
                missingSince: missingSince,
                searchText: searchText,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String path,
                required int size,
                required int mtime,
                Value<String?> headHash = const Value.absent(),
                required int durationMs,
                required String title,
                Value<String> artist = const Value.absent(),
                Value<String> albumArtist = const Value.absent(),
                Value<String> album = const Value.absent(),
                Value<int?> year = const Value.absent(),
                Value<String> genre = const Value.absent(),
                Value<int?> trackNo = const Value.absent(),
                Value<int?> discNo = const Value.absent(),
                Value<String> format = const Value.absent(),
                Value<int?> bitrate = const Value.absent(),
                Value<int?> sampleRate = const Value.absent(),
                Value<String?> coverRef = const Value.absent(),
                Value<int?> folderId = const Value.absent(),
                Value<TrackKind> kind = const Value.absent(),
                Value<bool> kindManual = const Value.absent(),
                Value<bool> hidden = const Value.absent(),
                Value<bool> drmProtected = const Value.absent(),
                Value<double?> rgTrackGain = const Value.absent(),
                Value<double?> rgAlbumGain = const Value.absent(),
                Value<double?> rgTrackPeak = const Value.absent(),
                Value<double?> rgAlbumPeak = const Value.absent(),
                required int addedAt,
                Value<int?> missingSince = const Value.absent(),
                Value<String> searchText = const Value.absent(),
              }) => TracksCompanion.insert(
                id: id,
                path: path,
                size: size,
                mtime: mtime,
                headHash: headHash,
                durationMs: durationMs,
                title: title,
                artist: artist,
                albumArtist: albumArtist,
                album: album,
                year: year,
                genre: genre,
                trackNo: trackNo,
                discNo: discNo,
                format: format,
                bitrate: bitrate,
                sampleRate: sampleRate,
                coverRef: coverRef,
                folderId: folderId,
                kind: kind,
                kindManual: kindManual,
                hidden: hidden,
                drmProtected: drmProtected,
                rgTrackGain: rgTrackGain,
                rgAlbumGain: rgAlbumGain,
                rgTrackPeak: rgTrackPeak,
                rgAlbumPeak: rgAlbumPeak,
                addedAt: addedAt,
                missingSince: missingSince,
                searchText: searchText,
              ),
          withReferenceMapper: (p0) =>
              p0.map((e) => (e.readTable<Tracks, TrackRow>(table), $TracksReferences(db, table, e))).toList(),
          prefetchHooksCallback:
              ({
                folderId = false,
                embeddingsRefs = false,
                playEventsRefs = false,
                trackStatsRefs = false,
                playlistItemsRefs = false,
                bookChaptersRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (embeddingsRefs) db.embeddings,
                    if (playEventsRefs) db.playEvents,
                    if (trackStatsRefs) db.trackStats,
                    if (playlistItemsRefs) db.playlistItems,
                    if (bookChaptersRefs) db.bookChapters,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (folderId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.folderId,
                                    referencedTable: $TracksReferences._folderIdTable(db),
                                    referencedColumn: $TracksReferences._folderIdTable(db).id,
                                  )
                                  as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (embeddingsRefs)
                        await $_getPrefetchedDataByColumns<TrackRow, Tracks, EmbeddingRow, Embeddings>(
                          currentTable: table,
                          referencedTable: $TracksReferences._embeddingsRefsTable(db),
                          managerFromTypedResult: (p0) => $TracksReferences(db, table, p0).embeddingsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'track_id',
                          typedResults: items,
                        ),
                      if (playEventsRefs)
                        await $_getPrefetchedDataByColumns<TrackRow, Tracks, PlayEventRow, PlayEvents>(
                          currentTable: table,
                          referencedTable: $TracksReferences._playEventsRefsTable(db),
                          managerFromTypedResult: (p0) => $TracksReferences(db, table, p0).playEventsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'track_id',
                          typedResults: items,
                        ),
                      if (trackStatsRefs)
                        await $_getPrefetchedDataByColumns<TrackRow, Tracks, TrackStatsRow, TrackStats>(
                          currentTable: table,
                          referencedTable: $TracksReferences._trackStatsRefsTable(db),
                          managerFromTypedResult: (p0) => $TracksReferences(db, table, p0).trackStatsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'track_id',
                          typedResults: items,
                        ),
                      if (playlistItemsRefs)
                        await $_getPrefetchedDataByColumns<TrackRow, Tracks, PlaylistItemRow, PlaylistItems>(
                          currentTable: table,
                          referencedTable: $TracksReferences._playlistItemsRefsTable(db),
                          managerFromTypedResult: (p0) => $TracksReferences(db, table, p0).playlistItemsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'track_id',
                          typedResults: items,
                        ),
                      if (bookChaptersRefs)
                        await $_getPrefetchedDataByColumns<TrackRow, Tracks, BookChapterRow, BookChapters>(
                          currentTable: table,
                          referencedTable: $TracksReferences._bookChaptersRefsTable(db),
                          managerFromTypedResult: (p0) => $TracksReferences(db, table, p0).bookChaptersRefs,
                          currentColumn: 'id',
                          referencedColumn: 'track_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $TracksProcessedTableManager =
    ProcessedTableManager<
      _$OxwaldDatabase,
      Tracks,
      TrackRow,
      $TracksFilterComposer,
      $TracksOrderingComposer,
      $TracksAnnotationComposer,
      $TracksCreateCompanionBuilder,
      $TracksUpdateCompanionBuilder,
      (TrackRow, $TracksReferences),
      TrackRow,
      PrefetchHooks Function({
        bool folderId,
        bool embeddingsRefs,
        bool playEventsRefs,
        bool trackStatsRefs,
        bool playlistItemsRefs,
        bool bookChaptersRefs,
      })
    >;
typedef $EmbeddingsCreateCompanionBuilder =
    EmbeddingsCompanion Function({
      Value<int> trackId,
      required Uint8List backbone,
      required Uint8List mood,
      required Uint8List style,
      required double valence,
      required double arousal,
      required String modelVer,
      required int analyzedAt,
    });
typedef $EmbeddingsUpdateCompanionBuilder =
    EmbeddingsCompanion Function({
      Value<int> trackId,
      Value<Uint8List> backbone,
      Value<Uint8List> mood,
      Value<Uint8List> style,
      Value<double> valence,
      Value<double> arousal,
      Value<String> modelVer,
      Value<int> analyzedAt,
    });

final class $EmbeddingsReferences extends BaseReferences<_$OxwaldDatabase, Embeddings, EmbeddingRow> {
  $EmbeddingsReferences(super.$_db, super.$_table, super.$_typedResult);

  static Tracks _trackIdTable(_$OxwaldDatabase db) => db.tracks.createAlias('embedding__track_id__track__id');

  $TracksProcessedTableManager get trackId {
    final $_column = $_itemColumn<int>('track_id')!;

    final manager = $TracksTableManager($_db, $_db.tracks).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_trackIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $EmbeddingsFilterComposer extends Composer<_$OxwaldDatabase, Embeddings> {
  $EmbeddingsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<Uint8List> get backbone =>
      $composableBuilder(column: $table.backbone, builder: (column) => ColumnFilters(column));

  ColumnFilters<Uint8List> get mood =>
      $composableBuilder(column: $table.mood, builder: (column) => ColumnFilters(column));

  ColumnFilters<Uint8List> get style =>
      $composableBuilder(column: $table.style, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get valence =>
      $composableBuilder(column: $table.valence, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get arousal =>
      $composableBuilder(column: $table.arousal, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get modelVer =>
      $composableBuilder(column: $table.modelVer, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get analyzedAt =>
      $composableBuilder(column: $table.analyzedAt, builder: (column) => ColumnFilters(column));

  $TracksFilterComposer get trackId {
    final $TracksFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksFilterComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $EmbeddingsOrderingComposer extends Composer<_$OxwaldDatabase, Embeddings> {
  $EmbeddingsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<Uint8List> get backbone =>
      $composableBuilder(column: $table.backbone, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<Uint8List> get mood =>
      $composableBuilder(column: $table.mood, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<Uint8List> get style =>
      $composableBuilder(column: $table.style, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get valence =>
      $composableBuilder(column: $table.valence, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get arousal =>
      $composableBuilder(column: $table.arousal, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get modelVer =>
      $composableBuilder(column: $table.modelVer, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get analyzedAt =>
      $composableBuilder(column: $table.analyzedAt, builder: (column) => ColumnOrderings(column));

  $TracksOrderingComposer get trackId {
    final $TracksOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksOrderingComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $EmbeddingsAnnotationComposer extends Composer<_$OxwaldDatabase, Embeddings> {
  $EmbeddingsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<Uint8List> get backbone => $composableBuilder(column: $table.backbone, builder: (column) => column);

  GeneratedColumn<Uint8List> get mood => $composableBuilder(column: $table.mood, builder: (column) => column);

  GeneratedColumn<Uint8List> get style => $composableBuilder(column: $table.style, builder: (column) => column);

  GeneratedColumn<double> get valence => $composableBuilder(column: $table.valence, builder: (column) => column);

  GeneratedColumn<double> get arousal => $composableBuilder(column: $table.arousal, builder: (column) => column);

  GeneratedColumn<String> get modelVer => $composableBuilder(column: $table.modelVer, builder: (column) => column);

  GeneratedColumn<int> get analyzedAt => $composableBuilder(column: $table.analyzedAt, builder: (column) => column);

  $TracksAnnotationComposer get trackId {
    final $TracksAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksAnnotationComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $EmbeddingsTableManager
    extends
        RootTableManager<
          _$OxwaldDatabase,
          Embeddings,
          EmbeddingRow,
          $EmbeddingsFilterComposer,
          $EmbeddingsOrderingComposer,
          $EmbeddingsAnnotationComposer,
          $EmbeddingsCreateCompanionBuilder,
          $EmbeddingsUpdateCompanionBuilder,
          (EmbeddingRow, $EmbeddingsReferences),
          EmbeddingRow,
          PrefetchHooks Function({bool trackId})
        > {
  $EmbeddingsTableManager(_$OxwaldDatabase db, Embeddings table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $EmbeddingsFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $EmbeddingsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $EmbeddingsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> trackId = const Value.absent(),
                Value<Uint8List> backbone = const Value.absent(),
                Value<Uint8List> mood = const Value.absent(),
                Value<Uint8List> style = const Value.absent(),
                Value<double> valence = const Value.absent(),
                Value<double> arousal = const Value.absent(),
                Value<String> modelVer = const Value.absent(),
                Value<int> analyzedAt = const Value.absent(),
              }) => EmbeddingsCompanion(
                trackId: trackId,
                backbone: backbone,
                mood: mood,
                style: style,
                valence: valence,
                arousal: arousal,
                modelVer: modelVer,
                analyzedAt: analyzedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> trackId = const Value.absent(),
                required Uint8List backbone,
                required Uint8List mood,
                required Uint8List style,
                required double valence,
                required double arousal,
                required String modelVer,
                required int analyzedAt,
              }) => EmbeddingsCompanion.insert(
                trackId: trackId,
                backbone: backbone,
                mood: mood,
                style: style,
                valence: valence,
                arousal: arousal,
                modelVer: modelVer,
                analyzedAt: analyzedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable<Embeddings, EmbeddingRow>(table), $EmbeddingsReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: ({trackId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (trackId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.trackId,
                                referencedTable: $EmbeddingsReferences._trackIdTable(db),
                                referencedColumn: $EmbeddingsReferences._trackIdTable(db).id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $EmbeddingsProcessedTableManager =
    ProcessedTableManager<
      _$OxwaldDatabase,
      Embeddings,
      EmbeddingRow,
      $EmbeddingsFilterComposer,
      $EmbeddingsOrderingComposer,
      $EmbeddingsAnnotationComposer,
      $EmbeddingsCreateCompanionBuilder,
      $EmbeddingsUpdateCompanionBuilder,
      (EmbeddingRow, $EmbeddingsReferences),
      EmbeddingRow,
      PrefetchHooks Function({bool trackId})
    >;
typedef $PlayEventsCreateCompanionBuilder =
    PlayEventsCompanion Function({
      required String id,
      required int trackId,
      required int startedAt,
      required int endedAt,
      required int playedMs,
      required int durationMs,
      Value<int?> exitPositionMs,
      required EndReason endReason,
      required PlaySource source,
      Value<double> speed,
      required bool counted,
      required bool quickSkip,
      Value<DayPart?> ctxDaypart,
      Value<int?> ctxHour,
      Value<DayType?> ctxDaytype,
      Value<Season?> ctxSeason,
      Value<int?> ctxDoy,
      Value<Weather?> ctxWeather,
      Value<int?> ctxTemp,
      Value<bool?> ctxDark,
      Value<Place?> ctxPlace,
      Value<AudioOutput?> ctxOutput,
      Value<int> rowid,
    });
typedef $PlayEventsUpdateCompanionBuilder =
    PlayEventsCompanion Function({
      Value<String> id,
      Value<int> trackId,
      Value<int> startedAt,
      Value<int> endedAt,
      Value<int> playedMs,
      Value<int> durationMs,
      Value<int?> exitPositionMs,
      Value<EndReason> endReason,
      Value<PlaySource> source,
      Value<double> speed,
      Value<bool> counted,
      Value<bool> quickSkip,
      Value<DayPart?> ctxDaypart,
      Value<int?> ctxHour,
      Value<DayType?> ctxDaytype,
      Value<Season?> ctxSeason,
      Value<int?> ctxDoy,
      Value<Weather?> ctxWeather,
      Value<int?> ctxTemp,
      Value<bool?> ctxDark,
      Value<Place?> ctxPlace,
      Value<AudioOutput?> ctxOutput,
      Value<int> rowid,
    });

final class $PlayEventsReferences extends BaseReferences<_$OxwaldDatabase, PlayEvents, PlayEventRow> {
  $PlayEventsReferences(super.$_db, super.$_table, super.$_typedResult);

  static Tracks _trackIdTable(_$OxwaldDatabase db) => db.tracks.createAlias('play_event__track_id__track__id');

  $TracksProcessedTableManager get trackId {
    final $_column = $_itemColumn<int>('track_id')!;

    final manager = $TracksTableManager($_db, $_db.tracks).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_trackIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $PlayEventsFilterComposer extends Composer<_$OxwaldDatabase, PlayEvents> {
  $PlayEventsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get endedAt =>
      $composableBuilder(column: $table.endedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get playedMs =>
      $composableBuilder(column: $table.playedMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get durationMs =>
      $composableBuilder(column: $table.durationMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get exitPositionMs =>
      $composableBuilder(column: $table.exitPositionMs, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<EndReason, EndReason, String> get endReason =>
      $composableBuilder(column: $table.endReason, builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnWithTypeConverterFilters<PlaySource, PlaySource, String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<double> get speed =>
      $composableBuilder(column: $table.speed, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get counted =>
      $composableBuilder(column: $table.counted, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get quickSkip =>
      $composableBuilder(column: $table.quickSkip, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<DayPart?, DayPart, String> get ctxDaypart =>
      $composableBuilder(column: $table.ctxDaypart, builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<int> get ctxHour =>
      $composableBuilder(column: $table.ctxHour, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<DayType?, DayType, String> get ctxDaytype =>
      $composableBuilder(column: $table.ctxDaytype, builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnWithTypeConverterFilters<Season?, Season, String> get ctxSeason =>
      $composableBuilder(column: $table.ctxSeason, builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<int> get ctxDoy =>
      $composableBuilder(column: $table.ctxDoy, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<Weather?, Weather, String> get ctxWeather =>
      $composableBuilder(column: $table.ctxWeather, builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<int> get ctxTemp =>
      $composableBuilder(column: $table.ctxTemp, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get ctxDark =>
      $composableBuilder(column: $table.ctxDark, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<Place?, Place, String> get ctxPlace =>
      $composableBuilder(column: $table.ctxPlace, builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnWithTypeConverterFilters<AudioOutput?, AudioOutput, String> get ctxOutput =>
      $composableBuilder(column: $table.ctxOutput, builder: (column) => ColumnWithTypeConverterFilters(column));

  $TracksFilterComposer get trackId {
    final $TracksFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksFilterComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $PlayEventsOrderingComposer extends Composer<_$OxwaldDatabase, PlayEvents> {
  $PlayEventsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get endedAt =>
      $composableBuilder(column: $table.endedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get playedMs =>
      $composableBuilder(column: $table.playedMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get durationMs =>
      $composableBuilder(column: $table.durationMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get exitPositionMs =>
      $composableBuilder(column: $table.exitPositionMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get endReason =>
      $composableBuilder(column: $table.endReason, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get speed =>
      $composableBuilder(column: $table.speed, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get counted =>
      $composableBuilder(column: $table.counted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get quickSkip =>
      $composableBuilder(column: $table.quickSkip, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get ctxDaypart =>
      $composableBuilder(column: $table.ctxDaypart, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get ctxHour =>
      $composableBuilder(column: $table.ctxHour, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get ctxDaytype =>
      $composableBuilder(column: $table.ctxDaytype, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get ctxSeason =>
      $composableBuilder(column: $table.ctxSeason, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get ctxDoy =>
      $composableBuilder(column: $table.ctxDoy, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get ctxWeather =>
      $composableBuilder(column: $table.ctxWeather, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get ctxTemp =>
      $composableBuilder(column: $table.ctxTemp, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get ctxDark =>
      $composableBuilder(column: $table.ctxDark, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get ctxPlace =>
      $composableBuilder(column: $table.ctxPlace, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get ctxOutput =>
      $composableBuilder(column: $table.ctxOutput, builder: (column) => ColumnOrderings(column));

  $TracksOrderingComposer get trackId {
    final $TracksOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksOrderingComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $PlayEventsAnnotationComposer extends Composer<_$OxwaldDatabase, PlayEvents> {
  $PlayEventsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get startedAt => $composableBuilder(column: $table.startedAt, builder: (column) => column);

  GeneratedColumn<int> get endedAt => $composableBuilder(column: $table.endedAt, builder: (column) => column);

  GeneratedColumn<int> get playedMs => $composableBuilder(column: $table.playedMs, builder: (column) => column);

  GeneratedColumn<int> get durationMs => $composableBuilder(column: $table.durationMs, builder: (column) => column);

  GeneratedColumn<int> get exitPositionMs =>
      $composableBuilder(column: $table.exitPositionMs, builder: (column) => column);

  GeneratedColumnWithTypeConverter<EndReason, String> get endReason =>
      $composableBuilder(column: $table.endReason, builder: (column) => column);

  GeneratedColumnWithTypeConverter<PlaySource, String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<double> get speed => $composableBuilder(column: $table.speed, builder: (column) => column);

  GeneratedColumn<bool> get counted => $composableBuilder(column: $table.counted, builder: (column) => column);

  GeneratedColumn<bool> get quickSkip => $composableBuilder(column: $table.quickSkip, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DayPart?, String> get ctxDaypart =>
      $composableBuilder(column: $table.ctxDaypart, builder: (column) => column);

  GeneratedColumn<int> get ctxHour => $composableBuilder(column: $table.ctxHour, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DayType?, String> get ctxDaytype =>
      $composableBuilder(column: $table.ctxDaytype, builder: (column) => column);

  GeneratedColumnWithTypeConverter<Season?, String> get ctxSeason =>
      $composableBuilder(column: $table.ctxSeason, builder: (column) => column);

  GeneratedColumn<int> get ctxDoy => $composableBuilder(column: $table.ctxDoy, builder: (column) => column);

  GeneratedColumnWithTypeConverter<Weather?, String> get ctxWeather =>
      $composableBuilder(column: $table.ctxWeather, builder: (column) => column);

  GeneratedColumn<int> get ctxTemp => $composableBuilder(column: $table.ctxTemp, builder: (column) => column);

  GeneratedColumn<bool> get ctxDark => $composableBuilder(column: $table.ctxDark, builder: (column) => column);

  GeneratedColumnWithTypeConverter<Place?, String> get ctxPlace =>
      $composableBuilder(column: $table.ctxPlace, builder: (column) => column);

  GeneratedColumnWithTypeConverter<AudioOutput?, String> get ctxOutput =>
      $composableBuilder(column: $table.ctxOutput, builder: (column) => column);

  $TracksAnnotationComposer get trackId {
    final $TracksAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksAnnotationComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $PlayEventsTableManager
    extends
        RootTableManager<
          _$OxwaldDatabase,
          PlayEvents,
          PlayEventRow,
          $PlayEventsFilterComposer,
          $PlayEventsOrderingComposer,
          $PlayEventsAnnotationComposer,
          $PlayEventsCreateCompanionBuilder,
          $PlayEventsUpdateCompanionBuilder,
          (PlayEventRow, $PlayEventsReferences),
          PlayEventRow,
          PrefetchHooks Function({bool trackId})
        > {
  $PlayEventsTableManager(_$OxwaldDatabase db, PlayEvents table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $PlayEventsFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $PlayEventsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $PlayEventsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> trackId = const Value.absent(),
                Value<int> startedAt = const Value.absent(),
                Value<int> endedAt = const Value.absent(),
                Value<int> playedMs = const Value.absent(),
                Value<int> durationMs = const Value.absent(),
                Value<int?> exitPositionMs = const Value.absent(),
                Value<EndReason> endReason = const Value.absent(),
                Value<PlaySource> source = const Value.absent(),
                Value<double> speed = const Value.absent(),
                Value<bool> counted = const Value.absent(),
                Value<bool> quickSkip = const Value.absent(),
                Value<DayPart?> ctxDaypart = const Value.absent(),
                Value<int?> ctxHour = const Value.absent(),
                Value<DayType?> ctxDaytype = const Value.absent(),
                Value<Season?> ctxSeason = const Value.absent(),
                Value<int?> ctxDoy = const Value.absent(),
                Value<Weather?> ctxWeather = const Value.absent(),
                Value<int?> ctxTemp = const Value.absent(),
                Value<bool?> ctxDark = const Value.absent(),
                Value<Place?> ctxPlace = const Value.absent(),
                Value<AudioOutput?> ctxOutput = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PlayEventsCompanion(
                id: id,
                trackId: trackId,
                startedAt: startedAt,
                endedAt: endedAt,
                playedMs: playedMs,
                durationMs: durationMs,
                exitPositionMs: exitPositionMs,
                endReason: endReason,
                source: source,
                speed: speed,
                counted: counted,
                quickSkip: quickSkip,
                ctxDaypart: ctxDaypart,
                ctxHour: ctxHour,
                ctxDaytype: ctxDaytype,
                ctxSeason: ctxSeason,
                ctxDoy: ctxDoy,
                ctxWeather: ctxWeather,
                ctxTemp: ctxTemp,
                ctxDark: ctxDark,
                ctxPlace: ctxPlace,
                ctxOutput: ctxOutput,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int trackId,
                required int startedAt,
                required int endedAt,
                required int playedMs,
                required int durationMs,
                Value<int?> exitPositionMs = const Value.absent(),
                required EndReason endReason,
                required PlaySource source,
                Value<double> speed = const Value.absent(),
                required bool counted,
                required bool quickSkip,
                Value<DayPart?> ctxDaypart = const Value.absent(),
                Value<int?> ctxHour = const Value.absent(),
                Value<DayType?> ctxDaytype = const Value.absent(),
                Value<Season?> ctxSeason = const Value.absent(),
                Value<int?> ctxDoy = const Value.absent(),
                Value<Weather?> ctxWeather = const Value.absent(),
                Value<int?> ctxTemp = const Value.absent(),
                Value<bool?> ctxDark = const Value.absent(),
                Value<Place?> ctxPlace = const Value.absent(),
                Value<AudioOutput?> ctxOutput = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PlayEventsCompanion.insert(
                id: id,
                trackId: trackId,
                startedAt: startedAt,
                endedAt: endedAt,
                playedMs: playedMs,
                durationMs: durationMs,
                exitPositionMs: exitPositionMs,
                endReason: endReason,
                source: source,
                speed: speed,
                counted: counted,
                quickSkip: quickSkip,
                ctxDaypart: ctxDaypart,
                ctxHour: ctxHour,
                ctxDaytype: ctxDaytype,
                ctxSeason: ctxSeason,
                ctxDoy: ctxDoy,
                ctxWeather: ctxWeather,
                ctxTemp: ctxTemp,
                ctxDark: ctxDark,
                ctxPlace: ctxPlace,
                ctxOutput: ctxOutput,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable<PlayEvents, PlayEventRow>(table), $PlayEventsReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: ({trackId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (trackId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.trackId,
                                referencedTable: $PlayEventsReferences._trackIdTable(db),
                                referencedColumn: $PlayEventsReferences._trackIdTable(db).id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $PlayEventsProcessedTableManager =
    ProcessedTableManager<
      _$OxwaldDatabase,
      PlayEvents,
      PlayEventRow,
      $PlayEventsFilterComposer,
      $PlayEventsOrderingComposer,
      $PlayEventsAnnotationComposer,
      $PlayEventsCreateCompanionBuilder,
      $PlayEventsUpdateCompanionBuilder,
      (PlayEventRow, $PlayEventsReferences),
      PlayEventRow,
      PrefetchHooks Function({bool trackId})
    >;
typedef $TrackStatsCreateCompanionBuilder =
    TrackStatsCompanion Function({
      Value<int> trackId,
      Value<int> plays,
      Value<int> quickSkips,
      Value<int> totalMs,
      Value<int?> firstPlayed,
      Value<int?> lastPlayed,
      Value<Rating> rating,
    });
typedef $TrackStatsUpdateCompanionBuilder =
    TrackStatsCompanion Function({
      Value<int> trackId,
      Value<int> plays,
      Value<int> quickSkips,
      Value<int> totalMs,
      Value<int?> firstPlayed,
      Value<int?> lastPlayed,
      Value<Rating> rating,
    });

final class $TrackStatsReferences extends BaseReferences<_$OxwaldDatabase, TrackStats, TrackStatsRow> {
  $TrackStatsReferences(super.$_db, super.$_table, super.$_typedResult);

  static Tracks _trackIdTable(_$OxwaldDatabase db) => db.tracks.createAlias('track_stats__track_id__track__id');

  $TracksProcessedTableManager get trackId {
    final $_column = $_itemColumn<int>('track_id')!;

    final manager = $TracksTableManager($_db, $_db.tracks).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_trackIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $TrackStatsFilterComposer extends Composer<_$OxwaldDatabase, TrackStats> {
  $TrackStatsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get plays => $composableBuilder(column: $table.plays, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get quickSkips =>
      $composableBuilder(column: $table.quickSkips, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get totalMs =>
      $composableBuilder(column: $table.totalMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get firstPlayed =>
      $composableBuilder(column: $table.firstPlayed, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get lastPlayed =>
      $composableBuilder(column: $table.lastPlayed, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<Rating, Rating, int> get rating =>
      $composableBuilder(column: $table.rating, builder: (column) => ColumnWithTypeConverterFilters(column));

  $TracksFilterComposer get trackId {
    final $TracksFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksFilterComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $TrackStatsOrderingComposer extends Composer<_$OxwaldDatabase, TrackStats> {
  $TrackStatsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get plays =>
      $composableBuilder(column: $table.plays, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get quickSkips =>
      $composableBuilder(column: $table.quickSkips, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get totalMs =>
      $composableBuilder(column: $table.totalMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get firstPlayed =>
      $composableBuilder(column: $table.firstPlayed, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get lastPlayed =>
      $composableBuilder(column: $table.lastPlayed, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get rating =>
      $composableBuilder(column: $table.rating, builder: (column) => ColumnOrderings(column));

  $TracksOrderingComposer get trackId {
    final $TracksOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksOrderingComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $TrackStatsAnnotationComposer extends Composer<_$OxwaldDatabase, TrackStats> {
  $TrackStatsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get plays => $composableBuilder(column: $table.plays, builder: (column) => column);

  GeneratedColumn<int> get quickSkips => $composableBuilder(column: $table.quickSkips, builder: (column) => column);

  GeneratedColumn<int> get totalMs => $composableBuilder(column: $table.totalMs, builder: (column) => column);

  GeneratedColumn<int> get firstPlayed => $composableBuilder(column: $table.firstPlayed, builder: (column) => column);

  GeneratedColumn<int> get lastPlayed => $composableBuilder(column: $table.lastPlayed, builder: (column) => column);

  GeneratedColumnWithTypeConverter<Rating, int> get rating =>
      $composableBuilder(column: $table.rating, builder: (column) => column);

  $TracksAnnotationComposer get trackId {
    final $TracksAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksAnnotationComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $TrackStatsTableManager
    extends
        RootTableManager<
          _$OxwaldDatabase,
          TrackStats,
          TrackStatsRow,
          $TrackStatsFilterComposer,
          $TrackStatsOrderingComposer,
          $TrackStatsAnnotationComposer,
          $TrackStatsCreateCompanionBuilder,
          $TrackStatsUpdateCompanionBuilder,
          (TrackStatsRow, $TrackStatsReferences),
          TrackStatsRow,
          PrefetchHooks Function({bool trackId})
        > {
  $TrackStatsTableManager(_$OxwaldDatabase db, TrackStats table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $TrackStatsFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $TrackStatsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $TrackStatsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> trackId = const Value.absent(),
                Value<int> plays = const Value.absent(),
                Value<int> quickSkips = const Value.absent(),
                Value<int> totalMs = const Value.absent(),
                Value<int?> firstPlayed = const Value.absent(),
                Value<int?> lastPlayed = const Value.absent(),
                Value<Rating> rating = const Value.absent(),
              }) => TrackStatsCompanion(
                trackId: trackId,
                plays: plays,
                quickSkips: quickSkips,
                totalMs: totalMs,
                firstPlayed: firstPlayed,
                lastPlayed: lastPlayed,
                rating: rating,
              ),
          createCompanionCallback:
              ({
                Value<int> trackId = const Value.absent(),
                Value<int> plays = const Value.absent(),
                Value<int> quickSkips = const Value.absent(),
                Value<int> totalMs = const Value.absent(),
                Value<int?> firstPlayed = const Value.absent(),
                Value<int?> lastPlayed = const Value.absent(),
                Value<Rating> rating = const Value.absent(),
              }) => TrackStatsCompanion.insert(
                trackId: trackId,
                plays: plays,
                quickSkips: quickSkips,
                totalMs: totalMs,
                firstPlayed: firstPlayed,
                lastPlayed: lastPlayed,
                rating: rating,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable<TrackStats, TrackStatsRow>(table), $TrackStatsReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: ({trackId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (trackId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.trackId,
                                referencedTable: $TrackStatsReferences._trackIdTable(db),
                                referencedColumn: $TrackStatsReferences._trackIdTable(db).id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $TrackStatsProcessedTableManager =
    ProcessedTableManager<
      _$OxwaldDatabase,
      TrackStats,
      TrackStatsRow,
      $TrackStatsFilterComposer,
      $TrackStatsOrderingComposer,
      $TrackStatsAnnotationComposer,
      $TrackStatsCreateCompanionBuilder,
      $TrackStatsUpdateCompanionBuilder,
      (TrackStatsRow, $TrackStatsReferences),
      TrackStatsRow,
      PrefetchHooks Function({bool trackId})
    >;
typedef $PlaylistsCreateCompanionBuilder =
    PlaylistsCompanion Function({
      Value<int> id,
      required String name,
      Value<String?> cover,
      Value<bool> isAuto,
      Value<String?> rule,
      required int createdAt,
      required int updatedAt,
    });
typedef $PlaylistsUpdateCompanionBuilder =
    PlaylistsCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<String?> cover,
      Value<bool> isAuto,
      Value<String?> rule,
      Value<int> createdAt,
      Value<int> updatedAt,
    });

final class $PlaylistsReferences extends BaseReferences<_$OxwaldDatabase, Playlists, PlaylistRow> {
  $PlaylistsReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<PlaylistItems, List<PlaylistItemRow>> _playlistItemsRefsTable(_$OxwaldDatabase db) =>
      MultiTypedResultKey.fromTable(db.playlistItems, aliasName: 'playlist__id__playlist_item__playlist_id');

  $PlaylistItemsProcessedTableManager get playlistItemsRefs {
    final manager = $PlaylistItemsTableManager(
      $_db,
      $_db.playlistItems,
    ).filter((f) => f.playlistId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_playlistItemsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }
}

class $PlaylistsFilterComposer extends Composer<_$OxwaldDatabase, Playlists> {
  $PlaylistsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get cover =>
      $composableBuilder(column: $table.cover, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isAuto =>
      $composableBuilder(column: $table.isAuto, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get rule => $composableBuilder(column: $table.rule, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  Expression<bool> playlistItemsRefs(Expression<bool> Function($PlaylistItemsFilterComposer f) f) {
    final $PlaylistItemsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.playlistItems,
      getReferencedColumn: (t) => t.playlistId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $PlaylistItemsFilterComposer(
            $db: $db,
            $table: $db.playlistItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $PlaylistsOrderingComposer extends Composer<_$OxwaldDatabase, Playlists> {
  $PlaylistsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get cover =>
      $composableBuilder(column: $table.cover, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isAuto =>
      $composableBuilder(column: $table.isAuto, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get rule =>
      $composableBuilder(column: $table.rule, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnOrderings(column));
}

class $PlaylistsAnnotationComposer extends Composer<_$OxwaldDatabase, Playlists> {
  $PlaylistsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name => $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get cover => $composableBuilder(column: $table.cover, builder: (column) => column);

  GeneratedColumn<bool> get isAuto => $composableBuilder(column: $table.isAuto, builder: (column) => column);

  GeneratedColumn<String> get rule => $composableBuilder(column: $table.rule, builder: (column) => column);

  GeneratedColumn<int> get createdAt => $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt => $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> playlistItemsRefs<T extends Object>(Expression<T> Function($PlaylistItemsAnnotationComposer a) f) {
    final $PlaylistItemsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.playlistItems,
      getReferencedColumn: (t) => t.playlistId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $PlaylistItemsAnnotationComposer(
            $db: $db,
            $table: $db.playlistItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $PlaylistsTableManager
    extends
        RootTableManager<
          _$OxwaldDatabase,
          Playlists,
          PlaylistRow,
          $PlaylistsFilterComposer,
          $PlaylistsOrderingComposer,
          $PlaylistsAnnotationComposer,
          $PlaylistsCreateCompanionBuilder,
          $PlaylistsUpdateCompanionBuilder,
          (PlaylistRow, $PlaylistsReferences),
          PlaylistRow,
          PrefetchHooks Function({bool playlistItemsRefs})
        > {
  $PlaylistsTableManager(_$OxwaldDatabase db, Playlists table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $PlaylistsFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $PlaylistsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $PlaylistsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> cover = const Value.absent(),
                Value<bool> isAuto = const Value.absent(),
                Value<String?> rule = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
              }) => PlaylistsCompanion(
                id: id,
                name: name,
                cover: cover,
                isAuto: isAuto,
                rule: rule,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                Value<String?> cover = const Value.absent(),
                Value<bool> isAuto = const Value.absent(),
                Value<String?> rule = const Value.absent(),
                required int createdAt,
                required int updatedAt,
              }) => PlaylistsCompanion.insert(
                id: id,
                name: name,
                cover: cover,
                isAuto: isAuto,
                rule: rule,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) =>
              p0.map((e) => (e.readTable<Playlists, PlaylistRow>(table), $PlaylistsReferences(db, table, e))).toList(),
          prefetchHooksCallback: ({playlistItemsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (playlistItemsRefs) db.playlistItems],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (playlistItemsRefs)
                    await $_getPrefetchedDataByColumns<PlaylistRow, Playlists, PlaylistItemRow, PlaylistItems>(
                      currentTable: table,
                      referencedTable: $PlaylistsReferences._playlistItemsRefsTable(db),
                      managerFromTypedResult: (p0) => $PlaylistsReferences(db, table, p0).playlistItemsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'playlist_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $PlaylistsProcessedTableManager =
    ProcessedTableManager<
      _$OxwaldDatabase,
      Playlists,
      PlaylistRow,
      $PlaylistsFilterComposer,
      $PlaylistsOrderingComposer,
      $PlaylistsAnnotationComposer,
      $PlaylistsCreateCompanionBuilder,
      $PlaylistsUpdateCompanionBuilder,
      (PlaylistRow, $PlaylistsReferences),
      PlaylistRow,
      PrefetchHooks Function({bool playlistItemsRefs})
    >;
typedef $PlaylistItemsCreateCompanionBuilder =
    PlaylistItemsCompanion Function({
      Value<int> id,
      required int playlistId,
      required int trackId,
      required String pos,
    });
typedef $PlaylistItemsUpdateCompanionBuilder =
    PlaylistItemsCompanion Function({Value<int> id, Value<int> playlistId, Value<int> trackId, Value<String> pos});

final class $PlaylistItemsReferences extends BaseReferences<_$OxwaldDatabase, PlaylistItems, PlaylistItemRow> {
  $PlaylistItemsReferences(super.$_db, super.$_table, super.$_typedResult);

  static Playlists _playlistIdTable(_$OxwaldDatabase db) =>
      db.playlists.createAlias('playlist_item__playlist_id__playlist__id');

  $PlaylistsProcessedTableManager get playlistId {
    final $_column = $_itemColumn<int>('playlist_id')!;

    final manager = $PlaylistsTableManager($_db, $_db.playlists).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_playlistIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static Tracks _trackIdTable(_$OxwaldDatabase db) => db.tracks.createAlias('playlist_item__track_id__track__id');

  $TracksProcessedTableManager get trackId {
    final $_column = $_itemColumn<int>('track_id')!;

    final manager = $TracksTableManager($_db, $_db.tracks).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_trackIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $PlaylistItemsFilterComposer extends Composer<_$OxwaldDatabase, PlaylistItems> {
  $PlaylistItemsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get pos => $composableBuilder(column: $table.pos, builder: (column) => ColumnFilters(column));

  $PlaylistsFilterComposer get playlistId {
    final $PlaylistsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playlistId,
      referencedTable: $db.playlists,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $PlaylistsFilterComposer(
            $db: $db,
            $table: $db.playlists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $TracksFilterComposer get trackId {
    final $TracksFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksFilterComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $PlaylistItemsOrderingComposer extends Composer<_$OxwaldDatabase, PlaylistItems> {
  $PlaylistItemsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get pos =>
      $composableBuilder(column: $table.pos, builder: (column) => ColumnOrderings(column));

  $PlaylistsOrderingComposer get playlistId {
    final $PlaylistsOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playlistId,
      referencedTable: $db.playlists,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $PlaylistsOrderingComposer(
            $db: $db,
            $table: $db.playlists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $TracksOrderingComposer get trackId {
    final $TracksOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksOrderingComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $PlaylistItemsAnnotationComposer extends Composer<_$OxwaldDatabase, PlaylistItems> {
  $PlaylistItemsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get pos => $composableBuilder(column: $table.pos, builder: (column) => column);

  $PlaylistsAnnotationComposer get playlistId {
    final $PlaylistsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playlistId,
      referencedTable: $db.playlists,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $PlaylistsAnnotationComposer(
            $db: $db,
            $table: $db.playlists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $TracksAnnotationComposer get trackId {
    final $TracksAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksAnnotationComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $PlaylistItemsTableManager
    extends
        RootTableManager<
          _$OxwaldDatabase,
          PlaylistItems,
          PlaylistItemRow,
          $PlaylistItemsFilterComposer,
          $PlaylistItemsOrderingComposer,
          $PlaylistItemsAnnotationComposer,
          $PlaylistItemsCreateCompanionBuilder,
          $PlaylistItemsUpdateCompanionBuilder,
          (PlaylistItemRow, $PlaylistItemsReferences),
          PlaylistItemRow,
          PrefetchHooks Function({bool playlistId, bool trackId})
        > {
  $PlaylistItemsTableManager(_$OxwaldDatabase db, PlaylistItems table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $PlaylistItemsFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $PlaylistItemsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $PlaylistItemsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> playlistId = const Value.absent(),
                Value<int> trackId = const Value.absent(),
                Value<String> pos = const Value.absent(),
              }) => PlaylistItemsCompanion(id: id, playlistId: playlistId, trackId: trackId, pos: pos),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int playlistId,
                required int trackId,
                required String pos,
              }) => PlaylistItemsCompanion.insert(id: id, playlistId: playlistId, trackId: trackId, pos: pos),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable<PlaylistItems, PlaylistItemRow>(table), $PlaylistItemsReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: ({playlistId = false, trackId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (playlistId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.playlistId,
                                referencedTable: $PlaylistItemsReferences._playlistIdTable(db),
                                referencedColumn: $PlaylistItemsReferences._playlistIdTable(db).id,
                              )
                              as T;
                    }
                    if (trackId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.trackId,
                                referencedTable: $PlaylistItemsReferences._trackIdTable(db),
                                referencedColumn: $PlaylistItemsReferences._trackIdTable(db).id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $PlaylistItemsProcessedTableManager =
    ProcessedTableManager<
      _$OxwaldDatabase,
      PlaylistItems,
      PlaylistItemRow,
      $PlaylistItemsFilterComposer,
      $PlaylistItemsOrderingComposer,
      $PlaylistItemsAnnotationComposer,
      $PlaylistItemsCreateCompanionBuilder,
      $PlaylistItemsUpdateCompanionBuilder,
      (PlaylistItemRow, $PlaylistItemsReferences),
      PlaylistItemRow,
      PrefetchHooks Function({bool playlistId, bool trackId})
    >;
typedef $BooksCreateCompanionBuilder =
    BooksCompanion Function({
      Value<int> id,
      required String title,
      Value<String> author,
      Value<int?> folderId,
      Value<String?> cover,
      required int totalMs,
      Value<double> speed,
      Value<BookStatus> status,
      Value<int> positionMs,
      Value<int> chapterIdx,
      required int updatedAt,
    });
typedef $BooksUpdateCompanionBuilder =
    BooksCompanion Function({
      Value<int> id,
      Value<String> title,
      Value<String> author,
      Value<int?> folderId,
      Value<String?> cover,
      Value<int> totalMs,
      Value<double> speed,
      Value<BookStatus> status,
      Value<int> positionMs,
      Value<int> chapterIdx,
      Value<int> updatedAt,
    });

final class $BooksReferences extends BaseReferences<_$OxwaldDatabase, Books, BookRow> {
  $BooksReferences(super.$_db, super.$_table, super.$_typedResult);

  static Folders _folderIdTable(_$OxwaldDatabase db) => db.folders.createAlias('book__folder_id__folder__id');

  $FoldersProcessedTableManager? get folderId {
    final $_column = $_itemColumn<int>('folder_id');
    if ($_column == null) return null;
    final manager = $FoldersTableManager($_db, $_db.folders).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_folderIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static MultiTypedResultKey<BookChapters, List<BookChapterRow>> _bookChaptersRefsTable(_$OxwaldDatabase db) =>
      MultiTypedResultKey.fromTable(db.bookChapters, aliasName: 'book__id__book_chapter__book_id');

  $BookChaptersProcessedTableManager get bookChaptersRefs {
    final manager = $BookChaptersTableManager(
      $_db,
      $_db.bookChapters,
    ).filter((f) => f.bookId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_bookChaptersRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<Bookmarks, List<BookmarkRow>> _bookmarksRefsTable(_$OxwaldDatabase db) =>
      MultiTypedResultKey.fromTable(db.bookmarks, aliasName: 'book__id__bookmark__book_id');

  $BookmarksProcessedTableManager get bookmarksRefs {
    final manager = $BookmarksTableManager(
      $_db,
      $_db.bookmarks,
    ).filter((f) => f.bookId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_bookmarksRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }
}

class $BooksFilterComposer extends Composer<_$OxwaldDatabase, Books> {
  $BooksFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get author =>
      $composableBuilder(column: $table.author, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get cover =>
      $composableBuilder(column: $table.cover, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get totalMs =>
      $composableBuilder(column: $table.totalMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get speed =>
      $composableBuilder(column: $table.speed, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<BookStatus, BookStatus, String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<int> get positionMs =>
      $composableBuilder(column: $table.positionMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get chapterIdx =>
      $composableBuilder(column: $table.chapterIdx, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  $FoldersFilterComposer get folderId {
    final $FoldersFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.folderId,
      referencedTable: $db.folders,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $FoldersFilterComposer(
            $db: $db,
            $table: $db.folders,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> bookChaptersRefs(Expression<bool> Function($BookChaptersFilterComposer f) f) {
    final $BookChaptersFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.bookChapters,
      getReferencedColumn: (t) => t.bookId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $BookChaptersFilterComposer(
            $db: $db,
            $table: $db.bookChapters,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> bookmarksRefs(Expression<bool> Function($BookmarksFilterComposer f) f) {
    final $BookmarksFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.bookmarks,
      getReferencedColumn: (t) => t.bookId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $BookmarksFilterComposer(
            $db: $db,
            $table: $db.bookmarks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $BooksOrderingComposer extends Composer<_$OxwaldDatabase, Books> {
  $BooksOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get author =>
      $composableBuilder(column: $table.author, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get cover =>
      $composableBuilder(column: $table.cover, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get totalMs =>
      $composableBuilder(column: $table.totalMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get speed =>
      $composableBuilder(column: $table.speed, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get positionMs =>
      $composableBuilder(column: $table.positionMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get chapterIdx =>
      $composableBuilder(column: $table.chapterIdx, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  $FoldersOrderingComposer get folderId {
    final $FoldersOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.folderId,
      referencedTable: $db.folders,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $FoldersOrderingComposer(
            $db: $db,
            $table: $db.folders,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $BooksAnnotationComposer extends Composer<_$OxwaldDatabase, Books> {
  $BooksAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title => $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get author => $composableBuilder(column: $table.author, builder: (column) => column);

  GeneratedColumn<String> get cover => $composableBuilder(column: $table.cover, builder: (column) => column);

  GeneratedColumn<int> get totalMs => $composableBuilder(column: $table.totalMs, builder: (column) => column);

  GeneratedColumn<double> get speed => $composableBuilder(column: $table.speed, builder: (column) => column);

  GeneratedColumnWithTypeConverter<BookStatus, String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get positionMs => $composableBuilder(column: $table.positionMs, builder: (column) => column);

  GeneratedColumn<int> get chapterIdx => $composableBuilder(column: $table.chapterIdx, builder: (column) => column);

  GeneratedColumn<int> get updatedAt => $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $FoldersAnnotationComposer get folderId {
    final $FoldersAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.folderId,
      referencedTable: $db.folders,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $FoldersAnnotationComposer(
            $db: $db,
            $table: $db.folders,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> bookChaptersRefs<T extends Object>(Expression<T> Function($BookChaptersAnnotationComposer a) f) {
    final $BookChaptersAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.bookChapters,
      getReferencedColumn: (t) => t.bookId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $BookChaptersAnnotationComposer(
            $db: $db,
            $table: $db.bookChapters,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> bookmarksRefs<T extends Object>(Expression<T> Function($BookmarksAnnotationComposer a) f) {
    final $BookmarksAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.bookmarks,
      getReferencedColumn: (t) => t.bookId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $BookmarksAnnotationComposer(
            $db: $db,
            $table: $db.bookmarks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $BooksTableManager
    extends
        RootTableManager<
          _$OxwaldDatabase,
          Books,
          BookRow,
          $BooksFilterComposer,
          $BooksOrderingComposer,
          $BooksAnnotationComposer,
          $BooksCreateCompanionBuilder,
          $BooksUpdateCompanionBuilder,
          (BookRow, $BooksReferences),
          BookRow,
          PrefetchHooks Function({bool folderId, bool bookChaptersRefs, bool bookmarksRefs})
        > {
  $BooksTableManager(_$OxwaldDatabase db, Books table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $BooksFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $BooksOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $BooksAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> author = const Value.absent(),
                Value<int?> folderId = const Value.absent(),
                Value<String?> cover = const Value.absent(),
                Value<int> totalMs = const Value.absent(),
                Value<double> speed = const Value.absent(),
                Value<BookStatus> status = const Value.absent(),
                Value<int> positionMs = const Value.absent(),
                Value<int> chapterIdx = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
              }) => BooksCompanion(
                id: id,
                title: title,
                author: author,
                folderId: folderId,
                cover: cover,
                totalMs: totalMs,
                speed: speed,
                status: status,
                positionMs: positionMs,
                chapterIdx: chapterIdx,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String title,
                Value<String> author = const Value.absent(),
                Value<int?> folderId = const Value.absent(),
                Value<String?> cover = const Value.absent(),
                required int totalMs,
                Value<double> speed = const Value.absent(),
                Value<BookStatus> status = const Value.absent(),
                Value<int> positionMs = const Value.absent(),
                Value<int> chapterIdx = const Value.absent(),
                required int updatedAt,
              }) => BooksCompanion.insert(
                id: id,
                title: title,
                author: author,
                folderId: folderId,
                cover: cover,
                totalMs: totalMs,
                speed: speed,
                status: status,
                positionMs: positionMs,
                chapterIdx: chapterIdx,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) =>
              p0.map((e) => (e.readTable<Books, BookRow>(table), $BooksReferences(db, table, e))).toList(),
          prefetchHooksCallback: ({folderId = false, bookChaptersRefs = false, bookmarksRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (bookChaptersRefs) db.bookChapters, if (bookmarksRefs) db.bookmarks],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (folderId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.folderId,
                                referencedTable: $BooksReferences._folderIdTable(db),
                                referencedColumn: $BooksReferences._folderIdTable(db).id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (bookChaptersRefs)
                    await $_getPrefetchedDataByColumns<BookRow, Books, BookChapterRow, BookChapters>(
                      currentTable: table,
                      referencedTable: $BooksReferences._bookChaptersRefsTable(db),
                      managerFromTypedResult: (p0) => $BooksReferences(db, table, p0).bookChaptersRefs,
                      currentColumn: 'id',
                      referencedColumn: 'book_id',
                      typedResults: items,
                    ),
                  if (bookmarksRefs)
                    await $_getPrefetchedDataByColumns<BookRow, Books, BookmarkRow, Bookmarks>(
                      currentTable: table,
                      referencedTable: $BooksReferences._bookmarksRefsTable(db),
                      managerFromTypedResult: (p0) => $BooksReferences(db, table, p0).bookmarksRefs,
                      currentColumn: 'id',
                      referencedColumn: 'book_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $BooksProcessedTableManager =
    ProcessedTableManager<
      _$OxwaldDatabase,
      Books,
      BookRow,
      $BooksFilterComposer,
      $BooksOrderingComposer,
      $BooksAnnotationComposer,
      $BooksCreateCompanionBuilder,
      $BooksUpdateCompanionBuilder,
      (BookRow, $BooksReferences),
      BookRow,
      PrefetchHooks Function({bool folderId, bool bookChaptersRefs, bool bookmarksRefs})
    >;
typedef $BookChaptersCreateCompanionBuilder =
    BookChaptersCompanion Function({
      required int bookId,
      required int idx,
      required String title,
      Value<int?> trackId,
      required int startMs,
      required int endMs,
      Value<int> rowid,
    });
typedef $BookChaptersUpdateCompanionBuilder =
    BookChaptersCompanion Function({
      Value<int> bookId,
      Value<int> idx,
      Value<String> title,
      Value<int?> trackId,
      Value<int> startMs,
      Value<int> endMs,
      Value<int> rowid,
    });

final class $BookChaptersReferences extends BaseReferences<_$OxwaldDatabase, BookChapters, BookChapterRow> {
  $BookChaptersReferences(super.$_db, super.$_table, super.$_typedResult);

  static Books _bookIdTable(_$OxwaldDatabase db) => db.books.createAlias('book_chapter__book_id__book__id');

  $BooksProcessedTableManager get bookId {
    final $_column = $_itemColumn<int>('book_id')!;

    final manager = $BooksTableManager($_db, $_db.books).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_bookIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static Tracks _trackIdTable(_$OxwaldDatabase db) => db.tracks.createAlias('book_chapter__track_id__track__id');

  $TracksProcessedTableManager? get trackId {
    final $_column = $_itemColumn<int>('track_id');
    if ($_column == null) return null;
    final manager = $TracksTableManager($_db, $_db.tracks).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_trackIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $BookChaptersFilterComposer extends Composer<_$OxwaldDatabase, BookChapters> {
  $BookChaptersFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get idx => $composableBuilder(column: $table.idx, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get startMs =>
      $composableBuilder(column: $table.startMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get endMs => $composableBuilder(column: $table.endMs, builder: (column) => ColumnFilters(column));

  $BooksFilterComposer get bookId {
    final $BooksFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $BooksFilterComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $TracksFilterComposer get trackId {
    final $TracksFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksFilterComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $BookChaptersOrderingComposer extends Composer<_$OxwaldDatabase, BookChapters> {
  $BookChaptersOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get idx => $composableBuilder(column: $table.idx, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get startMs =>
      $composableBuilder(column: $table.startMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get endMs =>
      $composableBuilder(column: $table.endMs, builder: (column) => ColumnOrderings(column));

  $BooksOrderingComposer get bookId {
    final $BooksOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $BooksOrderingComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $TracksOrderingComposer get trackId {
    final $TracksOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksOrderingComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $BookChaptersAnnotationComposer extends Composer<_$OxwaldDatabase, BookChapters> {
  $BookChaptersAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get idx => $composableBuilder(column: $table.idx, builder: (column) => column);

  GeneratedColumn<String> get title => $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<int> get startMs => $composableBuilder(column: $table.startMs, builder: (column) => column);

  GeneratedColumn<int> get endMs => $composableBuilder(column: $table.endMs, builder: (column) => column);

  $BooksAnnotationComposer get bookId {
    final $BooksAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $BooksAnnotationComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $TracksAnnotationComposer get trackId {
    final $TracksAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $TracksAnnotationComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $BookChaptersTableManager
    extends
        RootTableManager<
          _$OxwaldDatabase,
          BookChapters,
          BookChapterRow,
          $BookChaptersFilterComposer,
          $BookChaptersOrderingComposer,
          $BookChaptersAnnotationComposer,
          $BookChaptersCreateCompanionBuilder,
          $BookChaptersUpdateCompanionBuilder,
          (BookChapterRow, $BookChaptersReferences),
          BookChapterRow,
          PrefetchHooks Function({bool bookId, bool trackId})
        > {
  $BookChaptersTableManager(_$OxwaldDatabase db, BookChapters table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $BookChaptersFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $BookChaptersOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $BookChaptersAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> bookId = const Value.absent(),
                Value<int> idx = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<int?> trackId = const Value.absent(),
                Value<int> startMs = const Value.absent(),
                Value<int> endMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BookChaptersCompanion(
                bookId: bookId,
                idx: idx,
                title: title,
                trackId: trackId,
                startMs: startMs,
                endMs: endMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int bookId,
                required int idx,
                required String title,
                Value<int?> trackId = const Value.absent(),
                required int startMs,
                required int endMs,
                Value<int> rowid = const Value.absent(),
              }) => BookChaptersCompanion.insert(
                bookId: bookId,
                idx: idx,
                title: title,
                trackId: trackId,
                startMs: startMs,
                endMs: endMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable<BookChapters, BookChapterRow>(table), $BookChaptersReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: ({bookId = false, trackId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (bookId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.bookId,
                                referencedTable: $BookChaptersReferences._bookIdTable(db),
                                referencedColumn: $BookChaptersReferences._bookIdTable(db).id,
                              )
                              as T;
                    }
                    if (trackId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.trackId,
                                referencedTable: $BookChaptersReferences._trackIdTable(db),
                                referencedColumn: $BookChaptersReferences._trackIdTable(db).id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $BookChaptersProcessedTableManager =
    ProcessedTableManager<
      _$OxwaldDatabase,
      BookChapters,
      BookChapterRow,
      $BookChaptersFilterComposer,
      $BookChaptersOrderingComposer,
      $BookChaptersAnnotationComposer,
      $BookChaptersCreateCompanionBuilder,
      $BookChaptersUpdateCompanionBuilder,
      (BookChapterRow, $BookChaptersReferences),
      BookChapterRow,
      PrefetchHooks Function({bool bookId, bool trackId})
    >;
typedef $BookmarksCreateCompanionBuilder =
    BookmarksCompanion Function({
      Value<int> id,
      required int bookId,
      required int positionMs,
      Value<String> note,
      required int createdAt,
    });
typedef $BookmarksUpdateCompanionBuilder =
    BookmarksCompanion Function({
      Value<int> id,
      Value<int> bookId,
      Value<int> positionMs,
      Value<String> note,
      Value<int> createdAt,
    });

final class $BookmarksReferences extends BaseReferences<_$OxwaldDatabase, Bookmarks, BookmarkRow> {
  $BookmarksReferences(super.$_db, super.$_table, super.$_typedResult);

  static Books _bookIdTable(_$OxwaldDatabase db) => db.books.createAlias('bookmark__book_id__book__id');

  $BooksProcessedTableManager get bookId {
    final $_column = $_itemColumn<int>('book_id')!;

    final manager = $BooksTableManager($_db, $_db.books).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_bookIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $BookmarksFilterComposer extends Composer<_$OxwaldDatabase, Bookmarks> {
  $BookmarksFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get positionMs =>
      $composableBuilder(column: $table.positionMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get note => $composableBuilder(column: $table.note, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnFilters(column));

  $BooksFilterComposer get bookId {
    final $BooksFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $BooksFilterComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $BookmarksOrderingComposer extends Composer<_$OxwaldDatabase, Bookmarks> {
  $BookmarksOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get positionMs =>
      $composableBuilder(column: $table.positionMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  $BooksOrderingComposer get bookId {
    final $BooksOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $BooksOrderingComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $BookmarksAnnotationComposer extends Composer<_$OxwaldDatabase, Bookmarks> {
  $BookmarksAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get positionMs => $composableBuilder(column: $table.positionMs, builder: (column) => column);

  GeneratedColumn<String> get note => $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<int> get createdAt => $composableBuilder(column: $table.createdAt, builder: (column) => column);

  $BooksAnnotationComposer get bookId {
    final $BooksAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $BooksAnnotationComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $BookmarksTableManager
    extends
        RootTableManager<
          _$OxwaldDatabase,
          Bookmarks,
          BookmarkRow,
          $BookmarksFilterComposer,
          $BookmarksOrderingComposer,
          $BookmarksAnnotationComposer,
          $BookmarksCreateCompanionBuilder,
          $BookmarksUpdateCompanionBuilder,
          (BookmarkRow, $BookmarksReferences),
          BookmarkRow,
          PrefetchHooks Function({bool bookId})
        > {
  $BookmarksTableManager(_$OxwaldDatabase db, Bookmarks table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $BookmarksFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $BookmarksOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $BookmarksAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> bookId = const Value.absent(),
                Value<int> positionMs = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
              }) =>
                  BookmarksCompanion(id: id, bookId: bookId, positionMs: positionMs, note: note, createdAt: createdAt),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int bookId,
                required int positionMs,
                Value<String> note = const Value.absent(),
                required int createdAt,
              }) => BookmarksCompanion.insert(
                id: id,
                bookId: bookId,
                positionMs: positionMs,
                note: note,
                createdAt: createdAt,
              ),
          withReferenceMapper: (p0) =>
              p0.map((e) => (e.readTable<Bookmarks, BookmarkRow>(table), $BookmarksReferences(db, table, e))).toList(),
          prefetchHooksCallback: ({bookId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (bookId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.bookId,
                                referencedTable: $BookmarksReferences._bookIdTable(db),
                                referencedColumn: $BookmarksReferences._bookIdTable(db).id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $BookmarksProcessedTableManager =
    ProcessedTableManager<
      _$OxwaldDatabase,
      Bookmarks,
      BookmarkRow,
      $BookmarksFilterComposer,
      $BookmarksOrderingComposer,
      $BookmarksAnnotationComposer,
      $BookmarksCreateCompanionBuilder,
      $BookmarksUpdateCompanionBuilder,
      (BookmarkRow, $BookmarksReferences),
      BookmarkRow,
      PrefetchHooks Function({bool bookId})
    >;
typedef $QueueStatesCreateCompanionBuilder =
    QueueStatesCompanion Function({
      Value<int> id,
      required String itemsJson,
      Value<String?> shuffleItemsJson,
      required int currentIdx,
      Value<String?> seedsJson,
      Value<int?> seenUntil,
      required String modesJson,
      required int positionMs,
    });
typedef $QueueStatesUpdateCompanionBuilder =
    QueueStatesCompanion Function({
      Value<int> id,
      Value<String> itemsJson,
      Value<String?> shuffleItemsJson,
      Value<int> currentIdx,
      Value<String?> seedsJson,
      Value<int?> seenUntil,
      Value<String> modesJson,
      Value<int> positionMs,
    });

class $QueueStatesFilterComposer extends Composer<_$OxwaldDatabase, QueueStates> {
  $QueueStatesFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get itemsJson =>
      $composableBuilder(column: $table.itemsJson, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get shuffleItemsJson =>
      $composableBuilder(column: $table.shuffleItemsJson, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get currentIdx =>
      $composableBuilder(column: $table.currentIdx, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get seedsJson =>
      $composableBuilder(column: $table.seedsJson, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get seenUntil =>
      $composableBuilder(column: $table.seenUntil, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get modesJson =>
      $composableBuilder(column: $table.modesJson, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get positionMs =>
      $composableBuilder(column: $table.positionMs, builder: (column) => ColumnFilters(column));
}

class $QueueStatesOrderingComposer extends Composer<_$OxwaldDatabase, QueueStates> {
  $QueueStatesOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get itemsJson =>
      $composableBuilder(column: $table.itemsJson, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get shuffleItemsJson =>
      $composableBuilder(column: $table.shuffleItemsJson, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get currentIdx =>
      $composableBuilder(column: $table.currentIdx, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get seedsJson =>
      $composableBuilder(column: $table.seedsJson, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get seenUntil =>
      $composableBuilder(column: $table.seenUntil, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get modesJson =>
      $composableBuilder(column: $table.modesJson, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get positionMs =>
      $composableBuilder(column: $table.positionMs, builder: (column) => ColumnOrderings(column));
}

class $QueueStatesAnnotationComposer extends Composer<_$OxwaldDatabase, QueueStates> {
  $QueueStatesAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get itemsJson => $composableBuilder(column: $table.itemsJson, builder: (column) => column);

  GeneratedColumn<String> get shuffleItemsJson =>
      $composableBuilder(column: $table.shuffleItemsJson, builder: (column) => column);

  GeneratedColumn<int> get currentIdx => $composableBuilder(column: $table.currentIdx, builder: (column) => column);

  GeneratedColumn<String> get seedsJson => $composableBuilder(column: $table.seedsJson, builder: (column) => column);

  GeneratedColumn<int> get seenUntil => $composableBuilder(column: $table.seenUntil, builder: (column) => column);

  GeneratedColumn<String> get modesJson => $composableBuilder(column: $table.modesJson, builder: (column) => column);

  GeneratedColumn<int> get positionMs => $composableBuilder(column: $table.positionMs, builder: (column) => column);
}

class $QueueStatesTableManager
    extends
        RootTableManager<
          _$OxwaldDatabase,
          QueueStates,
          QueueStateRow,
          $QueueStatesFilterComposer,
          $QueueStatesOrderingComposer,
          $QueueStatesAnnotationComposer,
          $QueueStatesCreateCompanionBuilder,
          $QueueStatesUpdateCompanionBuilder,
          (QueueStateRow, BaseReferences<_$OxwaldDatabase, QueueStates, QueueStateRow>),
          QueueStateRow,
          PrefetchHooks Function()
        > {
  $QueueStatesTableManager(_$OxwaldDatabase db, QueueStates table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $QueueStatesFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $QueueStatesOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $QueueStatesAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> itemsJson = const Value.absent(),
                Value<String?> shuffleItemsJson = const Value.absent(),
                Value<int> currentIdx = const Value.absent(),
                Value<String?> seedsJson = const Value.absent(),
                Value<int?> seenUntil = const Value.absent(),
                Value<String> modesJson = const Value.absent(),
                Value<int> positionMs = const Value.absent(),
              }) => QueueStatesCompanion(
                id: id,
                itemsJson: itemsJson,
                shuffleItemsJson: shuffleItemsJson,
                currentIdx: currentIdx,
                seedsJson: seedsJson,
                seenUntil: seenUntil,
                modesJson: modesJson,
                positionMs: positionMs,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String itemsJson,
                Value<String?> shuffleItemsJson = const Value.absent(),
                required int currentIdx,
                Value<String?> seedsJson = const Value.absent(),
                Value<int?> seenUntil = const Value.absent(),
                required String modesJson,
                required int positionMs,
              }) => QueueStatesCompanion.insert(
                id: id,
                itemsJson: itemsJson,
                shuffleItemsJson: shuffleItemsJson,
                currentIdx: currentIdx,
                seedsJson: seedsJson,
                seenUntil: seenUntil,
                modesJson: modesJson,
                positionMs: positionMs,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<QueueStates, QueueStateRow>(table),
                  BaseReferences<_$OxwaldDatabase, QueueStates, QueueStateRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $QueueStatesProcessedTableManager =
    ProcessedTableManager<
      _$OxwaldDatabase,
      QueueStates,
      QueueStateRow,
      $QueueStatesFilterComposer,
      $QueueStatesOrderingComposer,
      $QueueStatesAnnotationComposer,
      $QueueStatesCreateCompanionBuilder,
      $QueueStatesUpdateCompanionBuilder,
      (QueueStateRow, BaseReferences<_$OxwaldDatabase, QueueStates, QueueStateRow>),
      QueueStateRow,
      PrefetchHooks Function()
    >;
typedef $TagBackupsCreateCompanionBuilder =
    TagBackupsCompanion Function({
      required String batchId,
      required int trackId,
      required String oldTagsJson,
      required int createdAt,
      Value<int> rowid,
    });
typedef $TagBackupsUpdateCompanionBuilder =
    TagBackupsCompanion Function({
      Value<String> batchId,
      Value<int> trackId,
      Value<String> oldTagsJson,
      Value<int> createdAt,
      Value<int> rowid,
    });

class $TagBackupsFilterComposer extends Composer<_$OxwaldDatabase, TagBackups> {
  $TagBackupsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get batchId =>
      $composableBuilder(column: $table.batchId, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get trackId =>
      $composableBuilder(column: $table.trackId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get oldTagsJson =>
      $composableBuilder(column: $table.oldTagsJson, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnFilters(column));
}

class $TagBackupsOrderingComposer extends Composer<_$OxwaldDatabase, TagBackups> {
  $TagBackupsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get batchId =>
      $composableBuilder(column: $table.batchId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get trackId =>
      $composableBuilder(column: $table.trackId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get oldTagsJson =>
      $composableBuilder(column: $table.oldTagsJson, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => ColumnOrderings(column));
}

class $TagBackupsAnnotationComposer extends Composer<_$OxwaldDatabase, TagBackups> {
  $TagBackupsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get batchId => $composableBuilder(column: $table.batchId, builder: (column) => column);

  GeneratedColumn<int> get trackId => $composableBuilder(column: $table.trackId, builder: (column) => column);

  GeneratedColumn<String> get oldTagsJson =>
      $composableBuilder(column: $table.oldTagsJson, builder: (column) => column);

  GeneratedColumn<int> get createdAt => $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $TagBackupsTableManager
    extends
        RootTableManager<
          _$OxwaldDatabase,
          TagBackups,
          TagBackupRow,
          $TagBackupsFilterComposer,
          $TagBackupsOrderingComposer,
          $TagBackupsAnnotationComposer,
          $TagBackupsCreateCompanionBuilder,
          $TagBackupsUpdateCompanionBuilder,
          (TagBackupRow, BaseReferences<_$OxwaldDatabase, TagBackups, TagBackupRow>),
          TagBackupRow,
          PrefetchHooks Function()
        > {
  $TagBackupsTableManager(_$OxwaldDatabase db, TagBackups table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $TagBackupsFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $TagBackupsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $TagBackupsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> batchId = const Value.absent(),
                Value<int> trackId = const Value.absent(),
                Value<String> oldTagsJson = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TagBackupsCompanion(
                batchId: batchId,
                trackId: trackId,
                oldTagsJson: oldTagsJson,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String batchId,
                required int trackId,
                required String oldTagsJson,
                required int createdAt,
                Value<int> rowid = const Value.absent(),
              }) => TagBackupsCompanion.insert(
                batchId: batchId,
                trackId: trackId,
                oldTagsJson: oldTagsJson,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<TagBackups, TagBackupRow>(table),
                  BaseReferences<_$OxwaldDatabase, TagBackups, TagBackupRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $TagBackupsProcessedTableManager =
    ProcessedTableManager<
      _$OxwaldDatabase,
      TagBackups,
      TagBackupRow,
      $TagBackupsFilterComposer,
      $TagBackupsOrderingComposer,
      $TagBackupsAnnotationComposer,
      $TagBackupsCreateCompanionBuilder,
      $TagBackupsUpdateCompanionBuilder,
      (TagBackupRow, BaseReferences<_$OxwaldDatabase, TagBackups, TagBackupRow>),
      TagBackupRow,
      PrefetchHooks Function()
    >;
typedef $DownloadCacheCreateCompanionBuilder =
    DownloadCacheCompanion Function({
      required String key,
      required String json,
      required int fetchedAt,
      Value<int> rowid,
    });
typedef $DownloadCacheUpdateCompanionBuilder =
    DownloadCacheCompanion Function({Value<String> key, Value<String> json, Value<int> fetchedAt, Value<int> rowid});

class $DownloadCacheFilterComposer extends Composer<_$OxwaldDatabase, DownloadCache> {
  $DownloadCacheFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(column: $table.key, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get json => $composableBuilder(column: $table.json, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => ColumnFilters(column));
}

class $DownloadCacheOrderingComposer extends Composer<_$OxwaldDatabase, DownloadCache> {
  $DownloadCacheOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get json =>
      $composableBuilder(column: $table.json, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => ColumnOrderings(column));
}

class $DownloadCacheAnnotationComposer extends Composer<_$OxwaldDatabase, DownloadCache> {
  $DownloadCacheAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key => $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get json => $composableBuilder(column: $table.json, builder: (column) => column);

  GeneratedColumn<int> get fetchedAt => $composableBuilder(column: $table.fetchedAt, builder: (column) => column);
}

class $DownloadCacheTableManager
    extends
        RootTableManager<
          _$OxwaldDatabase,
          DownloadCache,
          DownloadCacheRow,
          $DownloadCacheFilterComposer,
          $DownloadCacheOrderingComposer,
          $DownloadCacheAnnotationComposer,
          $DownloadCacheCreateCompanionBuilder,
          $DownloadCacheUpdateCompanionBuilder,
          (DownloadCacheRow, BaseReferences<_$OxwaldDatabase, DownloadCache, DownloadCacheRow>),
          DownloadCacheRow,
          PrefetchHooks Function()
        > {
  $DownloadCacheTableManager(_$OxwaldDatabase db, DownloadCache table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $DownloadCacheFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $DownloadCacheOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $DownloadCacheAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> json = const Value.absent(),
                Value<int> fetchedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DownloadCacheCompanion(key: key, json: json, fetchedAt: fetchedAt, rowid: rowid),
          createCompanionCallback:
              ({
                required String key,
                required String json,
                required int fetchedAt,
                Value<int> rowid = const Value.absent(),
              }) => DownloadCacheCompanion.insert(key: key, json: json, fetchedAt: fetchedAt, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<DownloadCache, DownloadCacheRow>(table),
                  BaseReferences<_$OxwaldDatabase, DownloadCache, DownloadCacheRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $DownloadCacheProcessedTableManager =
    ProcessedTableManager<
      _$OxwaldDatabase,
      DownloadCache,
      DownloadCacheRow,
      $DownloadCacheFilterComposer,
      $DownloadCacheOrderingComposer,
      $DownloadCacheAnnotationComposer,
      $DownloadCacheCreateCompanionBuilder,
      $DownloadCacheUpdateCompanionBuilder,
      (DownloadCacheRow, BaseReferences<_$OxwaldDatabase, DownloadCache, DownloadCacheRow>),
      DownloadCacheRow,
      PrefetchHooks Function()
    >;
typedef $SettingsCreateCompanionBuilder =
    SettingsCompanion Function({required String key, required String value, Value<int> rowid});
typedef $SettingsUpdateCompanionBuilder =
    SettingsCompanion Function({Value<String> key, Value<String> value, Value<int> rowid});

class $SettingsFilterComposer extends Composer<_$OxwaldDatabase, Settings> {
  $SettingsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(column: $table.key, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => ColumnFilters(column));
}

class $SettingsOrderingComposer extends Composer<_$OxwaldDatabase, Settings> {
  $SettingsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => ColumnOrderings(column));
}

class $SettingsAnnotationComposer extends Composer<_$OxwaldDatabase, Settings> {
  $SettingsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key => $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value => $composableBuilder(column: $table.value, builder: (column) => column);
}

class $SettingsTableManager
    extends
        RootTableManager<
          _$OxwaldDatabase,
          Settings,
          SettingRow,
          $SettingsFilterComposer,
          $SettingsOrderingComposer,
          $SettingsAnnotationComposer,
          $SettingsCreateCompanionBuilder,
          $SettingsUpdateCompanionBuilder,
          (SettingRow, BaseReferences<_$OxwaldDatabase, Settings, SettingRow>),
          SettingRow,
          PrefetchHooks Function()
        > {
  $SettingsTableManager(_$OxwaldDatabase db, Settings table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $SettingsFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $SettingsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $SettingsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SettingsCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback:
              ({required String key, required String value, Value<int> rowid = const Value.absent()}) =>
                  SettingsCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Settings, SettingRow>(table),
                  BaseReferences<_$OxwaldDatabase, Settings, SettingRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $SettingsProcessedTableManager =
    ProcessedTableManager<
      _$OxwaldDatabase,
      Settings,
      SettingRow,
      $SettingsFilterComposer,
      $SettingsOrderingComposer,
      $SettingsAnnotationComposer,
      $SettingsCreateCompanionBuilder,
      $SettingsUpdateCompanionBuilder,
      (SettingRow, BaseReferences<_$OxwaldDatabase, Settings, SettingRow>),
      SettingRow,
      PrefetchHooks Function()
    >;

class $OxwaldDatabaseManager {
  final _$OxwaldDatabase _db;
  $OxwaldDatabaseManager(this._db);
  $FoldersTableManager get folders => $FoldersTableManager(_db, _db.folders);
  $TracksTableManager get tracks => $TracksTableManager(_db, _db.tracks);
  $EmbeddingsTableManager get embeddings => $EmbeddingsTableManager(_db, _db.embeddings);
  $PlayEventsTableManager get playEvents => $PlayEventsTableManager(_db, _db.playEvents);
  $TrackStatsTableManager get trackStats => $TrackStatsTableManager(_db, _db.trackStats);
  $PlaylistsTableManager get playlists => $PlaylistsTableManager(_db, _db.playlists);
  $PlaylistItemsTableManager get playlistItems => $PlaylistItemsTableManager(_db, _db.playlistItems);
  $BooksTableManager get books => $BooksTableManager(_db, _db.books);
  $BookChaptersTableManager get bookChapters => $BookChaptersTableManager(_db, _db.bookChapters);
  $BookmarksTableManager get bookmarks => $BookmarksTableManager(_db, _db.bookmarks);
  $QueueStatesTableManager get queueStates => $QueueStatesTableManager(_db, _db.queueStates);
  $TagBackupsTableManager get tagBackups => $TagBackupsTableManager(_db, _db.tagBackups);
  $DownloadCacheTableManager get downloadCache => $DownloadCacheTableManager(_db, _db.downloadCache);
  $SettingsTableManager get settings => $SettingsTableManager(_db, _db.settings);
}
