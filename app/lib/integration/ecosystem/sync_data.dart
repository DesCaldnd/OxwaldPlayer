import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_library/oxwald_library.dart' show BookTimeline;
import 'package:oxwald_transfer/oxwald_transfer.dart';

class PlayerSyncData {
  const PlayerSyncData({
    this.catalog = const {},
    this.events = const {},
    this.ratings = const {},
    this.books = const {},
  });

  factory PlayerSyncData.fromJson(Map<String, dynamic> data) {
    try {
      if (data['version'] != 1) throw const FormatException('Unsupported Player sync format');
      final catalog = _entries(data, 'catalog');
      final events = _entries(data, 'events');
      final ratings = _entries(data, 'ratings');
      final books = _entries(data, 'books');
      for (final item in catalog.values) {
        CatalogTrack.fromJson(item);
      }
      for (final item in events.entries) {
        if (item.value['id'] != item.key || !catalog.containsKey(item.value['t'])) {
          throw const FormatException('Invalid playback event');
        }
        eventFromJson({...item.value, 't': 0});
      }
      for (final item in ratings.entries) {
        final rating = item.value['value'];
        if (!catalog.containsKey(item.key) || rating is! int || rating < -1 || rating > 1 || _time(item.value) < 0) {
          throw const FormatException('Invalid rating');
        }
      }
      for (final item in books.values) {
        final total = _number(item, 'total');
        final position = _number(item, 'position');
        final speed = item['speed'];
        if (item['title'] is! String ||
            item['author'] is! String ||
            total < 0 ||
            position < 0 ||
            speed is! num ||
            !speed.isFinite ||
            speed <= 0 ||
            _time(item) < 0) {
          throw const FormatException('Invalid audiobook progress');
        }
        enumByName(BookStatus.values, item['status'], 'book status');
      }
      return PlayerSyncData(catalog: catalog, events: events, ratings: ratings, books: books);
    } on TypeError {
      throw const FormatException('Invalid value in Player sync payload');
    } on RangeError {
      throw const FormatException('Missing fields in Player sync payload');
    } on BackupFormatException catch (error) {
      throw FormatException(error.message);
    }
  }

  final Map<String, Map<String, Object?>> catalog;
  final Map<String, Map<String, Object?>> events;
  final Map<String, Map<String, Object?>> ratings;
  final Map<String, Map<String, Object?>> books;

  bool get isEmpty => events.isEmpty && ratings.isEmpty && books.isEmpty;

  Map<String, Object?> toJson() => {
    'version': 1,
    'catalog': catalog,
    'events': events,
    'ratings': ratings,
    'books': books,
  };

  PlayerSyncData merge(PlayerSyncData remote) => PlayerSyncData(
    catalog: _merge(catalog, remote.catalog, _stableOrder),
    events: _merge(events, remote.events, _stableOrder),
    ratings: _merge(ratings, remote.ratings, _ratingOrder),
    books: _merge(books, remote.books, _bookOrder),
  );
}

/// Portable data is keyed by media metadata/hash and event UUID. Absolute paths,
/// row IDs, audio files, and account settings remain on the device.
class PlayerSyncStore {
  const PlayerSyncStore(this.db);

  final OxwaldDatabase db;
  static const _allTracks = TrackFilter(hidden: null, includeMissing: true);

  Future<PlayerSyncData> read() => db.transaction(() async {
    final tracks = {for (final track in await db.tracksDao.all(_allTracks)) track.id: track};
    final clocks = await db.settingsDao.all();
    final catalog = <String, Map<String, Object?>>{};
    final events = <String, Map<String, Object?>>{};
    final ratings = <String, Map<String, Object?>>{};
    String? catalogKey(int trackId) {
      final track = tracks[trackId];
      if (track == null) return null;
      final key = _trackKey(track);
      catalog.putIfAbsent(
        key,
        () => CatalogTrack(
          id: 0,
          path: 'media:$key',
          size: track.size,
          headHash: track.headHash,
          durationMs: track.durationMs,
          title: track.title,
          artist: track.artist,
          album: track.album,
          trackNo: track.trackNo,
          discNo: track.discNo,
          kind: track.kind,
        ).toJson(),
      );
      return key;
    }

    for (final event in await db.playEventsDao.eventsBetween(0, 0x7fffffffffffffff)) {
      final key = catalogKey(event.trackId);
      if (key != null) events[event.id] = {...eventToJson(event), 't': key};
    }
    for (final stats in await db.statsDao.allStats()) {
      final time = int.tryParse(clocks['${StatsDao.ratingTimestampPrefix}${stats.trackId}'] ?? '');
      if (time == null && stats.rating == Rating.none) continue;
      final key = catalogKey(stats.trackId);
      if (key == null) continue;
      final rating = {'value': stats.rating.value, 'time': time ?? 0};
      final other = ratings[key];
      if (other == null || _ratingOrder(rating, other) > 0) ratings[key] = rating;
    }
    final books = <String, Map<String, Object?>>{};
    for (final book in await db.booksDao.allBooks()) {
      if (book.updatedAt <= 0 && book.positionMs <= 0 && book.status == BookStatus.notStarted) continue;
      final key = _bookKey(book.title, book.author);
      final progress = _bookProgress(book);
      final other = books[key];
      if (other == null || _bookOrder(progress, other) > 0) books[key] = progress;
    }
    return PlayerSyncData(catalog: catalog, events: events, ratings: ratings, books: books);
  });

