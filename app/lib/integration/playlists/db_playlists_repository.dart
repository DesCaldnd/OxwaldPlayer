import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show TableInfo, TableUpdateQuery;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart'
    show AutoRule, FileSystemPort, embeddedCoverRef, selectPlaylistCover;

import '../../domain/playlists.dart';
import '../library/io_file_system.dart';

/// Prefix of a cover ref for an embedded picture: `embedded:<track path>` (the resolver extracts it from the file).
const embeddedCoverPrefix = '$embeddedCoverRef:';

/// [PlaylistFileWriter] over `dart:io` (creates missing directories, UTF-8).
class IoPlaylistFileWriter implements PlaylistFileWriter {
  const IoPlaylistFileWriter();

  @override
  Future<void> writeString(String path, String content) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsString(content, flush: true);
  }
}

/// [PlaylistsRepository] over [PlaylistService] and `PlaylistsDao`.
///
/// Autoplaylists are ensured once when [watchPlaylists] starts and evaluated on demand; their streams re-emit when
/// tracks, stats, plays, embeddings or the playlist rows change.
class DbPlaylistsRepository implements PlaylistsRepository {
  DbPlaylistsRepository(
    this._db, {
    PlaylistService? service,
    MoodProfileSource? moods,
    FileSystemPort fileSystem = const IoFileSystem(),
  }) : _fs = fileSystem,
       _service = service ?? PlaylistService(_db, writer: const IoPlaylistFileWriter(), moods: moods);

  final OxwaldDatabase _db;
  final PlaylistService _service;
  final FileSystemPort _fs;
  Future<void>? _ensured;

  PlaylistsDao get _dao => _db.playlistsDao;

  Future<void> _ensureAuto() => _ensured ??= _service.ensureAutoPlaylists().then<void>((_) {});

  List<TableInfo> get _autoTables => [
    _db.playlists,
    _db.playlistItems,
    _db.tracks,
    _db.trackStats,
    _db.playEvents,
    _db.embeddings,
  ];

  /// Emits `compute()` once [prepare] is done and again after every write to [tables]; computations never overlap.
  Stream<T> _live<T>(List<TableInfo> tables, Future<T> Function() compute, {Future<void> Function()? prepare}) {
    late final StreamController<T> controller;
    StreamSubscription<void>? sub;
    var running = false, dirty = false;

    Future<void> run() async {
      if (running) {
        dirty = true;
        return;
      }
      running = true;
      try {
        do {
          dirty = false;
          final value = await compute();
          if (!controller.isClosed) controller.add(value);
        } while (dirty && !controller.isClosed);
      } on Object catch (e, st) {
        if (!controller.isClosed) controller.addError(e, st);
      } finally {
        running = false;
      }
    }

    controller = StreamController<T>(
      onListen: () async {
        try {
          await prepare?.call();
        } on Object catch (e, st) {
          controller.addError(e, st);
        }
        if (controller.isClosed) return;
        sub = _db.tableUpdates(TableUpdateQuery.onAllTables(tables)).listen((_) => run());
        unawaited(run());
      },
      onCancel: () => sub?.cancel(),
    );
    return controller.stream;
  }

  // ----------------------------------------------------------------- watch

  @override
  Stream<List<PlaylistSummary>> watchPlaylists() => _live(_autoTables, _summaries, prepare: _ensureAuto);

  Future<List<PlaylistSummary>> _summaries() async {
    final autos = <(int, PlaylistSummary)>[], manual = <PlaylistSummary>[];
    for (final row in await _dao.all()) {
      final kind = row.isAuto ? AutoRule.decode(row.rule)?.kind : null;
      if (row.isAuto && kind == null) continue;
      final tracks = await _service.tracksOf(row.id);
      var total = 0;
      for (final t in tracks) {
        total += t.durationMs;
      }
      final s = PlaylistSummary(
        id: row.id,
        name: row.name,
        isAuto: row.isAuto,
        autoKind: kind,
        trackCount: tracks.length,
        totalMs: total,
        coverRefs: selectPlaylistCover(tracks.map(_withCoverPath)).refs,
        customCover: row.cover == null || row.cover!.isEmpty ? null : row.cover,
      );
      if (kind != null) {
        autos.add((kind.index, s));
      } else {
        manual.add(s);
      }
    }
    autos.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final a in autos) a.$2, ...manual];
  }

  /// Gives an embedded cover a per-track ref so distinct files stay distinct and the resolver knows the file.
  static Track _withCoverPath(Track t) =>
      t.coverRef == embeddedCoverRef ? t.copyWith(coverRef: '$embeddedCoverPrefix${t.path}') : t;

  @override
  Stream<List<PlaylistTrack>> watchTracks(int playlistId) async* {
    final row = await _dao.byId(playlistId);
    if (row != null && row.isAuto) {
      yield* _live(_autoTables, () async {
        final tracks = await _service.tracksOf(playlistId);
        return [for (final t in tracks) PlaylistTrack(track: t)];
      });
    } else {
      yield* _dao
          .watchEntries(playlistId)
          .map((e) => [for (final x in e) PlaylistTrack(track: x.track, itemId: x.item.id)]);
    }
  }

  // ---------------------------------------------------------------- mutate

  @override
  Future<int> create(String name, {List<int> trackIds = const []}) => _service.createFromTracks(name, trackIds);

  @override
  Future<void> rename(int playlistId, String name) => _dao.rename(playlistId, name);

  @override
  Future<void> delete(int playlistId) => _dao.deletePlaylist(playlistId);

  @override
  Future<void> setCover(int playlistId, String? path) =>
      _dao.setCover(playlistId, path == null || path.isEmpty ? null : path);

  @override
  Future<PlaylistAddOutcome> addTracks(
    int playlistId,
    List<int> trackIds, {
    PlaylistDuplicatePolicy policy = PlaylistDuplicatePolicy.ask,
  }) async {
    final r = await _service.addWithDuplicateCheck(
      playlistId,
      trackIds,
      policy: switch (policy) {
        PlaylistDuplicatePolicy.ask => DuplicatePolicy.ask,
        PlaylistDuplicatePolicy.skipDuplicates => DuplicatePolicy.skipDuplicates,
        PlaylistDuplicatePolicy.addAll => DuplicatePolicy.addAll,
      },
    );
    return PlaylistAddOutcome(check: r.check, addedTrackIds: r.addedTrackIds);
  }

  @override
  Future<void> move(int playlistId, int itemId, {int? afterItemId, int? beforeItemId}) =>
      _dao.moveItem(itemId, afterItemId: afterItemId, beforeItemId: beforeItemId);

  @override
  Future<void> removeItems(int playlistId, List<int> itemIds) async {
    await _dao.removeItems(itemIds);
  }

  @override
  Future<PlaylistImportResult> importM3u(String path) async {
    final r = await _service.importM3uFile(path, _fs);
    return PlaylistImportResult(
      playlistId: r.playlistId,
      name: r.name,
      added: r.added,
      unresolved: r.unresolved.length,
    );
  }

  @override
  Future<String> exportM3u(int playlistId, String dir) => _service.exportM3u(playlistId, dir);
}
