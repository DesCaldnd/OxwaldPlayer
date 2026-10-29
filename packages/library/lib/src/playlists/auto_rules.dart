/// Autoplaylists: rules, their JSON form (`playlist.rule`) and evaluation over
/// in-memory inputs (§10.1). Pure Dart.
library;

import 'dart:convert';

import 'package:oxwald_core/oxwald_core.dart';

import 'mood.dart';

/// Built-in autoplaylists.
enum AutoPlaylistKind {
  /// «Понравившиеся»: liked tracks, newest like first.
  liked('liked'),

  /// «Недавно добавленные»: added in the last [AutoRule.days] days.
  recentlyAdded('recent'),

  /// «Часто слушаю»: most counted listens in the last [AutoRule.days] days.
  frequent('frequent'),

  /// «Ни разу не слушал»: music without counted listens.
  neverPlayed('never_played'),

  /// «Спокойное».
  moodCalm('mood_calm'),

  /// «Энергичное».
  moodEnergetic('mood_energetic'),

  /// «Грустное».
  moodSad('mood_sad');

  const AutoPlaylistKind(this.id);

  /// Stable identifier stored in the rule JSON.
  final String id;

  MoodKind? get mood => switch (this) {
    moodCalm => MoodKind.calm,
    moodEnergetic => MoodKind.energetic,
    moodSad => MoodKind.sad,
    _ => null,
  };

  static AutoPlaylistKind? byId(String id) {
    for (final k in values) {
      if (k.id == id) return k;
    }
    return null;
  }
}

/// A rule stored in `playlist.rule` as JSON:
/// `{"v":1,"type":"frequent","days":90,"min_plays":3,"limit":100}`.
///
/// Versioning: [version] is written as `v`. Decoding accepts any version ≤
/// [currentVersion] (missing `v` = 1) and fills absent fields with the
/// defaults of that kind; a newer version or unknown type decodes to null so
/// an old app leaves such rows untouched instead of misreading them.
class AutoRule {
  const AutoRule(this.kind, {this.days, this.minPlays, this.limit});

  /// Default parameters of [kind]: liked — no cap; recently added — 30 days,
  /// 200 tracks; frequent — 90 days, ≥ 3 listens, 100 tracks; never played —
  /// no cap; moods — 100 tracks.
  factory AutoRule.defaults(AutoPlaylistKind kind) => switch (kind) {
    AutoPlaylistKind.liked => const AutoRule(AutoPlaylistKind.liked),
    AutoPlaylistKind.recentlyAdded => const AutoRule(AutoPlaylistKind.recentlyAdded, days: 30, limit: 200),
    AutoPlaylistKind.frequent => const AutoRule(AutoPlaylistKind.frequent, days: 90, minPlays: 3, limit: 100),
    AutoPlaylistKind.neverPlayed => const AutoRule(AutoPlaylistKind.neverPlayed),
    _ => AutoRule(kind, limit: 100),
  };

  static const currentVersion = 1;

  final AutoPlaylistKind kind;

  /// Look-back window (recently added, frequent).
  final int? days;

  /// Minimum counted listens in the window (frequent).
  final int? minPlays;

  /// Maximum number of tracks; null = unlimited.
  final int? limit;

  /// Whether evaluation needs play events in the window.
  bool get needsEvents => kind == AutoPlaylistKind.frequent;

  /// Whether evaluation needs mood profiles.
  bool get needsMoods => kind.mood != null;

  String encode() =>
      jsonEncode({'v': currentVersion, 'type': kind.id, 'days': ?days, 'min_plays': ?minPlays, 'limit': ?limit});

