import 'dart:convert';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_library/oxwald_library.dart';

import 'mood_source.dart';

/// Writes exported playlist files (the app implements it with `dart:io`/SAF).
abstract interface class PlaylistFileWriter {
  Future<void> writeString(String path, String content);
}

/// What to do with tracks already in the playlist.
enum DuplicatePolicy {
  /// Add only when nothing is a duplicate; otherwise add nothing and report
  /// [AddTracksResult.needsConfirmation] so the UI can ask
  /// «Уже есть 3 из 12, добавить остальные?».
  ask,

  /// Add only the tracks that are not there yet («добавить остальные»).
  skipDuplicates,

  /// Add everything requested, duplicates included.
  addAll,
}

/// Result of [PlaylistService.addWithDuplicateCheck].
class AddTracksResult {
  const AddTracksResult({required this.check, required this.addedTrackIds, required this.itemIds});

  /// Split of the requested (existing) tracks.
  final DuplicateCheck check;

  /// Track ids actually added, in order.
  final List<int> addedTrackIds;

  /// New `playlist_item` ids.
  final List<int> itemIds;

  /// [DuplicatePolicy.ask] found duplicates and added nothing.
  bool get needsConfirmation => addedTrackIds.isEmpty && check.hasDuplicates && check.toAdd.isNotEmpty;
}

/// Result of an M3U import.
class M3uImportResult {
  const M3uImportResult({required this.playlistId, required this.name, required this.resolution});

  final int playlistId;
  final String name;

  /// Matches and the unresolved report.
  final M3uResolution resolution;

  List<M3uUnresolved> get unresolved => resolution.unresolved;
  int get added => resolution.matches.length;
}

/// Playlists over [OxwaldDatabase] (§10.1): manual playlists with duplicate
/// checks, M3U import/export, autoplaylists (rule rows evaluated on demand)
/// and cover collages.
///
/// Autoplaylist rows have `is_auto = 1` and an [AutoRule] JSON in `rule`;
/// they hold no items — [tracksOf] evaluates them. The like time used by
/// «Понравившиеся» is kept in settings under [likedAtKey] (track id → ms):
/// [rate] records it, and likes made elsewhere get the time they were first
/// seen.
class PlaylistService {
  PlaylistService(
    this.db, {
    this.writer,
    this.moods,
    this.normalizer = const PathNormalizer(),
    this.evaluator = const AutoPlaylistEvaluator(),
    Map<AutoPlaylistKind, String>? names,
  }) : names = {...defaultNames, ...?names};

  final OxwaldDatabase db;
  final PlaylistFileWriter? writer;
  final MoodProfileSource? moods;
  final PathNormalizer normalizer;
  final AutoPlaylistEvaluator evaluator;

  /// Names given to autoplaylists when [ensureAutoPlaylists] creates them.
  final Map<AutoPlaylistKind, String> names;

  static const defaultNames = {
    AutoPlaylistKind.liked: 'Понравившиеся',
    AutoPlaylistKind.recentlyAdded: 'Недавно добавленные',
    AutoPlaylistKind.frequent: 'Часто слушаю',
    AutoPlaylistKind.neverPlayed: 'Ни разу не слушал',
    AutoPlaylistKind.moodCalm: 'Спокойное',
    AutoPlaylistKind.moodEnergetic: 'Энергичное',
    AutoPlaylistKind.moodSad: 'Грустное',
  };

  static const likedAtKey = 'playlists.liked_at';

  /// Largest playlist file [importM3uFile] reads.
  static const maxImportBytes = 16 << 20;

  static const _dayMs = 24 * 60 * 60 * 1000;

  PlaylistsDao get _dao => db.playlistsDao;
  int get _now => db.clock.nowMs();

  // --------------------------------------------------------------- manual

  /// Creates a manual playlist with [trackIds] in order. Unknown ids are
  /// dropped; with [dedupe] repeats keep only their first occurrence.
  Future<int> createFromTracks(String name, List<int> trackIds, {String? cover, bool dedupe = true}) =>
      db.transaction(() async {
        final ids = await _existing(dedupe ? trackIds.toSet().toList() : trackIds);
        final id = await _dao.create(name, cover: cover);
        if (ids.isNotEmpty) await _dao.addTracks(id, ids);
        return id;
      });

  /// Saves the play queue as a playlist, keeping order and repeats.
  Future<int> saveQueueAsPlaylist(List<int> trackIds, String name) => createFromTracks(name, trackIds, dedupe: false);

  /// Which of [trackIds] (existing tracks only) are already in the playlist.
  Future<DuplicateCheck> checkDuplicates(int playlistId, List<int> trackIds) async {
    final ids = await _existing(trackIds.toSet().toList());
    return DuplicateCheck.of(await _dao.duplicates(playlistId, ids), ids);
  }

