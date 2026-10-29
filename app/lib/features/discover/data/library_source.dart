import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_stats/oxwald_stats.dart' show StatsPeriod;

import '../../../domain/discover.dart';
import '../../../domain/library_repository.dart';
import '../../../domain/stats.dart';

/// Likes weigh this many plays in an artist's weight.
const int discoverLikeWeight = 3;

/// Builds [DiscoverLibrary] from the library and listening stats: weight = plays + 3 × liked tracks.
/// Only names are read; nothing leaves the device here.
Future<DiscoverLibrary> loadDiscoverLibrary(LibraryRepository library, StatsRepository stats) async {
  final artists = await library.watchArtists().first;
  final albums = await library.watchAlbums().first;
  final liked = await library.watchTracks(const TrackQuery(filter: TrackFilterKind.liked)).first;
  final top = (await stats.userStats(StatsPeriod.allTime)).topArtists;

  final weight = <String, double>{};
  for (final e in top) {
    weight[e.key] = (weight[e.key] ?? 0) + e.listens;
  }
  for (final item in liked) {
    final a = item.track.displayArtist;
    if (a.trim().isEmpty) continue;
    weight[a] = (weight[a] ?? 0) + discoverLikeWeight;
  }
  final seeds = [
    for (final e in weight.entries)
      if (e.value > 0) SeedArtist(e.key, e.value),
  ]..sort((a, b) => b.weight.compareTo(a.weight));

  final owned = <String, List<String>>{};
  for (final a in albums) {
    (owned[a.artist] ??= []).add(a.title);
  }
  return DiscoverLibrary(
    topArtists: seeds,
    ownedArtists: {for (final a in artists) a.name},
    ownedAlbums: owned,
  );
}
