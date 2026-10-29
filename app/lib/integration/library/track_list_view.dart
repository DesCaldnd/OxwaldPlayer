import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals, mapEquals, setEquals;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';

import '../../domain/library_repository.dart';
import 'library_collation.dart';

/// Builds the sorted, filtered list of one [TrackQuery] from three
/// independently updated inputs: the matching tracks, plays/ratings and the
/// analyzed ids.
///
/// Plays, ratings and analysis change far more often than tracks (every
/// play, every analyzed file), so the expensive part — collation keys and,
/// for orders that do not depend on stats, the sort itself — is cached per
/// [tracks] list and reused until the tracks change.
class TrackListView {
  TrackListView(this.query, this._collator);

  final TrackQuery query;
  final LibraryCollator _collator;

  List<Track>? _tracks;
  Map<int, PlaysAndRating>? _stats;
  Set<int>? _analyzed;
  List<_Entry>? _entries;

  bool get _orderUsesStats => query.sort == TrackSort.plays || query.sort == TrackSort.rating;

  /// All three inputs have arrived.
  bool get ready => _tracks != null && _stats != null && _analyzed != null;

  set tracks(List<Track> value) {
    _tracks = value;
    _entries = null;
  }

  set stats(Map<int, PlaysAndRating> value) => _stats = value;
  set analyzed(Set<int> value) => _analyzed = value;

  /// The current list; call only when [ready].
  List<TrackListItem> build() {
    final stats = _stats!;
    final analyzed = _analyzed!;
    final entries = _entries ??= _prepare(_tracks!);
    for (final e in entries) {
      final s = stats[e.track.id];
      e
        ..plays = s?.plays ?? 0
        ..rating = s?.rating ?? Rating.none;
    }
    if (_orderUsesStats) entries.sort(_comparator());
    final keep = switch (query.filter) {
      TrackFilterKind.neverPlayed => (_Entry e) => e.plays == 0,
      TrackFilterKind.liked => (_Entry e) => e.rating == Rating.like,
      TrackFilterKind.all || TrackFilterKind.hidden => null,
    };
    return [
      for (final e in entries)
        if (keep == null || keep(e))
          TrackListItem(track: e.track, plays: e.plays, rating: e.rating, analyzed: analyzed.contains(e.track.id)),
    ];
  }

  List<_Entry> _prepare(List<Track> tracks) {
    final byArtist = query.sort == TrackSort.artist;
    final entries = [
      for (final t in tracks)
        _Entry(
          t,
          _collator.key(t.title),
          byArtist ? _collator.key(t.displayArtist) : '',
          byArtist ? _collator.key(t.album) : '',
        ),
    ];
    if (!_orderUsesStats) entries.sort(_comparator());
    return entries;
  }

  /// Order by the query's key; ties fall back to title, then id (ascending
  /// whatever `descending` says). Artist order also groups by album, disc
  /// and track number.
  int Function(_Entry, _Entry) _comparator() {
    final sign = query.descending ? -1 : 1;
    int byTitle(_Entry a, _Entry b) {
      final c = a.title.compareTo(b.title);
      return c != 0 ? c : a.track.id.compareTo(b.track.id);
    }

    int Function(_Entry, _Entry) primary(int Function(_Entry) value) => (a, b) {
      final c = value(a).compareTo(value(b)) * sign;
      return c != 0 ? c : byTitle(a, b);
    };

    return switch (query.sort) {
      TrackSort.title => (a, b) {
        final c = a.title.compareTo(b.title) * sign;
        return c != 0 ? c : a.track.id.compareTo(b.track.id);
      },
      TrackSort.artist => (a, b) {
        var c = a.artist.compareTo(b.artist) * sign;
        if (c != 0) return c;
        c = a.album.compareTo(b.album);
        if (c != 0) return c;
        c = (a.track.discNo ?? 0).compareTo(b.track.discNo ?? 0);
        if (c != 0) return c;
        c = (a.track.trackNo ?? 0).compareTo(b.track.trackNo ?? 0);
        return c != 0 ? c : byTitle(a, b);
      },
      TrackSort.dateAdded => primary((e) => e.track.addedAt),
      TrackSort.plays => primary((e) => e.plays),
      TrackSort.duration => primary((e) => e.track.durationMs),
      TrackSort.rating => primary((e) => e.rating.value),
    };
  }

  /// Emits [build] whenever any input stream emits (once all have).
  static Stream<List<TrackListItem>> watch({
    required TrackQuery query,
    required LibraryCollator collator,
    required Stream<List<Track>> tracks,
    required Stream<Map<int, PlaysAndRating>> stats,
    required Stream<Set<int>> analyzed,
  }) {
    final view = TrackListView(query, collator);
    // `notifyUpdates('embedding')` / unrelated stats writes re-run the queries with an identical result: drop those
    // before they cost a full list rebuild.
    stats = stats.distinct(mapEquals);
    analyzed = analyzed.distinct(setEquals);
    tracks = tracks.distinct(listEquals);
    final subs = <StreamSubscription<Object>>[];
    late final StreamController<List<TrackListItem>> out;
    void update(void Function() apply) {
      apply();
      if (view.ready) out.add(view.build());
    }

    out = StreamController<List<TrackListItem>>(
      onListen: () {
        subs
          ..add(tracks.listen((v) => update(() => view.tracks = v), onError: out.addError))
          ..add(stats.listen((v) => update(() => view.stats = v), onError: out.addError))
          ..add(analyzed.listen((v) => update(() => view.analyzed = v), onError: out.addError));
      },
      onPause: () {
        for (final s in subs) {
          s.pause();
        }
      },
      onResume: () {
        for (final s in subs) {
          s.resume();
        }
      },
      onCancel: () => Future.wait([for (final s in subs) s.cancel()]),
    );
    return out.stream;
  }
}

class _Entry {
  _Entry(this.track, this.title, this.artist, this.album);

  final Track track;
  final String title;
  final String artist;
  final String album;
  int plays = 0;
  Rating rating = Rating.none;
}