  /// Adds [trackIds] to a manual playlist following [policy]. Throws
  /// [ArgumentError] for an unknown playlist and [StateError] for an
  /// autoplaylist.
  Future<AddTracksResult> addWithDuplicateCheck(
    int playlistId,
    List<int> trackIds, {
    DuplicatePolicy policy = DuplicatePolicy.ask,
  }) => db.transaction(() async {
    await _manual(playlistId);
    final check = await checkDuplicates(playlistId, trackIds);
    final add = switch (policy) {
      DuplicatePolicy.ask => check.hasDuplicates ? const <int>[] : check.toAdd,
      DuplicatePolicy.skipDuplicates => check.toAdd,
      // Input order, each existing track once.
      DuplicatePolicy.addAll => trackIds.toSet().where(check.all.toSet().contains).toList(),
    };
    final itemIds = add.isEmpty ? const <int>[] : await _dao.addTracks(playlistId, add);
    return AddTracksResult(check: check, addedTrackIds: add, itemIds: itemIds);
  });

  Future<PlaylistRow> _manual(int playlistId) async {
    final row = await _dao.byId(playlistId);
    if (row == null) throw ArgumentError.value(playlistId, 'playlistId', 'no such playlist');
    if (row.isAuto) throw StateError('playlist $playlistId is an autoplaylist');
    return row;
  }

  /// [ids] that are known tracks (missing files included), in input order.
  Future<List<int>> _existing(List<int> ids) async {
    final known = {for (final t in await db.tracksDao.byIds(ids.toSet().toList(), includeMissing: true)) t.id};
    return [
      for (final id in ids)
        if (known.contains(id)) id,
    ];
  }

  // ------------------------------------------------------------------ M3U

  /// Imports playlist text read from [path] as a new manual playlist named
  /// [name] (else `#PLAYLIST`, else the file name). Entries are matched
  /// against all present tracks (hidden ones and books included), repeats
  /// kept; the playlist is created even when nothing resolved.
  Future<M3uImportResult> importM3u(String path, String content, {String? name}) async {
    final parsed = M3uParser.parse(content);
    final library = await db.tracksDao.all(const TrackFilter(hidden: null));
    final resolution = M3uResolver(library, normalizer: normalizer).resolve(parsed, playlistPath: path);
    final n = name ?? parsed.name ?? stem(normalizer.normalize(path));
    final id = await createFromTracks(n, resolution.trackIds, dedupe: false);
    return M3uImportResult(playlistId: id, name: n, resolution: resolution);
  }

  /// [importM3u] for a file read through [fs] (encoding detected by
  /// [M3uParser.decode]). Throws [ArgumentError] when the file is missing or
  /// larger than [maxImportBytes].
  Future<M3uImportResult> importM3uFile(String path, FileSystemPort fs, {String? name}) async {
    final st = await fs.stat(path);
    if (st == null || st.isDirectory) throw ArgumentError.value(path, 'path', 'no such file');
    if (st.size > maxImportBytes) throw ArgumentError.value(path, 'path', 'playlist file too large');
    final bytes = await fs.readHead(path, st.size);
    return importM3u(path, M3uParser.decode(bytes), name: name);
  }

  /// Writes the playlist (autoplaylists evaluated now) as `<name>.m3u8` into
  /// [dir] through [writer] and returns the file path.
  Future<String> exportM3u(int playlistId, String dir, {M3uPathMode mode = M3uPathMode.relative}) async {
    final w = writer;
    if (w == null) throw StateError('no PlaylistFileWriter configured');
    final row = await _dao.byId(playlistId);
    if (row == null) throw ArgumentError.value(playlistId, 'playlistId', 'no such playlist');
    final d = normalizer.normalize(dir);
    final path = '${d == '/' ? '' : d}/${M3uWriter.fileNameFor(row.name)}';
    final content = M3uWriter.write(
      await tracksOf(playlistId),
      name: row.name,
      mode: mode,
      exportDir: d,
      normalizer: normalizer,
    );
    await w.writeString(path, content);
    return path;
  }

  // -------------------------------------------------------- autoplaylists

