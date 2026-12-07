import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_design/oxwald_design.dart';

import '../../features/player/mini_player_binding.dart';
import '../../l10n/l10n.dart';
import '../../router/app_routes.dart';
import '../theme/app_theme.dart';
import '../widgets/mini_player.dart';

/// Scaffold around the tab branches: content, mini player (when something is
/// playing) and the bottom navigation.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _openPlayer(BuildContext context, WidgetRef ref) => context.push(miniPlayerRoute(ref));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final nowPlaying = ref.watch(miniPlayerViewModelProvider(l10n));
    return OxwaldScaffold(
      body: navigationShell,
      destinations: [
        for (final tab in AppTab.values)
          OxwaldNavDestination(icon: tab.icon, selectedIcon: tab.activeIcon, label: tab.label(l10n)),
      ],
      selectedIndex: navigationShell.currentIndex,
      onDestinationSelected: (index) => navigationShell.goBranch(
        index,
        // Re-tapping the active tab pops it to its root.
        initialLocation: index == navigationShell.currentIndex,
      ),
      bottomOverlay: nowPlaying == null
          ? null
          : SafeArea(
              top: false,
              bottom: !context.oxBreakpoint.isCompact,
              child: Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s4),
                // Keep progress updates from repainting the navigation.
                child: RepaintBoundary(
                  child: MiniPlayer(
                    viewModel: nowPlaying,
                    onTap: () => _openPlayer(context, ref),
                    onExpand: () => _openPlayer(context, ref),
                    onPlayPause: () => miniPlayerPlayPause(ref),
                    onNext: () => miniPlayerNext(ref),
                  ),
                ),
              ),
            ),
    );
  }
}
