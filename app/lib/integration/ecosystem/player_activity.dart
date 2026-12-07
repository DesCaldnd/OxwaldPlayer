import 'dart:async';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_proto/oxwald_proto.dart';

import '../../domain/books.dart';
import '../../domain/playback.dart';
import '../ecosystem_intents/player_links.dart';
import 'pass_account.dart';
import 'player_identity.dart';

typedef _Identity = ({String user, String device});
typedef _Progress = ({int? bookId, Track? track, int percent});

/// Publishes at most one current Player card per account/device. OxwaldPass
/// replaces that card when playback switches between a track and an audiobook.
final class PlayerActivity {
  PlayerActivity(
    this._account,
    this._db,
    this._playback,
    this._books,
    AppSettings settings, {
    ActivityServiceClient? client,
  }) : _service = client ?? ActivityServiceClient(_account.channel) {
    _account.addListener(_schedule);
    _playbackChanges = _playback.snapshots.listen((_) => _schedule());
    _preferenceChanges = settings.watch(AppSettings.shareActivityCard).listen((enabled) {
      _enabled = enabled;
      _schedule();
    });
    _schedule();
  }

  final PlayerAccount _account;
  final OxwaldDatabase _db;
  final PlaybackFacade _playback;
  final BookPlayback _books;
  final ActivityServiceClient _service;
  late final StreamSubscription<PlaybackSnapshot> _playbackChanges;
  late final StreamSubscription<bool> _preferenceChanges;
  Timer? _timer;
  _Identity? _identity;
  _Progress? _sent;
  DateTime? _sentAt;
  DateTime? _retryAt;
  bool _enabled = false;
  bool _sending = false;
  bool _disposed = false;

  static const _progressInterval = Duration(seconds: 30);
  static const _renewalInterval = Duration(minutes: 30);

  _Identity? get _accountIdentity {
    final user = _account.userId;
    final device = _account.deviceId;
    return user == null || device == null ? null : (user: user, device: device);
  }

  _Progress? _current() {
    final book = _books.state;
    if (book != null) {
      if (_ended(book.positionMs, book.totalMs, book.playing)) return null;
      return (bookId: book.bookId, track: null, percent: _percent(book.positionMs, book.totalMs));
    }

    final playback = _playback.snapshot;
    final track = playback.current;
    if (track == null || track.kind != TrackKind.music) return null;
    final total = playback.durationMs > 0 ? playback.durationMs : track.durationMs;
    if (_ended(playback.positionMs, total, playback.playing)) return null;
    return (bookId: null, track: track, percent: _percent(playback.positionMs, total));
  }

  void _schedule() {
    if (_disposed) return;
    final identity = _accountIdentity;
    if (_identity != identity) {
      _identity = identity;
      _sent = null;
      _sentAt = null;
      _retryAt = null;
      _timer?.cancel();
      _timer = null;
    }
    if (_sending || identity == null || !_account.isOnline) return;

    final next = _enabled ? _current() : null;
    final last = _sent;
    if (next == null && last == null) return;

    final now = DateTime.now();
    final retry = _retryAt;
    if (retry != null && retry.isAfter(now)) {
      _wait(retry.difference(now));
      return;
    }
    if (next != null && last != null && _sameMedia(next, last)) {
      final interval = next.percent == last.percent ? _renewalInterval : _progressInterval;
      final elapsed = now.difference(_sentAt!);
      if (elapsed < interval) {
        _wait(interval - elapsed);
        return;
      }
    }

    _timer?.cancel();
    _timer = null;
    _sending = true;
    unawaited(_send(identity, next));
  }

  bool _sameMedia(_Progress a, _Progress b) => a.bookId == b.bookId && a.track?.id == b.track?.id;

  void _wait(Duration duration) {
    _timer?.cancel();
    _timer = Timer(duration, () {
      _timer = null;
      _schedule();
    });
  }

  Future<void> _send(_Identity identity, _Progress? next) async {
    try {
      final options = await _account.authenticatedOptions();
      if (_disposed || _accountIdentity != identity || !_account.isOnline) return;
      if (next == null) {
        await _service.clearActivityCard(
          ClearActivityCardRequest(appId: playerAppId, cardId: identity.device),
          options: options,
        );
      } else {
        final book = next.bookId == null ? null : await _db.booksDao.bookById(next.bookId!);
        final title = book?.title ?? next.track?.title;
        if (_disposed || _accountIdentity != identity || !_account.isOnline || !_enabled) return;
        if (title == null || title.trim().isEmpty) {
          _retryAt = DateTime.now().add(_progressInterval);
          return;
        }
        final link = book != null ? playerBookLink(book) : playerTrackLink(next.track!);
        await _service.upsertActivityCard(
          UpsertActivityCardRequest(
            card: ActivityCard(
              appId: playerAppId,
              deviceId: identity.device,
              title: title.trim(),
              subtitle: book?.author ?? next.track?.artist,
              progress: next.percent / 100,
              deepLink: link.toString(),
            ),
          ),
          options: options,
        );
      }
      if (_identity == identity) {
        _sent = next;
        _sentAt = DateTime.now();
        _retryAt = null;
      }
    } on Exception {
      if (_identity == identity) _retryAt = DateTime.now().add(_progressInterval);
    } finally {
      _sending = false;
      _schedule();
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _timer?.cancel();
    _account.removeListener(_schedule);
    await _playbackChanges.cancel();
    await _preferenceChanges.cancel();
  }
}

bool _ended(int position, int duration, bool playing) => !playing && duration > 0 && position >= duration;

int _percent(int position, int duration) => duration <= 0 ? 0 : (100 * position ~/ duration).clamp(0, 100);
