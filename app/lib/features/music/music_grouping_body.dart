import 'package:flutter/material.dart';

import 'music_albums_view.dart';
import 'music_artists_view.dart';
import 'music_folders_view.dart';
import 'music_providers.dart';
import 'music_recommended_view.dart';
import 'music_sheets.dart';

/// Content slot for the Рекомендованное / Папки / Исполнители / Альбомы chips (§3.3).
class MusicGroupingBody extends StatelessWidget {
  const MusicGroupingBody({super.key, required this.grouping, this.callbacks = const MusicCallbacks()});

  /// Never [MusicGrouping.all] (that one is the all-tracks list).
  final MusicGrouping grouping;

  /// Track-menu hooks for the track rows inside the views.
  final MusicCallbacks callbacks;

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: ValueKey('music-grouping-${grouping.name}'),
    child: switch (grouping) {
      MusicGrouping.recommended => MusicRecommendedView(callbacks: callbacks),
      MusicGrouping.folders => MusicFoldersView(callbacks: callbacks),
      MusicGrouping.artists => const MusicArtistsView(),
      MusicGrouping.albums || MusicGrouping.all => const MusicAlbumsView(),
    },
  );
}
