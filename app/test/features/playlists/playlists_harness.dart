import 'dart:math' show Random;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:oxwald_app/domain/providers.dart';
import 'package:oxwald_app/features/playlists/playlist_screen.dart';
import 'package:oxwald_app/features/playlists/playlists_ports.dart';
import 'package:oxwald_app/features/playlists/playlists_providers.dart';
import 'package:oxwald_app/features/playlists/playlists_screen.dart';
import 'package:oxwald_app/l10n/l10n.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../fakes/fakes.dart';

/// Records picker requests and answers with the configured paths.
class FakeFilePicker implements PlaylistFilePicker {
  String? playlistFile;
  String? exportDir;
  String? coverImage;
  int fileCalls = 0, dirCalls = 0, coverCalls = 0;

  @override
  Future<String?> pickPlaylistFile() async {
    fileCalls++;
    return playlistFile;
  }

  @override
  Future<String?> pickExportDirectory() async {
    dirCalls++;
    return exportDir;
  }

  @override
  Future<String?> pickCoverImage() async {
    coverCalls++;
    return coverImage;
  }
}

class PlaylistsHarness {
  PlaylistsHarness({FakePlaylistsRepository? repo, FakePlaybackFacade? playback, FakeFilePicker? picker})
    : repo = repo ?? FakePlaylistsRepository(tracks: [for (var i = 1; i <= 12; i++) _track(i)]),
      playback = playback ?? FakePlaybackFacade(),
      picker = picker ?? FakeFilePicker();

  final FakePlaylistsRepository repo;
  final FakePlaybackFacade playback;
  final FakeFilePicker picker;

  static Track _track(int i) =>
      fakeTrack(i, title: 'Song $i', artist: 'Artist ${i % 3}', durationMs: 180000 + i * 1000);

  List<Override> get overrides => [
    ...fakePlaylistOverrides(repo),
    playbackProvider.overrideWithValue(playback),
    playlistFilePickerProvider.overrideWithValue(picker),
    playlistsRandomProvider.overrideWithValue(_FixedRandom()),
  ];

  /// Pumps [child] at [textScale] inside the themed, localized app.
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    double textScale = 1.0,
    Locale locale = const Locale('ru'),
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          theme: buildDarkTheme(),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: c!,
          ),
          home: Scaffold(body: child),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// Pumps the playlists tab with the `/playlist/:id` route, like the app router.
  Future<void> pumpRouted(WidgetTester tester, {double textScale = 1.0, String initial = '/'}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(path: '/', builder: (_, _) => const PlaylistsScreen()),
        GoRoute(
          path: PlaylistScreen.routePath,
          builder: (_, s) => PlaylistScreen(playlistId: int.parse(s.pathParameters['id']!)),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp.router(
          routerConfig: router,
          theme: buildDarkTheme(),
          locale: const Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: c!,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }
}

class _FixedRandom implements Random {
  @override
  int nextInt(int max) => max - 1;

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;
}
