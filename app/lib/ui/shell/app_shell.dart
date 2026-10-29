import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/l10n.dart';
import '../../router/app_routes.dart';
import '../../state/now_playing.dart';
import '../theme/app_theme.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/mini_player.dart';

/// Scaffold around the tab branches: content, mini player (when something is
/// playing) and the bottom navigation.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _openPlayer(BuildContext context) => context.push(AppRoutes.player);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final nowPlaying = ref.watch(nowPlayingProvider);
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: ColoredBox(
        color: context.tokens.bg,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (nowPlaying != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s4),
                child: MiniPlayer(
                  viewModel: nowPlaying,
                  onTap: () => _openPlayer(context),
                  onExpand: () => _openPlayer(context),
                  onPlayPause: () =>
                      ref.read(nowPlayingProvider.notifier).togglePlayPause(),
                  onNext: () =>
                      ref.read(nowPlayingProvider.notifier).skipNext(),
                ),
              ),
            AppBottomNav(
              semanticLabel: l10n.navSections,
              showTopBorder: nowPlaying == null,
              currentIndex: navigationShell.currentIndex,
              items: [
                for (final tab in AppTab.values)
                  AppNavItem(
                    icon: tab.icon,
                    activeIcon: tab.activeIcon,
                    label: tab.label(l10n),
                  ),
              ],
              onSelected: (index) => navigationShell.goBranch(
                index,
                // Re-tapping the active tab pops it to its root.
                initialLocation: index == navigationShell.currentIndex,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
