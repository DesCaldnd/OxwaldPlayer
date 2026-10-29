import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../features/music/music_sheets.dart';
import '../../features/queue/queue_providers.dart';
import '../../router/app_router.dart';
import 'ui_callbacks.dart';

/// Shared [UiCallbacks] of the app.
final Provider<UiCallbacks> uiCallbacksProvider = Provider<UiCallbacks>(
  (ref) => UiCallbacks.forApp(ref, () => ref.read(appRouterProvider)),
);

/// `MusicScreen(callbacks: ...)` of the music tab.
final Provider<MusicCallbacks> musicCallbacksProvider = Provider<MusicCallbacks>(
  (ref) => ref.watch(uiCallbacksProvider).musicCallbacks(),
);

/// Provider overrides the bootstrap adds to its `ProviderScope`.
List<Override> uiCallbackOverrides() => [
  queueCallbacksProvider.overrideWith((ref) => ref.watch(uiCallbacksProvider).queueCallbacks()),
];
