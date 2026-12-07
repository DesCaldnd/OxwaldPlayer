import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_infra/oxwald_infra.dart' show AppSettings;

import '../../domain/discover.dart';
import '../../domain/providers.dart';

/// Reads / writes the explicit consent (`AppSettings.onlineRecommendations`).
abstract interface class DiscoverConsentStore {
  Future<bool> read();

  Future<void> write(bool value);
}

class SettingsConsentStore implements DiscoverConsentStore {
  SettingsConsentStore(this.settings);

  final AppSettings settings;

  @override
  Future<bool> read() => settings.get(AppSettings.onlineRecommendations);

  @override
  Future<void> write(bool value) => settings.set(AppSettings.onlineRecommendations, value);
}

final discoverConsentStoreProvider = Provider<DiscoverConsentStore>(
  (ref) => SettingsConsentStore(ref.watch(appSettingsProvider)),
);

enum DownloadPhase { running, done, failed }

class DiscoverDownload {
  const DiscoverDownload(this.phase, [this.progress = 0]);

  final DownloadPhase phase;

  /// 0..1 while running.
  final double progress;
}

class DiscoverState {
  const DiscoverState({this.consent, this.loading = false, this.feed, this.failed = false, this.downloads = const {}});

  /// null while the setting is being read.
  final bool? consent;
  final bool loading;
  final DiscoverFeed? feed;

  /// Building the feed threw (library unreadable).
  final bool failed;
  final Map<String, DiscoverDownload> downloads;

  DiscoverState copyWith({
    bool? consent,
    bool? loading,
    DiscoverFeed? feed,
    bool clearFeed = false,
    bool? failed,
    Map<String, DiscoverDownload>? downloads,
  }) => DiscoverState(
    consent: consent ?? this.consent,
    loading: loading ?? this.loading,
    feed: clearFeed ? null : (feed ?? this.feed),
    failed: failed ?? this.failed,
    downloads: downloads ?? this.downloads,
  );
}

final discoverControllerProvider = NotifierProvider<DiscoverController, DiscoverState>(DiscoverController.new);

/// Consent gate, feed loading (cache-first), downloads with progress.
class DiscoverController extends Notifier<DiscoverState> {
  bool _disposed = false;

  @override
  DiscoverState build() {
    ref.onDispose(() => _disposed = true);
    unawaited(_init());
    return const DiscoverState();
  }

  Future<void> _init() async {
    final consent = await ref.read(discoverConsentStoreProvider).read();
    if (_disposed) return;
    state = state.copyWith(consent: consent);
    if (consent) await load();
  }

  /// The user accepted the consent screen.
  Future<void> grantConsent() async {
    await ref.read(discoverConsentStoreProvider).write(true);
    if (_disposed) return;
    state = state.copyWith(consent: true);
    await load();
  }

  /// Turns the feature off and forgets the in-memory feed.
  Future<void> revokeConsent() async {
    await ref.read(discoverConsentStoreProvider).write(false);
    if (_disposed) return;
    state = state.copyWith(consent: false, clearFeed: true, failed: false, loading: false);
  }

  Future<void> load({bool refresh = false}) async {
    if (state.consent != true || state.loading) return;
    state = state.copyWith(loading: true, failed: false);
    try {
      final feed = await ref.read(discoverRepositoryProvider).load(refresh: refresh);
      if (_disposed || state.consent != true) return;
      state = state.copyWith(loading: false, feed: feed);
    } on Object {
      if (_disposed) return;
      state = state.copyWith(loading: false, failed: true);
    }
  }

  void _setDownload(String id, DiscoverDownload d) {
    if (_disposed) return;
    state = state.copyWith(downloads: {...state.downloads, id: d});
  }

  /// Downloads a free item; progress / result land in [DiscoverState.downloads].
  Future<void> download(DiscoverItem item) async {
    if (!item.canDownload || state.downloads[item.id]?.phase == DownloadPhase.running) return;
    _setDownload(item.id, const DiscoverDownload(DownloadPhase.running));
    try {
      await ref
          .read(discoverRepositoryProvider)
          .download(item, onProgress: (p) => _setDownload(item.id, DiscoverDownload(DownloadPhase.running, p)));
      _setDownload(item.id, const DiscoverDownload(DownloadPhase.done, 1));
    } on Object catch (e, st) {
      debugPrint('Discover download failed for ${item.id}: $e\n$st');
      _setDownload(item.id, const DiscoverDownload(DownloadPhase.failed));
    }
  }
}
