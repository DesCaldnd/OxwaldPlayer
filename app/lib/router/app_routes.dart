import 'package:flutter/material.dart';

import '../l10n/l10n.dart';

/// Bottom-nav tabs in display order.
enum AppTab {
  music('/music', Icons.music_note_outlined, Icons.music_note),
  books('/books', Icons.menu_book_outlined, Icons.menu_book),
  playlists('/playlists', Icons.queue_music_outlined, Icons.queue_music),
  discover('/discover', Icons.explore_outlined, Icons.explore),
  me('/me', Icons.bar_chart_outlined, Icons.bar_chart);

  const AppTab(this.path, this.icon, this.activeIcon);

  /// Route path of the tab root.
  final String path;
  final IconData icon;
  final IconData activeIcon;

  /// Localized tab label.
  String label(AppLocalizations l10n) => switch (this) {
    AppTab.music => l10n.navMusic,
    AppTab.books => l10n.navBooks,
    AppTab.playlists => l10n.navPlaylists,
    AppTab.discover => l10n.navDiscover,
    AppTab.me => l10n.navMe,
  };
}

/// Non-tab routes.
abstract final class AppRoutes {
  static const String account = '/account';

  /// Full-screen player (outside the shell).
  static const String player = '/player';
}
