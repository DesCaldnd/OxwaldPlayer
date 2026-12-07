import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_library/oxwald_library.dart';

import 'scan_store.dart';

/// Extra classifier inputs (ML voice/musicality scores) for [tracks].
typedef ExtrasProvider = Future<Map<int, TrackExtras>> Function(List<Track> tracks);

/// Summary of one [LibraryIndexer.reindex].
class IndexResult {
  const IndexResult({
    required this.kindChanges,
    required this.created,
    required this.updated,
    required this.removed,
    required this.bookIdByKey,
  });

  /// Tracks whose `kind` was rewritten.
  final int kindChanges;
  final List<int> created;
  final List<int> updated;
  final List<int> removed;

  /// Draft key (see [BookDraft.key]) → book id.
  final Map<String, int> bookIdByKey;

  @override
  String toString() =>
      'IndexResult(kinds $kindChanges, +${created.length} ~${updated.length} -${removed.length} books)';
}

class _Existing {
  _Existing(this.book, this.chapters) : trackIds = {for (final c in chapters) ?c.trackId};

  final Book book;
  final List<BookChapter> chapters;
  final Set<int> trackIds;
}

/// Post-scan step (§4.1): classifies every present track, writes kinds back
/// and syncs `book` / `book_chapter` with the detected books.
///
/// Mapping of a [BookDraft] to an existing book: the unclaimed book sharing
/// the most tracks with the draft (ties: the one whose first chapter is the
/// draft's first track, then the lowest id). A folder book with no shared
/// track falls back to an orphaned book of the same folder (its files were
/// replaced). Matched books keep id, speed, status, bookmarks, cover and
/// `updated_at`; the position is re-anchored to the same file/offset when
/// chapters shift.
///
/// Books that match no draft are deleted, unless one of their tracks is only
/// *missing* (SD card removed): those are kept untouched so progress survives.
class LibraryIndexer {
  LibraryIndexer(this.db, {DbScanStore? store, this.classifier = const BookClassifier(), this.extras})
    : store = store ?? DbScanStore(db);

  final OxwaldDatabase db;
  final DbScanStore store;
  final BookClassifier classifier;
  final ExtrasProvider? extras;

  Future<IndexResult> reindex() async {
    final tracks = await store.loadTracks();
    final byId = {for (final t in tracks) t.id: t};
    final chapters = await store.chaptersFor(byId.keys);
    final provided = extras == null ? const <int, TrackExtras>{} : await extras!(tracks);
    final merged = <int, TrackExtras>{
      for (final id in {...provided.keys, ...chapters.keys})
        id: TrackExtras(
          voiceScore: provided[id]?.voiceScore,
          musicality: provided[id]?.musicality,
          chapters: chapters[id] ?? provided[id]?.chapters ?? const [],
        ),
    };
    final result = classifier.classifyLibrary(tracks, extras: merged);
    final missing = await store.missingIds();

    return db.transaction(() async {
      var kindChanges = 0;
      for (final t in tracks) {
        final k = result.kinds[t.id]!;
        if (t.kindManual || k == t.kind) continue;
        await db.tracksDao.updateTrack(t.copyWith(kind: k));
        kindChanges++;
      }

      final books = db.booksDao;
      final existing = [for (final b in await books.allBooks()) _Existing(b, await books.chapters(b.id))]
        ..sort((a, b) => a.book.id.compareTo(b.book.id));
      final draftTracks = {for (final d in result.books) ...d.trackIds};
      final claimed = <int>{};
      final created = <int>[], updated = <int>[], removed = <int>[];
      final idByKey = <String, int>{};

      for (final d in result.books) {
        final first = byId[d.trackIds.first]!;
        final folderId = first.folderId;
        final match = _match(d, existing, claimed, folderId, draftTracks);
        final newChapters = d.toBookChapters(match?.book.id ?? 0);
        if (match == null) {
          final id = await books.insertBook(
            Book(
              id: 0,
              title: d.title,
              author: d.author,
              folderId: folderId,
              cover: first.coverRef,
              totalMs: d.totalMs,
              // Discovery does not change listening state. A later explicit
              // reset still gets a real timestamp from BooksDao.savePosition.
              updatedAt: 0,
            ),
          );
          await books.setChapters(id, newChapters);
          created.add(id);
          idByKey[d.key] = id;
          continue;
        }
        claimed.add(match.book.id);
        idByKey[d.key] = match.book.id;
        final old = match.book;
        final pos = _remap(old, match.chapters, d);
        final next = Book(
          id: old.id,
          title: d.title,
          author: d.author,
          folderId: folderId,
          cover: old.cover ?? first.coverRef,
          totalMs: d.totalMs,
          speed: old.speed,
          status: old.status,
          positionMs: pos.positionMs,
          chapterIdx: pos.chapterIdx,
          updatedAt: old.updatedAt,
        );
        final chaptersChanged = !_sameChapters(match.chapters, newChapters);
        if (chaptersChanged || !_sameBook(old, next)) {
          await books.updateBook(next);
          if (chaptersChanged) await books.setChapters(old.id, newChapters);
          updated.add(old.id);
        }
      }

      for (final e in existing) {
        if (claimed.contains(e.book.id) || e.trackIds.any(missing.contains)) continue;
        await books.deleteBook(e.book.id);
        removed.add(e.book.id);
      }
      return IndexResult(
        kindChanges: kindChanges,
        created: created,
        updated: updated,
        removed: removed,
        bookIdByKey: idByKey,
      );
    });
  }

