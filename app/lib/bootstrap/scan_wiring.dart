import 'dart:async';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';

import '../features/onboarding/onboarding_ports.dart';
import '../features/settings/settings_ports.dart';

/// Library scanning (§3.1): [LibraryScanner] + [ScanScheduler] + [LibraryIndexer], gated by the storage permission.
///
/// * Launch: an incremental scan once the audio permission is granted ([onLaunch]).
/// * MediaStore change notifications: debounced incremental scans (listening starts with the first permitted scan).
/// * Manual / onboarding: [rescan] (full).
///
/// Every finished scan is followed by [LibraryIndexer.reindex] (kinds + books). The scheduler reads its
/// [ScanConfig] synchronously, so the library settings are cached and refreshed before every scan we start and
/// on every library settings change.
class LibraryScanController implements ScanController {
  LibraryScanController({
    required this.db,
    required this.settings,
    required this.scanner,
    required this.indexer,
    required this.permissions,
    MediaStorePort? mediaStore,
    Duration debounce = const Duration(seconds: 2),
  }) {
    scheduler = ScanScheduler(scanner: scanner, config: () => _config, mediaStore: mediaStore, debounce: debounce);
    _subs.add(
      scheduler.outcomes.listen((o) {
        if (o.trigger == ScanTrigger.mediaStoreChange) unawaited(_reindex().catchError((Object _) {}));
      }, onError: (Object _) {}),
    );
    _subs.add(settings.changes.where((k) => k.startsWith('library.')).listen((_) => unawaited(_refreshConfig())));
  }

  final OxwaldDatabase db;
  final AppSettings settings;
  final LibraryScanner scanner;
  final LibraryIndexer indexer;
  final PermissionsPort permissions;
  late final ScanScheduler scheduler;

  final _subs = <StreamSubscription<Object?>>[];
  ScanConfig _config = const ScanConfig();
  Future<void> _indexing = Future.value();
  bool _started = false;
  final _indexed = StreamController<IndexResult>.broadcast();

  /// Config used by the next scan.
  ScanConfig get config => _config;

  /// True once MediaStore change notifications are being followed.
  bool get started => _started;

  /// Every finished reindex (after any scan).
  Stream<IndexResult> get indexed => _indexed.stream;

  @override
  Stream<ScanProgress> get progress => scheduler.progress;

  /// Launch scan: incremental, only when the audio permission is granted. Returns null when not permitted.
  Future<ScanResult?> onLaunch() async {
    if (!await _permitted()) return null;
    _start();
    await _refreshConfig();
    final r = await scheduler.onLaunch();
    await _reindex();
    return r;
  }

  @override
  Future<ScanResult> rescan() async {
    if (await _permitted()) _start();
    await _refreshConfig();
    final r = await scheduler.rescanNow();
    await _reindex();
    return r;
  }

  /// Incremental scan on demand (after downloads), then reindex.
  Future<ScanResult> scanIncremental() async {
    if (await _permitted()) _start();
    await _refreshConfig();
    final r = await scheduler.request(ScanMode.incremental, ScanTrigger.manual);
    await _reindex();
    return r;
  }

  @override
  Future<({int tracks, int books})> libraryCounts() async {
    final tracks = await db.tracksDao.all(const TrackFilter(kind: TrackKind.music, hidden: null));
    final books = await db.booksDao.allBooks();
    return (tracks: tracks.length, books: books.length);
  }

  Future<bool> _permitted() async {
    try {
      return (await permissions.status()).canScan;
    } catch (_) {
      return false;
    }
  }

  void _start() {
    if (_started) return;
    _started = true;
    scheduler.start();
  }

  Future<void> _refreshConfig() async {
    try {
      _config = await settings.scanConfig();
    } catch (_) {
      // Keep the previous config (database closing).
    }
  }

  /// Serialized reindex; errors are reported to the caller but never break the chain.
  Future<void> _reindex() {
    final run = _indexing.then((_) async {
      final r = await indexer.reindex();
      if (!_indexed.isClosed) _indexed.add(r);
    });
    _indexing = run.catchError((Object _) {});
    return run;
  }

  Future<void> dispose() async {
    for (final s in _subs) {
      await s.cancel();
    }
    await scheduler.dispose();
    await _indexing;
    await _indexed.close();
    await scanner.dispose();
  }
}
