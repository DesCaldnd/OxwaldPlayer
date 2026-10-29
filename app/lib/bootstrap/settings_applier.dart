import 'dart:async';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_platform/oxwald_platform.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../integration/audio_engine.dart';

/// Applies playback settings live (§5): crossfade (0 = gapless) → engine, focus-loss behaviour and duck level →
/// audio focus, hidden queue → queue controller.
///
/// [AppSettings.gapless] needs no call: the engine is gapless whenever crossfade is 0.
class PlaybackSettingsApplier {
  PlaybackSettingsApplier({
    required this.settings,
    required this.engine,
    required this.focus,
    required QueueController Function() queue,
  }) : _queue = queue;

  final AppSettings settings;
  final AudioEngine engine;
  final AudioFocusPlatform focus;
  final QueueController Function() _queue;
  final _subs = <StreamSubscription<Object?>>[];

  FocusLossBehavior _behavior = AppSettings.focusLossBehavior.defaultValue;
  double _duck = AppSettings.duckLevel.defaultValue;

  /// Applies the current values, then follows changes.
  Future<void> start() async {
    await applyCrossfade(await settings.get(AppSettings.crossfadeSec));
    _behavior = await settings.get(AppSettings.focusLossBehavior);
    _duck = await settings.get(AppSettings.duckLevel);
    await _configureFocus();
    applyHiddenQueue(await settings.get(AppSettings.hiddenQueue));

    _subs
      ..add(_follow<int>(AppSettings.crossfadeSec, applyCrossfade))
      ..add(
        _follow<FocusLossBehavior>(AppSettings.focusLossBehavior, (v) {
          _behavior = v;
          return _configureFocus();
        }),
      )
      ..add(
        _follow<double>(AppSettings.duckLevel, (v) {
          _duck = v;
          return _configureFocus();
        }),
      )
      ..add(_follow<bool>(AppSettings.hiddenQueue, (v) async => applyHiddenQueue(v)));
  }

  /// Re-applies state that [PlaybackService.restore] may overwrite (the saved queue carries its own hidden flag).
  Future<void> reapplyQueue() async => applyHiddenQueue(await settings.get(AppSettings.hiddenQueue));

  Future<void> applyCrossfade(int seconds) => engine.setCrossfade(Duration(seconds: seconds));

  void applyHiddenQueue(bool hidden) {
    final q = _queue();
    if (q.state.hidden != hidden) q.setHidden(hidden);
  }

  Future<void> _configureFocus() async {
    try {
      await focus.configure(behavior: _behavior, duckLevel: _duck);
    } catch (_) {
      // Platform not ready (tests / no plugin); the defaults stay in effect.
    }
  }

  /// Skips the first (current) value: [start] applied it already.
  StreamSubscription<T> _follow<T>(Setting<T> s, Future<void> Function(T value) apply) =>
      settings.watch(s).skip(1).listen((v) => unawaited(apply(v).catchError((Object _) {})), onError: (Object _) {});

  Future<void> dispose() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
  }
}
