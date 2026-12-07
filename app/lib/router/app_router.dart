import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/books/book_player_screen.dart';
import '../features/books/books_screen.dart';
import '../features/discover/discover_screen.dart';
import '../features/equalizer/eq_screen.dart';
import '../features/lyrics/lyrics_screen.dart';
import '../features/music/music_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/player/player_screen.dart';
import '../features/playlists/playlist_screen.dart';
import '../features/playlists/playlists_screen.dart';
import '../features/queue/queue_screen.dart';
import '../features/settings/me_tab_placeholder.dart';
import '../features/settings/settings_screen.dart';
import '../features/stats/stats_screen.dart';
import '../features/tag_editor/tag_editor_screen.dart';
import '../features/transfer/transfer_screen.dart';
import '../features/stats/track_stats_screen.dart';
import '../integration/ecosystem/account_page.dart';
import '../integration/ecosystem/account_providers.dart';
import '../integration/ui_callbacks/ui_callbacks.dart' show rootNavigatorKeyProvider;
import '../integration/ui_callbacks/ui_callbacks_providers.dart' show musicCallbacksProvider;
import '../ui/screens/placeholder_tab_screen.dart';
import '../ui/shell/app_shell.dart';
import 'app_routes.dart';

export 'app_routes.dart';

/// Builds the app router: a [StatefulShellRoute] with one branch per
/// [AppTab] (each keeps its own navigator & state) plus a root-level
/// `/player` route that slides up over the shell.
///
/// [tabBuilders] overrides tab root screens (feature screens / tests).
/// [showOnboarding] starts at `/onboarding` (first launch, see `needsOnboarding`).
GoRouter buildAppRouter({
  AppTab initialTab = AppTab.music,
  bool showOnboarding = false,
  Map<AppTab, WidgetBuilder> tabBuilders = const {},
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  final rootKey = navigatorKey ?? GlobalKey<NavigatorState>(debugLabel: 'root');
  return GoRouter(
    navigatorKey: rootKey,
    initialLocation: showOnboarding ? OnboardingScreen.location : initialTab.path,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          for (final tab in AppTab.values)
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: tab.path,
                  builder: (context, state) => tabBuilders[tab]?.call(context) ?? PlaceholderTabScreen(tab: tab),
                ),
              ],
            ),
        ],
      ),
      GoRoute(
        path: AppRoutes.player,
        parentNavigatorKey: rootKey,
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          child: const PlayerScreen(),
          transitionsBuilder: (context, animation, secondary, child) => SlideTransition(
            position: Tween(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(animation),
            child: child,
          ),
        ),
      ),
      GoRoute(
        path: PlayerScreen.queueLocation,
        parentNavigatorKey: rootKey,
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          child: const QueueScreen(),
          transitionsBuilder: (context, animation, secondary, child) => SlideTransition(
            position: Tween(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(animation),
            child: child,
          ),
        ),
      ),
      GoRoute(
        path: BookPlayerScreen.routePath,
        parentNavigatorKey: rootKey,
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          child: BookPlayerScreen(bookId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1),
          transitionsBuilder: (context, animation, secondary, child) => SlideTransition(
            position: Tween(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(animation),
            child: child,
          ),
        ),
      ),
      GoRoute(
        path: PlaylistScreen.routePath,
        parentNavigatorKey: rootKey,
        builder: (context, state) => PlaylistScreen(playlistId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1),
      ),
      GoRoute(
        path: AppRoutes.account,
        parentNavigatorKey: rootKey,
        builder: (context, state) => Consumer(
          builder: (context, ref, _) {
            final account = ref.watch(playerAccountProvider);
            if (account == null) return const SizedBox.shrink();
            return PlayerAccountPage(account: account, sync: ref.watch(playerSyncProvider));
          },
        ),
      ),
      GoRoute(
        path: SettingsScreen.location,
        parentNavigatorKey: rootKey,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: SettingsScreen.transferLocation,
        parentNavigatorKey: rootKey,
        builder: (context, state) => const TransferScreen(),
      ),
      GoRoute(
        path: EqualizerScreen.location,
        parentNavigatorKey: rootKey,
        builder: (context, state) => const EqualizerScreen(),
      ),
      GoRoute(
        path: StatsScreen.location,
        parentNavigatorKey: rootKey,
        builder: (context, state) => const StatsScreen(),
      ),
      GoRoute(
        path: TrackStatsScreen.routePattern,
        parentNavigatorKey: rootKey,
        builder: (context, state) => TrackStatsScreen(trackId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1),
      ),
      GoRoute(
        path: LyricsScreen.location,
        parentNavigatorKey: rootKey,
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          child: const LyricsScreen(),
          transitionsBuilder: (context, animation, secondary, child) => SlideTransition(
            position: Tween(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(animation),
            child: child,
          ),
        ),
      ),
      GoRoute(
        path: TagEditorScreen.location,
        parentNavigatorKey: rootKey,
        builder: (context, state) =>
            TagEditorScreen(trackIds: state.extra is List<int> ? state.extra! as List<int> : const []),
      ),
      GoRoute(
        path: OnboardingScreen.location,
        parentNavigatorKey: rootKey,
        builder: (context, state) => const OnboardingScreen(),
      ),
    ],
  );
}

/// App-wide router instance.
final Provider<GoRouter> appRouterProvider = Provider<GoRouter>((ref) {
  final router = buildAppRouter(
    navigatorKey: ref.read(rootNavigatorKeyProvider),
    tabBuilders: {
      AppTab.music: (_) => Consumer(builder: (_, ref, _) => MusicScreen(callbacks: ref.watch(musicCallbacksProvider))),
      AppTab.books: (_) => const BooksScreen(),
      AppTab.playlists: (_) => const PlaylistsScreen(),
      AppTab.discover: (_) => const DiscoverScreen(),
      AppTab.me: (_) => const MeTabPlaceholder(),
    },
  );
  ref.onDispose(router.dispose);
  return router;
});