  /// Unmatched data stay in Vault and can be reapplied after a later library scan.
  Future<bool> apply(PlayerSyncData data) => db.transaction(() async {
    final tracks = await db.tracksDao.all(_allTracks);
    final direct = {for (final track in tracks) _trackKey(track): track.id};
    final ids = <String, int>{};
    final unresolved = <CatalogTrack>[];
    final keys = data.catalog.keys.toList()..sort();
    for (final (index, key) in keys.indexed) {
      final id = direct[key];
      if (id != null) {
        ids[key] = id;
      } else {
        unresolved.add(CatalogTrack.fromJson({...data.catalog[key]!, 'id': index}));
      }
    }
    for (final match in TrackMatcher(tracks).match(unresolved).matches) {
      ids[keys[match.source.id]] = match.target.id;
    }
    await db.playEventsDao.insertAllIgnoringDuplicates([
      for (final event in data.events.values)
        if (ids[event['t']] case final trackId?) eventFromJson({...event, 't': trackId}),
    ]);
    for (final rating in data.ratings.entries) {
      final id = ids[rating.key];
      if (id != null) {
        await db.statsDao.mergeRating(id, Rating.fromValue(_number(rating.value, 'value')), _time(rating.value));
      }
    }
    final localBooks = await db.booksDao.allBooks();
    final matchedBooks = <String>{};
    for (final book in localBooks) {
      final key = _bookKey(book.title, book.author);
      final incoming = data.books[key];
      if (incoming == null || (_number(incoming, 'total') - book.totalMs).abs() > 2000) continue;
      final chapters = await db.booksDao.chapters(book.id);
      if (chapters.isEmpty) continue;
      matchedBooks.add(key);
      if (_bookOrder(incoming, _bookProgress(book)) <= 0) continue;
      final timeline = BookTimeline.fromChapters(chapters);
      final position = timeline.clamp(_number(incoming, 'position'));
      await db.booksDao.updateBook(
        book.copyWith(
          positionMs: position,
          chapterIdx: timeline.fromAbsolute(position).chapterIdx,
          status: enumByName(BookStatus.values, incoming['status'], 'book status'),
          speed: (incoming['speed'] as num).toDouble(),
          updatedAt: _time(incoming),
        ),
      );
    }
    return ids.length < data.catalog.length || matchedBooks.length < data.books.length;
  });
}

String _trackKey(Track track) => _digest([
  track.kind.name,
  if (track.headHash case final hash? when hash.isNotEmpty) ...[
    hash,
    track.durationMs,
  ] else ...[
    normalizeForSearch(track.artist),
    normalizeForSearch(track.title),
    normalizeForSearch(track.album),
    track.discNo,
    track.trackNo,
    track.durationMs,
  ],
]);

String _bookKey(String title, String author) => _digest([normalizeForSearch(title), normalizeForSearch(author)]);
String _digest(List<Object?> key) => sha256.convert(utf8.encode(jsonEncode(key))).toString();

Map<String, Object?> _bookProgress(Book book) => {
  'title': book.title,
  'author': book.author,
  'total': book.totalMs,
  'position': book.positionMs,
  'status': book.status.name,
  'speed': book.speed,
  'time': book.updatedAt,
};

Map<String, Map<String, Object?>> _entries(Map<String, dynamic> data, String key) {
  final values = data[key];
  if (values is! Map<String, dynamic>) throw const FormatException('Invalid Player sync collection');
  return {for (final entry in values.entries) entry.key: Map<String, Object?>.from(entry.value as Map)};
}

Map<String, Map<String, Object?>> _merge(
  Map<String, Map<String, Object?>> left,
  Map<String, Map<String, Object?>> right,
  int Function(Map<String, Object?>, Map<String, Object?>) order,
) => {
  for (final key in ({...left.keys, ...right.keys}.toList()..sort()))
    key: switch ((left[key], right[key])) {
      (final a?, final b?) => order(a, b) >= 0 ? a : b,
      (final a?, _) => a,
      (_, final b?) => b,
      _ => throw StateError('Missing sync record'),
    },
};

int _number(Map<String, Object?> item, String key) => item[key] as int;
int _time(Map<String, Object?> item) => _number(item, 'time');
int _stableOrder(Map<String, Object?> a, Map<String, Object?> b) => jsonEncode(a).compareTo(jsonEncode(b));

int _ratingOrder(Map<String, Object?> a, Map<String, Object?> b) {
  final time = _time(a).compareTo(_time(b));
  return time != 0
      ? time
      : StatsDao.ratingOrder(
          Rating.fromValue(_number(a, 'value')),
        ).compareTo(StatsDao.ratingOrder(Rating.fromValue(_number(b, 'value'))));
}

int _bookOrder(Map<String, Object?> a, Map<String, Object?> b) {
  final time = _time(a).compareTo(_time(b));
  if (time != 0) return time;
  final position = _number(a, 'position').compareTo(_number(b, 'position'));
  if (position != 0) return position;
  final status = (a['status'] as String).compareTo(b['status'] as String);
  if (status != 0) return status;
  return (a['speed'] as num).compareTo(b['speed'] as num);
}
