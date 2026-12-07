import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';

import '../../bootstrap/scan_wiring.dart';
import '../../features/books/book_player_screen.dart';
import '../../router/app_routes.dart';
import '../ecosystem/pass_account.dart';
import '../playback/playback_service.dart';
import 'player_links.dart';

enum PlayerIntegrationPrompt { play, importDirectory, allowTorrent }

/// Receives the Android application's optional ecosystem entry points.
class PlayerIntegrationBinding {
  PlayerIntegrationBinding({
    required this.account,
    required this.db,
    required this.settings,
    required this.scan,
    required this.playback,
    required this.navigate,
    required this.confirm,
  });

  final PlayerAccount? account;
  final OxwaldDatabase db;
  final AppSettings settings;
  final LibraryScanController scan;
  final PlaybackService playback;
  final void Function(String) navigate;
  final Future<bool> Function(PlayerIntegrationPrompt, String) confirm;

  static const _channel = MethodChannel('com.oxwald.player/integrations');
  static const _paths = PathNormalizer();
  static const _torrentDeliveryRoot = '/storage/emulated/0/Download/OxwaldTorrent';
  static const _allowTorrentKey = 'device.integrations.torrent_delivery';
  var _disposed = false;
  var _draining = false;
  var _drainAgain = false;

  bool get _authorized => !_disposed && account?.isAuthenticated == true;

  void start() {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler(_handleCall);
    account?.addListener(_accountChanged);
    _accountChanged();
  }

  void dispose() {
    if (!Platform.isAndroid) return;
    _disposed = true;
    account?.removeListener(_accountChanged);
    _channel.setMethodCallHandler(null);
    unawaited(_updateAuthorization(false));
  }

  void _accountChanged() {
    unawaited(_updateAuthorization(_authorized));
    if (_authorized) unawaited(_drain());
  }

  Future<void> _updateAuthorization(bool authorized) async {
    try {
      await _channel.invokeMethod<void>('setAuthorized', authorized);
    } on MissingPluginException {
      // The data-only bootstrap has no Android activity.
    } on PlatformException catch (error) {
      debugPrint('Player integration authorization failed (${error.code})');
    }
  }

  Future<Object?> _handleCall(MethodCall call) async {
    switch (call.method) {
      case 'incoming':
        if (_authorized) unawaited(_drain());
        return null;
      case 'audioPlayback':
        final playing = call.arguments;
        return _authorized && playing is bool && await playback.setExternalPlayback(playing);
      default:
        throw MissingPluginException(call.method);
    }
  }

  Future<void> _drain() async {
    if (_draining) {
      _drainAgain = true;
      return;
    }
    _draining = true;
    try {
      do {
        _drainAgain = false;
        final links = await _channel.invokeListMethod<Map<Object?, Object?>>('takePending') ?? const [];
        for (final item in links) {
          if (!_authorized) return;
          try {
            if (item['content'] case final String token) {
              if (!await confirm(PlayerIntegrationPrompt.play, '')) continue;
              if (!_authorized) return;
              final file = await _channel.invokeMethod<String>('copyAudio', token);
              if (file != null) await _openFile(file, confirmedContent: true);
            } else if (item['link'] case final String value) {
              if (parsePlayerLink(value) case final link?) await _dispatch(link);
            }
          } on Exception catch (error) {
            debugPrint('Player integration request failed (${error.runtimeType})');
          }
        }
      } while (_authorized && _drainAgain);
    } on MissingPluginException {
      // The data-only bootstrap has no Android activity.
    } on PlatformException catch (error) {
      debugPrint('Player integration channel failed (${error.code})');
    } finally {
      _draining = false;
    }
  }

