import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/books/book_player_screen.dart';
import '../features/books/books_screen.dart';
import '../features/music/music_screen.dart';
import '../features/player/player_screen.dart';
import '../features/queue/queue_screen.dart';
import '../ui/screens/placeholder_tab_screen.dart';
import '../ui/shell/app_shell.dart';
import 'app_routes.dart';

export 'app_routes.dart';

/// Builds the app router: a [StatefulShellRoute] with one branch per
/// [AppTab] (each keeps its own navigator & state) plus a root-level
/// `/player` route that slides up over the shell.
///
/// [tabBuilders] overrides tab root screens (feature screens / tests).
GoRouter buildAppRouter({
  AppTab initialTab = AppTab.music,
  Map<AppTab, WidgetBuilder> tabBuilders = const {},
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  final rootKey = navigatorKey ?? GlobalKey<NavigatorState>(debugLabel: 'root');
  return GoRouter(
    navigatorKey: rootKey,
    initialLocation: initialTab.path,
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
    ],
  );
}

/// App-wide router instance.
final appRouterProvider = Provider<GoRouter>((ref) {
  final router = buildAppRouter(
    tabBuilders: {AppTab.music: (_) => const MusicScreen(), AppTab.books: (_) => const BooksScreen()},
  );
  ref.onDispose(router.dispose);
  return router;
});
