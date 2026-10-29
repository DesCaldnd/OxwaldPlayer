import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:oxwald_app/domain/playlists.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_core/oxwald_core.dart';

/// One recorded call on [FakePlaylistsRepository].
class PlaylistsCall {
  const PlaylistsCall(this.method, [this.args = const {}]);

  final String method;
  final Map<String, Object?> args;

  @override
  String toString() => 'PlaylistsCall($method, $args)';
}

/// In-memory [PlaylistsRepository]: playlists over [tracks] that tests seed and the UI changes;
/// every mutating call is recorded in [calls]. Set [failWith] to make mutating calls throw.
class FakePlaylistsRepository implements PlaylistsRepository {
  FakePlaylistsRepository({Iterable<Track> tracks = const []}) {
    for (final t in tracks) {
      this.tracks[t.id] = t;
    }
  }

  /// Library the playlists draw from.
  final Map<int, Track> tracks = {};

  final List<PlaylistsCall> calls = [];

  /// Thrown by every mutating call while set.
  Object? failWith;

  /// Returned by [importM3u] (`playlistId` is replaced by a freshly created playlist).
  int importAdded = 3;
  int importUnresolved = 1;

  final Map<int, _Entry> _byId = {};
  int _nextId = 1;
  int _nextItem = 1;
  final _changes = StreamController<void>.broadcast(sync: true);

  List<PlaylistsCall> callsOf(String method) => calls.where((c) => c.method == method).toList();

  /// Seeds a playlist; returns its id.
  int seed(
    String name, {
    List<int> trackIds = const [],
    bool isAuto = false,
    AutoPlaylistKind? kind,
    String? customCover,
  }) {
    final id = _nextId++;
    _byId[id] = _Entry(id, name, isAuto, isAuto ? kind : null, customCover)
      ..items.addAll([for (final t in trackIds) (_nextItem++, t)]);
    _changes.add(null);
    return id;
  }

  /// Track ids of a playlist in order.
  List<int> idsOf(int id) => [for (final (_, t) in _byId[id]!.items) t];

  /// Names of all playlists.
  List<String> get names => [for (final e in _byId.values) e.name];

  bool exists(int id) => _byId.containsKey(id);

  PlaylistSummary? summaryOf(int id) => _byId[id] == null ? null : _summary(_byId[id]!);

  PlaylistSummary _summary(_Entry e) {
    final ts = [for (final (_, t) in e.items) ?tracks[t]];
    return PlaylistSummary(
      id: e.id,
      name: e.name,
      isAuto: e.isAuto,
      autoKind: e.kind,
      trackCount: ts.length,
      totalMs: ts.fold(0, (a, t) => a + t.durationMs),
      coverRefs: [
        for (final t in ts)
          if (t.coverRef != null) t.coverRef!,
      ].take(4).toList(),
      customCover: e.cover,
    );
  }

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  @override
  Stream<List<PlaylistSummary>> watchPlaylists() => _watch(() => [for (final e in _byId.values) _summary(e)]);

  @override
  Stream<List<PlaylistTrack>> watchTracks(int playlistId) => _watch(() {
    final e = _byId[playlistId];
    if (e == null) return const [];
    return [
      for (final (item, t) in e.items)
        if (tracks[t] != null) PlaylistTrack(track: tracks[t]!, itemId: e.isAuto ? null : item),
    ];
  });

  void _record(String method, [Map<String, Object?> args = const {}]) {
    calls.add(PlaylistsCall(method, args));
    if (failWith != null) throw failWith!;
  }

  @override
  Future<int> create(String name, {List<int> trackIds = const []}) async {
    _record('create', {'name': name, 'trackIds': trackIds});
    return seed(name, trackIds: trackIds);
  }

  @override
  Future<void> rename(int playlistId, String name) async {
    _record('rename', {'playlistId': playlistId, 'name': name});
    _byId[playlistId]!.name = name;
    _changes.add(null);
  }

  @override
  Future<void> delete(int playlistId) async {
    _record('delete', {'playlistId': playlistId});
    _byId.remove(playlistId);
    _changes.add(null);
  }

  @override
  Future<void> setCover(int playlistId, String? path) async {
    _record('setCover', {'playlistId': playlistId, 'path': path});
    _byId[playlistId]!.cover = path;
    _changes.add(null);
  }

  @override
  Future<PlaylistAddOutcome> addTracks(
    int playlistId,
    List<int> trackIds, {
    PlaylistDuplicatePolicy policy = PlaylistDuplicatePolicy.ask,
  }) async {
    _record('addTracks', {'playlistId': playlistId, 'trackIds': trackIds, 'policy': policy});
    final e = _byId[playlistId]!;
    final have = {for (final (_, t) in e.items) t};
    final check = DuplicateCheck.of(have, trackIds);
    final add = switch (policy) {
      PlaylistDuplicatePolicy.ask => check.hasDuplicates ? const <int>[] : check.toAdd,
      PlaylistDuplicatePolicy.skipDuplicates => check.toAdd,
      PlaylistDuplicatePolicy.addAll => check.all,
    };
    e.items.addAll([for (final t in add) (_nextItem++, t)]);
    _changes.add(null);
    return PlaylistAddOutcome(check: check, addedTrackIds: add);
  }

  @override
  Future<void> move(int playlistId, int itemId, {int? afterItemId, int? beforeItemId}) async {
    _record('move', {'playlistId': playlistId, 'itemId': itemId, 'after': afterItemId, 'before': beforeItemId});
    final items = _byId[playlistId]!.items;
    final from = items.indexWhere((i) => i.$1 == itemId);
    final moved = items.removeAt(from);
    final to = afterItemId != null
        ? items.indexWhere((i) => i.$1 == afterItemId) + 1
        : beforeItemId != null
        ? items.indexWhere((i) => i.$1 == beforeItemId)
        : items.length;
    items.insert(to, moved);
    _changes.add(null);
  }

  @override
  Future<void> removeItems(int playlistId, List<int> itemIds) async {
    _record('removeItems', {'playlistId': playlistId, 'itemIds': itemIds});
    _byId[playlistId]!.items.removeWhere((i) => itemIds.contains(i.$1));
    _changes.add(null);
  }

  @override
  Future<PlaylistImportResult> importM3u(String path) async {
    _record('importM3u', {'path': path});
    final name = path.split('/').last.replaceAll(RegExp(r'\.m3u8?$'), '');
    final id = seed(name);
    return PlaylistImportResult(playlistId: id, name: name, added: importAdded, unresolved: importUnresolved);
  }

  @override
  Future<String> exportM3u(int playlistId, String dir) async {
    _record('exportM3u', {'playlistId': playlistId, 'dir': dir});
    return '$dir/${_byId[playlistId]!.name}.m3u8';
  }
}

class _Entry {
  _Entry(this.id, this.name, this.isAuto, this.kind, this.cover);

  final int id;
  String name;
  final bool isAuto;
  final AutoPlaylistKind? kind;
  String? cover;

  /// (itemId, trackId)
  final List<(int, int)> items = [];
}

/// Overrides [playlistsRepositoryProvider] with [repo].
List<Override> fakePlaylistOverrides(FakePlaylistsRepository repo) => [
  playlistsRepositoryProvider.overrideWithValue(repo),
];
