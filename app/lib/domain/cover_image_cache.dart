import 'dart:async';
import 'dart:collection' show Queue;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// `coverRef` value meaning «the picture embedded in the track's own file» (mirrors the scanner's constant).
const _embeddedRef = 'embedded';

/// Resolution a cover is shown at; each size is extracted and cached on disk separately.
enum CoverSize {
  /// List rows, mini player, collages (≤ 72 dp).
  thumb(160),

  /// Album grids, headers, the full player.
  full(512);

  const CoverSize(this.maxPx);

  /// Longest side of the extracted JPEG, px.
  final int maxPx;

  /// Size to request for a cover drawn [dp] logical pixels wide.
  static CoverSize forDp(double dp) => dp <= 72 ? thumb : full;
}

/// Extracts the embedded picture of [audioPath] into a cached JPEG (longer side ≤ [maxPx]); null when it has none
/// (`TagReaderPlatform.extractCover`).
typedef CoverExtract = Future<String?> Function(String audioPath, {int maxPx});

/// Shared artwork cache (embedded pictures via the native extractor, folder covers, LRU, throttling). The default one
/// cannot extract embedded pictures; the app binds `TagReaderPlatform.extractCover`.
final coverImageCacheProvider = Provider<CoverImageCache>((ref) => CoverImageCache());

/// Result of a synchronous lookup.
class CoverLookup {
  const CoverLookup.known(this.path) : known = true;
  const CoverLookup.unknown() : known = false, path = null;

  /// The answer is available now ([path] null = the track has no cover).
  final bool known;

  /// Image file to show.
  final String? path;
}

/// Handle of a pending [CoverImageCache.request]; cancel it when the row goes away.
abstract interface class CoverLease {
  void cancel();
}

/// One place that turns `Track.coverRef` into an image file for the UI.
///
/// * `embedded` → the native `extractCover` (cached JPEG on disk, per [CoverSize]);
/// * an absolute path (folder `cover.jpg`) → that file, no work;
/// * anything else → no cover.
///
/// Resolved paths live in a memory LRU (negative answers too), concurrent requests for one picture are shared, at most
/// [maxConcurrent] native calls run at once (newest request first, so a fling serves the rows on screen and requests
/// of rows that already scrolled away are dropped before they start), and [prefetch] fills the gaps at low priority.
class CoverImageCache {
  CoverImageCache({CoverExtract? extract, this.maxConcurrent = 3, this.capacity = 1000}) : _extract = extract;

  final CoverExtract? _extract;

  /// Simultaneous native extractions.
  final int maxConcurrent;

  /// Memory LRU size (resolved paths, not bitmaps).
  final int capacity;

  final _lru = <String, String?>{};
  final _jobs = <String, _Job>{};
  final _urgent = <_Job>[];
  final _idle = Queue<_Job>();
  var _active = 0;

  /// Native extractions started so far (tests / diagnostics).
  int extractCalls = 0;

  /// Highest number of simultaneous native extractions seen (tests / diagnostics).
  int peakActive = 0;

  /// Requests waiting for a free slot.
  int get queued => _urgent.length + _idle.length;

  static String _key(String audioPath, CoverSize size) => '${size.maxPx}|$audioPath';

  /// Answer that needs no waiting: a file ref, a cached result, or «nothing».
  CoverLookup peek(String? coverRef, String audioPath, CoverSize size) {
    if (coverRef == null || coverRef.isEmpty) return const CoverLookup.known(null);
    if (coverRef.startsWith('/')) return CoverLookup.known(coverRef);
    if (coverRef != _embeddedRef || _extract == null || audioPath.isEmpty) return const CoverLookup.known(null);
    final key = _key(audioPath, size);
    if (!_lru.containsKey(key)) return const CoverLookup.unknown();
    final path = _lru.remove(key);
    _lru[key] = path;
    return CoverLookup.known(path);
  }

  /// Resolves an embedded picture; [onResolved] runs later (never synchronously) with the image file or null.
  /// Call [peek] first: a known answer needs no request.
  CoverLease request(
    String audioPath,
    CoverSize size,
    void Function(String? path) onResolved, {
    bool lowPriority = false,
  }) {
    final key = _key(audioPath, size);
    var job = _jobs[key];
    if (job == null) {
      job = _jobs[key] = _Job(key, audioPath, size);
      if (lowPriority) {
        job.idle = true;
        _idle.addLast(job);
      } else {
        _urgent.add(job);
      }
    } else if (!lowPriority && job.idle && !job.started) {
      job.idle = false;
      _idle.remove(job);
      _urgent.add(job);
    }
    final lease = _Lease(this, job, onResolved);
    job.waiters.add(lease);
    scheduleMicrotask(_pump);
    return lease;
  }

  /// Future flavour of [request] for non-widget consumers (playlist collages); completes with null on failure.
  Future<String?> resolve(String audioPath, CoverSize size) {
    final hit = peek(_embeddedRef, audioPath, size);
    if (hit.known) return Future.value(hit.path);
    final done = Completer<String?>();
    request(audioPath, size, done.complete);
    return done.future;
  }

  /// Warms the cache for [audioPaths] at low priority (one background slot, after everything on screen).
  void prefetch(Iterable<String> audioPaths, CoverSize size) {
    if (_extract == null) return;
    for (final path in audioPaths) {
      final key = _key(path, size);
      if (_lru.containsKey(key) || _jobs.containsKey(key)) continue;
      final job = _jobs[key] = _Job(key, path, size)..idle = true;
      _idle.addLast(job);
    }
    scheduleMicrotask(_pump);
  }

  /// Forgets every resolved path (after the native cover cache was cleared or tags changed).
  void clear() => _lru.clear();

  void _pump() {
    while (_active < maxConcurrent) {
      final _Job job;
      if (_urgent.isNotEmpty) {
        job = _urgent.removeLast();
      } else if (_idle.isNotEmpty && _active == 0) {
        job = _idle.removeFirst();
      } else {
        return;
      }
      _start(job);
    }
  }

  void _start(_Job job) {
    job.started = true;
    _active++;
    if (_active > peakActive) peakActive = _active;
    extractCalls++;
    Future<String?> run() async => await _extract!(job.audioPath, maxPx: job.size.maxPx);
    run().then<String?>((p) => p, onError: (Object _) => null).then((path) {
      _active--;
      _jobs.remove(job.key);
      _lru[job.key] = path;
      while (_lru.length > capacity) {
        _lru.remove(_lru.keys.first);
      }
      for (final w in List.of(job.waiters)) {
        w.deliver(path);
      }
      _pump();
    });
  }

  void _cancel(_Lease lease) {
    final job = lease.job;
    if (!job.waiters.remove(lease) || job.started || job.waiters.isNotEmpty) return;
    _urgent.remove(job);
    _idle.remove(job);
    _jobs.remove(job.key);
  }
}

class _Job {
  _Job(this.key, this.audioPath, this.size);

  final String key;
  final String audioPath;
  final CoverSize size;
  final waiters = <_Lease>[];
  bool started = false;
  bool idle = false;
}

class _Lease implements CoverLease {
  _Lease(this._cache, this.job, this._onResolved);

  final CoverImageCache _cache;
  final _Job job;
  final void Function(String? path) _onResolved;
  var _done = false;

  void deliver(String? path) {
    if (_done) return;
    _done = true;
    _onResolved(path);
  }

  @override
  void cancel() {
    if (_done) return;
    _done = true;
    _cache._cancel(this);
  }
}