  _Existing? _match(BookDraft d, List<_Existing> existing, Set<int> claimed, int? folderId, Set<int> draftTracks) {
    final ids = d.trackIds.toSet();
    _Existing? best;
    var bestScore = 0;
    for (final e in existing) {
      if (claimed.contains(e.book.id)) continue;
      final overlap = e.trackIds.where(ids.contains).length;
      if (overlap == 0) continue;
      final firstMatch = e.chapters.isNotEmpty && e.chapters.first.trackId == d.trackIds.first;
      final score = overlap * 2 + (firstMatch ? 1 : 0);
      if (score > bestScore) {
        best = e;
        bestScore = score;
      }
    }
    if (best != null || folderId == null || d.key != d.directory) return best;
    for (final e in existing) {
      if (claimed.contains(e.book.id) || e.book.folderId != folderId) continue;
      if (e.trackIds.any(draftTracks.contains)) continue;
      return e;
    }
    return null;
  }

  /// Keeps the listening point on the same file and offset when possible.
  static ({int positionMs, int chapterIdx}) _remap(Book old, List<BookChapter> oldChapters, BookDraft d) {
    final timeline = BookTimeline.fromDraft(d);
    if (old.positionMs <= 0 || oldChapters.isEmpty || d.chapters.isEmpty) {
      final abs = timeline.clamp(old.positionMs);
      return (positionMs: abs, chapterIdx: timeline.fromAbsolute(abs).chapterIdx);
    }
    final oldTimeline = BookTimeline.fromChapters(oldChapters);
    final oldPos = oldTimeline.fromAbsolute(old.positionMs);
    final oc = oldChapters[oldPos.chapterIdx];
    final inFile = oc.startMs + oldPos.msInChapter;
    for (final c in d.chapters) {
      if (c.trackId == oc.trackId && inFile >= c.startMs && inFile <= c.endMs) {
        final abs = c.offsetMs + inFile - c.startMs;
        return (positionMs: abs, chapterIdx: timeline.fromAbsolute(abs).chapterIdx);
      }
    }
    final abs = timeline.clamp(old.positionMs);
    return (positionMs: abs, chapterIdx: timeline.fromAbsolute(abs).chapterIdx);
  }

  static bool _sameChapters(List<BookChapter> a, List<BookChapter> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i], y = b[i];
      if (x.idx != y.idx ||
          x.title != y.title ||
          x.trackId != y.trackId ||
          x.startMs != y.startMs ||
          x.endMs != y.endMs) {
        return false;
      }
    }
    return true;
  }

  static bool _sameBook(Book a, Book b) =>
      a.title == b.title &&
      a.author == b.author &&
      a.folderId == b.folderId &&
      a.cover == b.cover &&
      a.totalMs == b.totalMs &&
      a.positionMs == b.positionMs &&
      a.chapterIdx == b.chapterIdx;
}