  Future<void> _dispatch(PlayerLink link) async {
    switch (link.kind) {
      case PlayerLinkKind.openBook:
        final id = int.tryParse(link.value);
        final book = id == null
            ? (await db.booksDao.allBooks())
                  .where((book) => playerBookLink(book).pathSegments.last == link.value)
                  .firstOrNull
            : await db.booksDao.bookById(id);
        if (_authorized && book != null) navigate(BookPlayerScreen.location(book.id));
      case PlayerLinkKind.openTrack:
        final id = int.tryParse(link.value);
        final track = id == null
            ? (await db.tracksDao.all())
                  .where((track) => playerTrackLink(track).pathSegments.last == link.value)
                  .firstOrNull
            : await db.tracksDao.byId(id);
        if (track != null && await confirm(PlayerIntegrationPrompt.play, track.title)) await _playTrack(track);
      case PlayerLinkKind.importAudioDirectory:
        await _importBookDirectory(localPath(link.value)!);
      case PlayerLinkKind.playFile:
        await _openFile(localPath(link.value)!);
    }
  }

  Future<void> _importBookDirectory(String path) async {
    final canonical = _paths.normalize(await Directory(path).resolveSymbolicLinks());
    final roots = await settings.get(AppSettings.scanRoots);
    final torrentFolder = canonical != _torrentDeliveryRoot && isSameOrUnder(canonical, _torrentDeliveryRoot);
    final configured = roots.any((root) => isSameOrUnder(canonical, _paths.normalize(root)));
    if (!torrentFolder && !configured) return;
    if (torrentFolder) {
      final enabled = await db.settingsDao.getBool(_allowTorrentKey) ?? false;
      if (!enabled) {
        if (!await confirm(PlayerIntegrationPrompt.allowTorrent, '') || !_authorized) return;
        await db.settingsDao.setBool(_allowTorrentKey, true);
      }
    } else if (!await confirm(PlayerIntegrationPrompt.importDirectory, canonical.split('/').last) || !_authorized) {
      return;
    }
    if (!configured) await _addScanRoot(canonical);
    await scan.scanIncremental();
    final folder = await db.foldersDao.byPath(canonical);
    if (folder == null) return;
    final tracks = await db.tracksDao.tracksInFolder(folder.id, recursive: true);
    final ids = [
      for (final track in tracks)
        if (track.kind != TrackKind.book && !track.kindManual) track.id,
    ];
    if (ids.isNotEmpty) {
      await db.tracksDao.setKindManual(ids, TrackKind.book);
      await scan.reindexImportedAudio();
    }
    if (_authorized) navigate(AppTab.books.path);
  }

  Future<void> _openFile(String path, {bool confirmedContent = false}) async {
    final canonical = _paths.normalize(await File(path).resolveSymbolicLinks());
    final directory = parentDir(canonical);
    if (!confirmedContent) {
      final roots = await settings.get(AppSettings.scanRoots);
      final configured = roots.any((root) => isSameOrUnder(directory, _paths.normalize(root)));
      if (!configured && !isSameOrUnder(directory, _torrentDeliveryRoot)) return;
      if (!await confirm(PlayerIntegrationPrompt.play, canonical.split('/').last) || !_authorized) return;
    }
    await _addScanRoot(directory);
    await scan.scanIncremental();
    await _playTrack(await db.tracksDao.byPath(canonical));
  }

  Future<void> _addScanRoot(String path) async {
    final roots = await settings.get(AppSettings.scanRoots);
    if (!roots.any((root) => isSameOrUnder(path, _paths.normalize(root)))) {
      await settings.set(AppSettings.scanRoots, [...roots, path]);
    }
  }

  Future<void> _playTrack(Track? track) async {
    if (!_authorized || track == null) return;
    if (track.kind == TrackKind.book) {
      for (final book in await db.booksDao.allBooks()) {
        final chapters = await db.booksDao.chapters(book.id);
        if (!chapters.any((chapter) => chapter.trackId == track.id)) continue;
        if (!_authorized) return;
        await playback.playBook(book.id);
        if (_authorized) navigate(BookPlayerScreen.location(book.id));
        return;
      }
    }
    if (!_authorized) return;
    await playback.playTracks([track.id]);
    if (_authorized) navigate(AppRoutes.player);
  }
}
