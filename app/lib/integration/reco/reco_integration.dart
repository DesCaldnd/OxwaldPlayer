import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show PlatformDispatcher;

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:oxwald_context/oxwald_context.dart' show ContextService;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_ml/oxwald_ml.dart' show TrackEmbedding;
import 'package:oxwald_player/oxwald_player.dart';
import 'package:oxwald_reco/oxwald_reco.dart';

import '../../domain/playback.dart';
import '../analysis/analysis_store.dart';
import '../playback/playback_service.dart';
import 'liked_at.dart';
import 'mood_labels.dart';
import 'reco_snapshot.dart';

/// `RecoHint` → the player badge (`PlaybackSnapshot.sourceHint`); `none` and null have no badge.
SourceHint? sourceHintFor(RecoHint? hint) => switch (hint) {
  RecoHint.newForYou => SourceHint.newForYou,
  RecoHint.longNotHeard => SourceHint.longNotHeard,
  RecoHint.none || null => null,
};

/// Wires the recommender (`packages/reco`) into the app: the «Волна» queue, the player badges and the mood label.
///
/// * A [RecoSnapshot] (library + embeddings + events + ratings → `Recommender`) is built at [start] and rebuilt
///   (debounced, vectors decoded in an isolate for big libraries) after tracks, embeddings, plays, ratings, the
///   similarity setting or the context model change. Generation is synchronous on the current snapshot.
/// * A `DynamicQueue` bound to `playback.queue` generates the recommendations; the playback service is told
///   (`externalRecommendations`) not to expect a `RecommendationSource`.
/// * Every recorded play feeds the session vector and, for tracks shown as «Новое для вас», the novelty bandit
///   (persisted under [banditKey] after each reaction).
class RecoIntegration {
  RecoIntegration._({
    required this.db,
    required this.settings,
    required this.playback,
    required ListeningContext Function() contextSnapshot,
    required RecoSnapshotBuilder builder,
    required this.bandit,
    required this.debounce,
    required math.Random? random,
    required String language,
  }) : _contextSnapshot = contextSnapshot,
       _builder = builder,
       _random = random,
       _language = language;

  /// Settings key of the persisted novelty bandit (JSON `{key: [a, b]}`).
  static const banditKey = 'reco.bandit';

  final OxwaldDatabase db;
  final AppSettings settings;
  final PlaybackService playback;

  /// Shared with every `Recommender` built here and with the `DynamicQueue`.
  final NoveltyBandit bandit;
  final Duration debounce;
  final ListeningContext Function() _contextSnapshot;
  final RecoSnapshotBuilder _builder;
  final math.Random? _random;

  late final DynamicQueue dynamicQueue;
  RecoSnapshot? _snapshot;
  final _session = <PlayEvent>[];
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _timer;
  Future<void>? _building;
  bool _dirty = false;
  bool _disposed = false;
  Future<void> _persisting = Future.value();
  Future<void> _likedSync = Future.value();

  double? _freshShare;
  final _freshChanges = StreamController<double?>.broadcast();
  final _snapshotChanges = StreamController<RecoSnapshot?>.broadcast();
  String _language;
  String? _moodLabel;
  int? _moodTrackId;
  final _moodChanges = StreamController<String?>.broadcast();

  /// Builds the first snapshot, binds the dynamic queue to `playback.queue` and installs the playback hooks.
  ///
  /// Pass [context] (`ContextService.snapshot()` is the generation context) or, in tests, [contextSnapshot].
  /// [language] is the mood label language (`ru` / `en`; default: the `ui.locale` setting, then the device).
  static Future<RecoIntegration> start({
    required OxwaldDatabase db,
    required AppSettings settings,
    required PlaybackService playback,
    ContextService? context,
    ListeningContext Function()? contextSnapshot,
    Duration debounce = const Duration(seconds: 3),
    RecoSnapshotBuilder? builder,
    math.Random? random,
    String? language,
    bool preferNative = true,
  }) async {
    assert(context != null || contextSnapshot != null, 'a ContextService or a contextSnapshot is required');
    final bandit = await _loadBandit(db);
    final locale = language ?? await _resolveLanguage(settings);
    final reco = RecoIntegration._(
      db: db,
      settings: settings,
      playback: playback,
      contextSnapshot: contextSnapshot ?? context!.snapshot,
      builder: builder ?? RecoSnapshotBuilder(db: db, preferNative: preferNative),
      bandit: bandit,
      debounce: debounce,
      random: random,
      language: locale,
    );
    await reco._init(languageFixed: language != null);
    return reco;
  }