  /// Null for null/blank/malformed input, an unknown type or a newer version.
  static AutoRule? decode(String? json) {
    if (json == null || json.trim().isEmpty) return null;
    try {
      final m = jsonDecode(json);
      if (m is! Map<String, Object?>) return null;
      final v = m['v'] ?? 1;
      if (v is! int || v < 1 || v > currentVersion) return null;
      final type = m['type'];
      final kind = type is String ? AutoPlaylistKind.byId(type) : null;
      if (kind == null) return null;
      final d = AutoRule.defaults(kind);
      int? read(String key, int? fallback) => m.containsKey(key) ? m[key] as int? : fallback;
      return AutoRule(
        kind,
        days: read('days', d.days),
        minPlays: read('min_plays', d.minPlays),
        limit: read('limit', d.limit),
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is AutoRule &&
      other.kind == kind &&
      other.days == days &&
      other.minPlays == minPlays &&
      other.limit == limit;

  @override
  int get hashCode => Object.hash(kind, days, minPlays, limit);

  @override
  String toString() => 'AutoRule(${encode()})';
}

/// Everything rules are evaluated over. Load only what the rule needs
/// ([AutoRule.needsEvents], [AutoRule.needsMoods]).
class AutoPlaylistInputs {
  const AutoPlaylistInputs({
    required this.tracks,
    required this.nowMs,
    this.ratings = const {},
    this.likedAt = const {},
    this.playCounts = const {},
    this.events = const [],
    this.moods = const {},
  });

  /// Library tracks (present ones). Hidden tracks and books are skipped by
  /// every rule.
  final List<Track> tracks;
  final int nowMs;

  /// Track id → rating (absent = none).
  final Map<int, Rating> ratings;

  /// Track id → when it was liked (ms); liked tracks without an entry sort
  /// after dated ones.
  final Map<int, int> likedAt;

  /// Track id → all-time counted listens (`track_stats.plays`).
  final Map<int, int> playCounts;

  /// Play events (only counted ones inside a rule's window are used).
  final Iterable<PlayEvent> events;
  final Map<int, MoodProfile> moods;
}

/// Evaluates [AutoRule]s. Ties are always broken by id so results are stable.
class AutoPlaylistEvaluator {
  const AutoPlaylistEvaluator({this.moodRules = const MoodRules()});

  final MoodRules moodRules;

  static const _dayMs = 24 * 60 * 60 * 1000;

  List<Track> evaluate(AutoRule rule, AutoPlaylistInputs inputs) {
    final pool = inputs.tracks.where((t) => !t.hidden && t.kind == TrackKind.music);
    final List<Track> out;
    switch (rule.kind) {
      case AutoPlaylistKind.liked:
        out = pool.where((t) => inputs.ratings[t.id] == Rating.like).toList()
          ..sort((a, b) {
            final la = inputs.likedAt[a.id], lb = inputs.likedAt[b.id];
            if (la != lb) {
              if (la == null) return 1;
              if (lb == null) return -1;
              return lb.compareTo(la);
            }
            return _newestAdded(a, b);
          });
      case AutoPlaylistKind.recentlyAdded:
        final from = inputs.nowMs - (rule.days ?? 30) * _dayMs;
        out = pool.where((t) => t.addedAt >= from).toList()..sort(_newestAdded);
      case AutoPlaylistKind.frequent:
        final from = inputs.nowMs - (rule.days ?? 90) * _dayMs;
        final counts = <int, int>{}, last = <int, int>{};
        for (final e in inputs.events) {
          if (!e.counted || e.startedAt < from || e.startedAt > inputs.nowMs) continue;
          counts[e.trackId] = (counts[e.trackId] ?? 0) + 1;
          if (e.startedAt > (last[e.trackId] ?? -1)) last[e.trackId] = e.startedAt;
        }
        final min = rule.minPlays ?? 3;
        out = pool.where((t) => (counts[t.id] ?? 0) >= min).toList()
          ..sort((a, b) {
            final c = counts[b.id]!.compareTo(counts[a.id]!);
            if (c != 0) return c;
            final l = last[b.id]!.compareTo(last[a.id]!);
            return l != 0 ? l : a.id.compareTo(b.id);
          });
      case AutoPlaylistKind.neverPlayed:
        final played = {
          for (final e in inputs.events)
            if (e.counted) e.trackId,
        };
        out = pool.where((t) => (inputs.playCounts[t.id] ?? 0) == 0 && !played.contains(t.id)).toList()
          ..sort(_newestAdded);
      case AutoPlaylistKind.moodCalm || AutoPlaylistKind.moodEnergetic || AutoPlaylistKind.moodSad:
        final mood = rule.kind.mood!;
        final scored =
            <(Track, double)>[
              for (final t in pool)
                if (inputs.moods[t.id] case final m? when moodRules.matches(mood, m)) (t, moodRules.score(mood, m)),
            ]..sort((a, b) {
              final s = b.$2.compareTo(a.$2);
              return s != 0 ? s : a.$1.id.compareTo(b.$1.id);
            });
        out = [for (final s in scored) s.$1];
    }
    final limit = rule.limit;
    return limit != null && out.length > limit ? out.sublist(0, limit) : out;
  }

  static int _newestAdded(Track a, Track b) {
    final c = b.addedAt.compareTo(a.addedAt);
    return c != 0 ? c : b.id.compareTo(a.id);
  }
}
