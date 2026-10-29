import 'package:flutter/material.dart';

import 'music_providers.dart';

/// Content slot for the Папки / Исполнители / Альбомы chips (§3.3).
///
/// TODO(music-grouping): implement folders (design 01), artists and albums
/// (design 02) views. Placeholder until then.
class MusicGroupingBody extends StatelessWidget {
  const MusicGroupingBody({super.key, required this.grouping});

  /// Never [MusicGrouping.all] (that one is the all-tracks list).
  final MusicGrouping grouping;

  @override
  Widget build(BuildContext context) => SizedBox.expand(key: ValueKey('music-grouping-${grouping.name}'));
}