  // ---------------------------------------------------------------- reading

  /// The current snapshot's recommender (null only before the first build).
  Recommender? get recommender => _snapshot?.recommender;

  RecoSnapshot? get snapshot => _snapshot;
  Stream<RecoSnapshot?> get snapshotChanges => _snapshotChanges.stream;

  /// Share of new tracks `q` drawn by the last generation (`waveFreshShareProvider`); null before the first one.
  double? get freshShare => _freshShare;
  Stream<double?> get freshShareChanges => _freshChanges.stream;

  /// Mood badge of the current track («тёмное · эпичное»); null when unknown.
  String? get moodLabel => _moodLabel;
  Stream<String?> get moodLabelChanges => _moodChanges.stream;

  /// Label for the 56 Jamendo classes in [language]; see [topMoodTags] for the structured form.
  static String? moodLabelFor(TrackEmbedding e, String language) => moodLabelOf(e, language: language);

  // ---------------------------------------------------------------- actions

  /// «Показано» callback of the queue screen (`QueueCallbacks.onRecommendationsSeen`): [lastVisibleIndex] is an
  /// index in `QueueState.active`; generated items up to it are fixed.
  void onRecommendationsSeen(int lastVisibleIndex) => dynamicQueue.markSeen(lastVisibleIndex);

  /// «Волна» from a track / «Похожие»: plays [trackId] and switches to Recommendations; the dynamic queue seeds
  /// itself with the track and generates the tail.
  Future<void> startWave(int trackId, {String? label}) async {
    await playback.playTracks([trackId], label: label, source: PlaySource.recommendations);
    await playback.setSourceMode(QueueSourceMode.recommendations);
  }

  /// Rebuilds the snapshot now (cancelling a pending debounce) and waits for it.
  Future<void> refresh() async {
    _timer?.cancel();
    _timer = null;
    _dirty = true;
    await _rebuild();
  }

  /// Completes when no rebuild is pending or running and the bandit is stored.
  Future<void> whenIdle() async {
    while (_timer?.isActive == true || _building != null || _dirty) {
      if (_timer?.isActive == true) {
        _timer!.cancel();
        _timer = null;
        _dirty = true;
      }
      await _rebuild();
    }
    await _persisting;
    await _likedSync;
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    for (final s in _subs) {
      await s.cancel();
    }
    dynamicQueue.dispose();
    playback.sourceHintOf = null;
    playback.onPlayRecorded = null;
    playback.externalRecommendations = false;
    await _building;
    await _persisting;
    await _likedSync;
    _snapshot?.dispose();
    _snapshot = null;
    await _freshChanges.close();
    await _snapshotChanges.close();
    await _moodChanges.close();
  }

  // -------------------------------------------------------------- internals

  Future<void> _init({required bool languageFixed}) async {
    try {
      await LikedAtStore(db).sync(); // Likes made before this feature get a time (now) once, not at every build.
    } catch (_) {}
    _snapshot = await _buildSnapshot();
    dynamicQueue = DynamicQueue(
      queue: playback.queue,
      generate: _generate,
      trackOf: _queueTrack,
      sessionVector: () {
        final r = recommender;
        return r == null ? null : sessionVectorOf(_session, r.vectors);
      },
      recentlyPlayed: _recentlyPlayed,
      bandit: bandit,
    );
    playback.externalRecommendations = true;
    playback.sourceHintOf = (uid) => sourceHintFor(dynamicQueue.hintFor(uid));
    playback.onPlayRecorded = _onPlay;

    _subs
      ..add(
        db
            .tableUpdates(TableUpdateQuery.onAllTables([db.tracks, db.embeddings, db.playEvents, db.trackStats]))
            .listen((_) => _markDirty()),
      )
      // Ratings changed anywhere (player, lists, tags) get a like time, like PlaylistService.rate records.
      ..add(db.tableUpdates(TableUpdateQuery.onTable(db.trackStats)).listen((_) => _syncLikedAt()))
      ..add(db.settingsDao.watchString(AnalysisStore.ctxMetaKey).skip(1).listen((_) => _markDirty()))
      ..add(db.settingsDao.watchString(AnalysisStore.pcaMetaKey).skip(1).listen((_) => _markDirty()))
      ..add(settings.watch(AppSettings.similarityAlpha).skip(1).listen((_) => _markDirty()))
      ..add(playback.snapshots.listen((s) => unawaited(_updateMood(s.current?.id))));
    if (!languageFixed) {
      _subs.add(
        settings.watch(AppSettings.locale).skip(1).listen((_) async {
          _language = await _resolveLanguage(settings);
          _moodTrackId = null;
          await _updateMood(playback.snapshot.current?.id);
        }),
      );
    }
    unawaited(_updateMood(playback.snapshot.current?.id));
  }

