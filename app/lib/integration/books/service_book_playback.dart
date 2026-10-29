import 'dart:async';

import 'package:oxwald_infra/oxwald_infra.dart';

import '../../domain/books.dart';
import '../playback/playback_service.dart';

/// [BookPlayback] over [PlaybackService]: the playing book's state is derived from the service's
/// snapshots and book session; the skip lengths come from [AppSettings].
///
/// [states] is a broadcast stream without replay (read [state] for the current value); consecutive nulls
/// are collapsed. Call [dispose] to release the subscriptions.
class ServiceBookPlayback implements BookPlayback {
  ServiceBookPlayback(this._service, this._settings) {
    _subs
      ..add(_service.snapshots.listen((_) => _update()))
      ..add(
        _settings.watch(AppSettings.skipBackSec).listen((v) {
          _back = v;
          _update();
        }),
      )
      ..add(
        _settings.watch(AppSettings.skipForwardSec).listen((v) {
          _forward = v;
          _update();
        }),
      );
  }

  final PlaybackService _service;
  final AppSettings _settings;
  final _subs = <StreamSubscription<Object?>>[];
  final _out = StreamController<BookPlaybackState?>.broadcast();
  int _back = AppSettings.skipBackSec.defaultValue;
  int _forward = AppSettings.skipForwardSec.defaultValue;
  bool _lastNull = true;

  @override
  Stream<BookPlaybackState?> get states => _out.stream;

  @override
  BookPlaybackState? get state {
    final p = _service.bookPosition;
    if (p == null) return null;
    final s = _service.snapshot;
    return BookPlaybackState(
      bookId: p.bookId,
      chapterIdx: p.chapterIdx,
      positionMs: p.positionMs,
      totalMs: p.totalMs,
      speed: s.speed,
      playing: s.playing,
      skipBackSec: _back,
      skipForwardSec: _forward,
    );
  }

  void _update() {
    if (_out.isClosed) return;
    final s = state;
    if (s == null && _lastNull) return;
    _lastNull = s == null;
    _out.add(s);
  }

  @override
  Future<void> playBook(int bookId, {int? fromChapter, int? positionMs}) =>
      _service.playBook(bookId, fromChapter: fromChapter, positionMs: positionMs);

  @override
  Future<void> seekBook(int positionMs) => _service.seekBook(positionMs);

  @override
  Future<void> skipBack() => _service.skipBack();

  @override
  Future<void> skipForward() => _service.skipForward();

  Future<void> dispose() async {
    for (final s in _subs) {
      await s.cancel();
    }
    await _out.close();
  }
}
