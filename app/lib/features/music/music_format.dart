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

final _storageRoot = RegExp(r'^/(?:storage/(?:emulated/\d+|[^/]+)|sdcard|mnt/sdcard)(?=/|$)');

/// Parent folder of [path] as the small subtitle of a folder row: «Music/Rock» for `/storage/emulated/0/Music/Rock/Metal`.
/// The storage root is dropped and long paths keep their last three segments («…/A/B/C»). Empty for a top-level folder.
String musicFolderParentPath(String path) {
  var p = path.replaceAll(RegExp(r'/+$'), '');
  final cut = p.lastIndexOf('/');
  if (cut <= 0) return '';
  p = p.substring(0, cut).replaceFirst(_storageRoot, '');
  final segments = p.split('/').where((s) => s.isNotEmpty).toList();
  if (segments.isEmpty) return '';
  return segments.length > 3 ? '…/${segments.sublist(segments.length - 3).join('/')}' : segments.join('/');
}