  Future<RecoSnapshot> _buildSnapshot() async =>
      _builder.build(bandit: bandit, moodWeight: await settings.get(AppSettings.similarityAlpha), random: _random);

  void _syncLikedAt() {
    if (_disposed) return;
    _likedSync = _likedSync
        .then((_) async {
          if (!_disposed) await LikedAtStore(db).sync();
        })
        .catchError((Object _) {});
  }

  void _markDirty() {
    if (_disposed) return;
    _dirty = true;
    _timer?.cancel();
    _timer = Timer(debounce, () {
      _timer = null;
      unawaited(_rebuild());
    });
  }

  Future<void> _rebuild() async {
    final running = _building;
    if (running != null) return running;
    final done = Completer<void>();
    _building = done.future;
    try {
      while (_dirty && !_disposed) {
        _dirty = false;
        try {
          final next = await _buildSnapshot();
          if (_disposed) {
            next.dispose();
            break;
          }
          final old = _snapshot;
          _snapshot = next;
          old?.dispose();
          if (!_snapshotChanges.isClosed) _snapshotChanges.add(next);
        } catch (_) {
          // Keep the previous snapshot; the next change retries.
        }
      }
    } finally {
      _building = null;
      done.complete();
    }
  }

  List<Recommendation> _generate(GenerateRequest r) {
    final rec = recommender;
    if (rec == null) return const [];
    final result = rec.generate(
      seeds: r.seeds,
      count: r.count,
      exclude: r.exclude,
      sessionVector: r.sessionVector,
      context: _contextSnapshot(),
      recentArtists: r.recentArtists,
    );
    final q = rec.lastNewShare;
    if (q != _freshShare && !_freshChanges.isClosed) {
      _freshShare = q;
      _freshChanges.add(q);
    }
    return result;
  }

  QueueTrack _queueTrack(int id) {
    final artist = recommender?.tracks[id]?.displayArtist.trim().toLowerCase();
    return QueueTrack(id, artistKey: artist == null || artist.isEmpty ? null : artist);
  }

  Set<int> _recentlyPlayed() {
    final from = db.clock.nowMs() - _builder.recentWindow.inMilliseconds;
    return {
      for (final e in [...?_snapshot?.recentEvents, ..._session])
        if (e.startedAt >= from) e.trackId,
    };
  }

  void _onPlay(PlayEvent event, int? uid) {
    _session.add(event);
    if (uid != null && dynamicQueue.recordPlay(uid, event)) {
      final json = jsonEncode(bandit.toJson());
      _persisting = _persisting.then((_) => db.settingsDao.setString(banditKey, json)).catchError((Object _) {});
    }
  }

  Future<void> _updateMood(int? trackId) async {
    if (trackId == _moodTrackId || _disposed) return;
    _moodTrackId = trackId;
    String? label;
    if (trackId != null) {
      try {
        final row = await db.embeddingsDao.get(trackId);
        if (row != null) {
          label = moodLabelOf(
            TrackEmbedding.fromBlobs(
              backbone: row.backbone,
              mood: row.mood,
              style: row.style,
              valence: row.valence,
              arousal: row.arousal,
              modelVer: row.modelVer,
            ),
            language: _language,
          );
        }
      } catch (_) {
        label = null;
      }
    }
    if (_disposed || _moodTrackId != trackId) return; // another track became current meanwhile
    if (label != _moodLabel) {
      _moodLabel = label;
      _moodChanges.add(label);
    }
  }

  static Future<NoveltyBandit> _loadBandit(OxwaldDatabase db) async {
    final raw = await db.settingsDao.getString(banditKey);
    if (raw == null) return NoveltyBandit();
    try {
      return NoveltyBandit.fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
    } on Object {
      return NoveltyBandit();
    }
  }

  static Future<String> _resolveLanguage(AppSettings settings) async {
    final tag = await settings.get(AppSettings.locale);
    final code = (tag == 'system' ? PlatformDispatcher.instance.locale.languageCode : tag)
        .split(RegExp('[-_]'))
        .first
        .toLowerCase();
    return code == 'en' ? 'en' : 'ru';
  }
}
