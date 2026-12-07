import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:oxwald_app/domain/books.dart';
import 'package:oxwald_app/domain/playback.dart';
import 'package:oxwald_app/integration/ecosystem/pass_account.dart';
import 'package:oxwald_app/integration/ecosystem/player_activity.dart';
import 'package:oxwald_app/integration/ecosystem/player_identity.dart';
import 'package:oxwald_app/integration/ecosystem_intents/player_links.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_proto/oxwald_proto.dart';

void main() {
  test('opt-in and sign-in gate publication, then a book replaces the playing track', () async {
    final db = OxwaldDatabase(NativeDatabase.memory());
    final settings = AppSettings(db);
    final account = _Account();
    final playback = _Playback();
    final books = _Books();
    final client = _ActivityClient();
    final binding = PlayerActivity(account, db, playback, books, settings, client: client);
    addTearDown(() async {
      await binding.dispose();
      await playback.changes.close();
      account.changes.dispose();
      await settings.dispose();
      await db.close();
    });

    const track = Track(
      id: 8,
      path: '/local/device/music/file.mp3',
      size: 20,
      mtime: 1,
      addedAt: 1,
      title: 'A track',
      artist: 'Its artist',
      durationMs: 2000,
    );
    playback.update(const PlaybackSnapshot(current: track, positionMs: 1000, playing: true));
    await pumpEventQueue();
    expect(client.upserts, isEmpty);
    expect(await settings.get(AppSettings.shareActivityCard), isFalse);

    await settings.set(AppSettings.shareActivityCard, true);
    await pumpEventQueue();
    expect(client.upserts, isEmpty);

    account.connect();
    await pumpEventQueue();
    final music = client.upserts.single;
    expect(music.appId, playerAppId);
    expect(music.deviceId, account.deviceId);
    expect(music.title, track.title);
    expect(music.subtitle, track.artist);
    expect(music.progress, 0.5);
    expect(music.deepLink, playerTrackLink(track).toString());
    expect(music.deepLink, isNot(contains(track.path)));

    const book = Book(id: 5, title: 'A book', author: 'Its author', totalMs: 5000, updatedAt: 1);
    await db.booksDao.insertBook(book);
    books.state = const BookPlaybackState(bookId: 5, chapterIdx: 1, positionMs: 1250, totalMs: 5000, playing: true);
    playback.update(const PlaybackSnapshot(playing: true));
    await pumpEventQueue();
    final bookCard = client.upserts.last;
    expect(client.upserts, hasLength(2));
    expect(bookCard.deviceId, music.deviceId);
    expect(bookCard.title, book.title);
    expect(bookCard.progress, 0.25);
    expect(bookCard.deepLink, playerBookLink(book).toString());

    await settings.set(AppSettings.shareActivityCard, false);
    await pumpEventQueue();
    expect(client.clears.single.cardId, account.deviceId);
    expect(client.clears.single.appId, playerAppId);
    expect(client.upserts, hasLength(2));
  });

  test('pause retains a card, completion clears it', () async {
    final db = OxwaldDatabase(NativeDatabase.memory());
    final settings = AppSettings(db);
    final account = _Account()..connect();
    final playback = _Playback();
    final client = _ActivityClient();
    await settings.set(AppSettings.shareActivityCard, true);
    final binding = PlayerActivity(account, db, playback, _Books(), settings, client: client);
    addTearDown(() async {
      await binding.dispose();
      await playback.changes.close();
      account.changes.dispose();
      await settings.dispose();
      await db.close();
    });

    const track = Track(id: 1, title: 'Song', path: '/track.mp3', size: 10, mtime: 1, addedAt: 1, durationMs: 1000);
    playback.update(const PlaybackSnapshot(current: track, positionMs: 100, playing: true));
    await pumpEventQueue();
    playback.update(const PlaybackSnapshot(current: track, positionMs: 100));
    await pumpEventQueue();
    expect(client.upserts, hasLength(1));
    expect(client.clears, isEmpty);

    playback.update(const PlaybackSnapshot(current: track, positionMs: 1000));
    await pumpEventQueue();
    expect(client.clears, hasLength(1));
  });
}

final class _Account extends Fake implements PlayerAccount {
  final changes = ChangeNotifier();
  bool _online = false;

  void connect() {
    _online = true;
    changes.notifyListeners();
  }

  @override
  String? get userId => _online ? 'test-user' : null;
  @override
  String? get deviceId => _online ? '41d267c0-9038-46bd-9982-6d3db429cbab' : null;
  @override
  bool get isOnline => _online;

  @override
  Future<CallOptions> authenticatedOptions() async => CallOptions(metadata: {'authorization': 'Bearer test-session'});

  @override
  void addListener(VoidCallback listener) => changes.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => changes.removeListener(listener);
}

final class _Playback extends Fake implements PlaybackFacade {
  final changes = StreamController<PlaybackSnapshot>.broadcast();

  @override
  PlaybackSnapshot snapshot = const PlaybackSnapshot();

  @override
  Stream<PlaybackSnapshot> get snapshots => changes.stream;

  void update(PlaybackSnapshot value) {
    snapshot = value;
    changes.add(value);
  }
}

final class _Books extends Fake implements BookPlayback {
  @override
  BookPlaybackState? state;
}

final class _ActivityClient extends Fake implements ActivityServiceClient {
  final upserts = <ActivityCard>[];
  final clears = <ClearActivityCardRequest>[];

  @override
  ResponseFuture<UpsertActivityCardResponse> upsertActivityCard(
    UpsertActivityCardRequest request, {
    CallOptions? options,
  }) {
    expect(options?.metadata['authorization'], 'Bearer test-session');
    upserts.add(request.card);
    return _Response(UpsertActivityCardResponse(card: request.card));
  }

  @override
  ResponseFuture<ClearActivityCardResponse> clearActivityCard(
    ClearActivityCardRequest request, {
    CallOptions? options,
  }) {
    expect(options?.metadata['authorization'], 'Bearer test-session');
    clears.add(request);
    return _Response(ClearActivityCardResponse(cleared: true));
  }
}

final class _Response<T> extends Fake implements ResponseFuture<T> {
  _Response(this.value);

  final T value;

  @override
  Future<R> then<R>(FutureOr<R> Function(T) onValue, {Function? onError}) =>
      Future.value(value).then(onValue, onError: onError);
}
