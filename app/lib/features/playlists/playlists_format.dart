import 'package:flutter/material.dart';

import '../../domain/playlists.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';

/// Total duration «3 ч 41 мин» / «42 мин» / «2 ч».
String playlistDuration(AppLocalizations l10n, int ms) {
  final minutes = (ms / Duration.millisecondsPerMinute).round();
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return l10n.commonDurationM(m);
  if (m == 0) return l10n.commonDurationH(h);
  return l10n.commonDurationHm(h, m);
}

/// «58 треков · 3 ч 41 мин»; just the count for an empty playlist.
String playlistSubtitle(AppLocalizations l10n, PlaylistSummary p) {
  final count = l10n.commonTracks(p.trackCount);
  return p.totalMs <= 0 ? count : l10n.commonMetaJoin(count, playlistDuration(l10n, p.totalMs));
}

/// Mood autoplaylists are shown in their own row.
bool isMoodKind(AutoPlaylistKind? kind) =>
    kind == AutoPlaylistKind.moodCalm || kind == AutoPlaylistKind.moodEnergetic || kind == AutoPlaylistKind.moodSad;

/// Localized name of an autoplaylist; a manual or unknown one keeps its stored name.
String playlistDisplayName(AppLocalizations l10n, PlaylistSummary p) => switch (p.autoKind) {
  AutoPlaylistKind.liked => l10n.playlistsLiked,
  AutoPlaylistKind.recentlyAdded => l10n.playlistsRecentlyAdded,
  AutoPlaylistKind.frequent => l10n.playlistsFrequent,
  AutoPlaylistKind.neverPlayed => l10n.playlistsNeverPlayed,
  AutoPlaylistKind.moodCalm => l10n.playlistsMoodCalm,
  AutoPlaylistKind.moodEnergetic => l10n.playlistsMoodEnergetic,
  AutoPlaylistKind.moodSad => l10n.playlistsMoodSad,
  null => p.name,
};

/// Gradient of a smart-playlist card.
List<Color> smartGradient(AutoPlaylistKind? kind) => switch (kind) {
  AutoPlaylistKind.liked => AppColors.smartLiked,
  AutoPlaylistKind.recentlyAdded => AppColors.smartEvening,
  AutoPlaylistKind.frequent => AppColors.coverGradients[0],
  AutoPlaylistKind.neverPlayed => AppColors.smartUnplayed,
  AutoPlaylistKind.moodCalm => AppColors.coverGradients[2],
  AutoPlaylistKind.moodEnergetic => AppColors.coverGradients[1],
  AutoPlaylistKind.moodSad => AppColors.coverGradients[5],
  null => AppColors.coverGradients[0],
};
