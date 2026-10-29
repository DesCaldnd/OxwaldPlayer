import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/library_repository.dart';
import '../../l10n/l10n.dart';

/// Row subtitle «Исполнитель · 3:41 · ♥ · не играл».
String musicTrackSubtitle(AppLocalizations l10n, TrackListItem item) {
  final artist = item.track.displayArtist;
  final parts = <String>[
    if (artist.isNotEmpty) artist,
    formatDuration(item.track.durationMs),
    if (item.rating == Rating.like) l10n.musicTrackLikedSuffix,
    if (item.plays == 0) l10n.musicTrackNeverPlayed,
  ];
  return parts.reduce(l10n.commonMetaJoin);
}

/// Summary «4 830 треков · 312 ч».
String musicSummaryText(AppLocalizations l10n, LibraryCounts counts) =>
    l10n.musicSummary(l10n.commonTracks(counts.tracks), (counts.totalMs / Duration.millisecondsPerHour).round());