  /// Makes sure each of [kinds] has exactly one autoplaylist row: creates
  /// missing ones (named from [names], default rule), re-encodes stored rules
  /// of older versions (keeping their parameters) and deletes extra rows of
  /// the same kind (the oldest stays). Rows whose rule this version cannot
  /// read are left alone. Returns kind → playlist id.
  Future<Map<AutoPlaylistKind, int>> ensureAutoPlaylists({
    Iterable<AutoPlaylistKind> kinds = AutoPlaylistKind.values,
  }) => db.transaction(() async {
    final byKind = <AutoPlaylistKind, List<(PlaylistRow, AutoRule)>>{};
    for (final row in await _dao.all()) {
      if (!row.isAuto) continue;
      final rule = AutoRule.decode(row.rule);
      if (rule != null) (byKind[rule.kind] ??= []).add((row, rule));
    }
    final out = <AutoPlaylistKind, int>{};
    for (final kind in kinds) {
      final rows = byKind[kind];
      if (rows == null) {
        out[kind] = await _dao.create(names[kind]!, isAuto: true, rule: AutoRule.defaults(kind).encode());
        continue;
      }
      rows.sort((a, b) => a.$1.id.compareTo(b.$1.id));
      final (row, rule) = rows.first;
      final enc = rule.encode();
      if (row.rule != enc) await _dao.setRule(row.id, enc);
      for (final extra in rows.skip(1)) {
        await _dao.deletePlaylist(extra.$1.id);
      }
      out[kind] = row.id;
    }
    return out;
  });

  /// Tracks of a playlist: items in order (present files only) for a manual
  /// playlist, the evaluated rule for an autoplaylist. Empty for an unknown
  /// playlist or an unreadable rule.
  Future<List<Track>> tracksOf(int playlistId) async {
    final row = await _dao.byId(playlistId);
    if (row == null) return const [];
    if (!row.isAuto) return [for (final e in await _dao.entries(playlistId)) e.track];
    final rule = AutoRule.decode(row.rule);
    if (rule == null) return const [];
    return evaluator.evaluate(rule, await _inputs(rule));
  }

  Future<AutoPlaylistInputs> _inputs(AutoRule rule) async {
    final now = _now;
    final ratings = <int, Rating>{}, plays = <int, int>{};
    for (final s in await db.statsDao.allStats()) {
      if (s.rating != Rating.none) ratings[s.trackId] = s.rating;
      plays[s.trackId] = s.plays;
    }
    final likedAt = rule.kind == AutoPlaylistKind.liked ? await _syncLikedAt(ratings, now) : const <int, int>{};
    final events = rule.needsEvents
        ? await db.playEventsDao.eventsBetween(now - (rule.days ?? 90) * _dayMs, now + 1)
        : const <PlayEvent>[];
    final m = rule.needsMoods ? await moods?.load() : null;
    return AutoPlaylistInputs(
      tracks: await db.tracksDao.all(const TrackFilter(kind: TrackKind.music)),
      nowMs: now,
      ratings: ratings,
      likedAt: likedAt,
      playCounts: plays,
      events: events,
      moods: m ?? const {},
    );
  }

  /// Sets the rating of [trackId] and records the like time.
  Future<void> rate(int trackId, Rating rating) => db.transaction(() async {
    await db.statsDao.setRating(trackId, rating);
    final map = await _loadLikedAt();
    if (rating == Rating.like) {
      map[trackId] = _now;
    } else {
      map.remove(trackId);
    }
    await _saveLikedAt(map);
  });

  /// Like times of current likes: unseen likes get [now], stale entries go.
  Future<Map<int, int>> _syncLikedAt(Map<int, Rating> ratings, int now) async {
    final map = await _loadLikedAt();
    var changed = false;
    for (final MapEntry(key: id, value: r) in ratings.entries) {
      if (r == Rating.like && !map.containsKey(id)) {
        map[id] = now;
        changed = true;
      }
    }
    final before = map.length;
    map.removeWhere((id, _) => ratings[id] != Rating.like);
    if (changed || map.length != before) await _saveLikedAt(map);
    return map;
  }

  Future<Map<int, int>> _loadLikedAt() async {
    final raw = await db.settingsDao.getString(likedAtKey);
    if (raw == null) return {};
    try {
      final m = jsonDecode(raw) as Map<String, Object?>;
      return {
        for (final e in m.entries)
          if ((int.tryParse(e.key), e.value) case (final id?, final int at)) id: at,
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveLikedAt(Map<int, int> map) =>
      db.settingsDao.setString(likedAtKey, jsonEncode({for (final e in map.entries) '${e.key}': e.value}));

  // ---------------------------------------------------------------- cover

  /// Custom cover of the playlist, else a collage of up to four item covers.
  Future<PlaylistCover> coverOf(int playlistId) async {
    final row = await _dao.byId(playlistId);
    if (row == null) return const PlaylistCover.collage([]);
    if (row.cover case final c? when c.isNotEmpty) return PlaylistCover.custom(c);
    return selectPlaylistCover(await tracksOf(playlistId));
  }
}
