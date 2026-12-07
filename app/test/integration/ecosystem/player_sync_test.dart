import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:oxwald_app/integration/ecosystem/pass_account.dart';
import 'package:oxwald_app/integration/ecosystem/pass_auth.dart';
import 'package:oxwald_app/integration/ecosystem/player_sync.dart';
import 'package:oxwald_app/integration/ecosystem/sync_data.dart';
import 'package:oxwald_auth/oxwald_auth.dart' show InMemorySecureStorage;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_vault/oxwald_vault.dart';

class _SharedVault implements PlayerSyncVault {
  PlayerSyncBlob? _blob;
  Future<void> Function()? beforeWrite;
  int conflicts = 0;

  @override
  Future<bool> exists() async => _blob != null;

  @override
  Future<PlayerSyncBlob?> read() async => _blob;

  @override
  Future<void> write(PlayerSyncData data, int version) async {
    final otherDevice = beforeWrite;
    beforeWrite = null;
    await otherDevice?.call();
    final latest = _blob?.version ?? 0;
    if (version != latest) {
      conflicts++;
      throw VaultVersionConflictException(expectedVersion: version, actualVersion: latest);
    }
    _blob = (data: (jsonDecode(jsonEncode(data.toJson())) as Map).cast<String, dynamic>(), version: latest + 1);
  }
}

Track _track(String path, {String hash = 'same-head'}) => Track(
  id: 0,
  path: path,
  size: 1,
  mtime: 1,
  durationMs: 180000,
  title: 'Song',
  artist: 'Artist',
  headHash: hash,
  addedAt: 1,
);

PlayEvent _play(String id, int trackId) => PlayEvent(
  id: id,
  trackId: trackId,
  startedAt: 100,
  endedAt: 30200,
  playedMs: 30100,
  durationMs: 180000,
  endReason: EndReason.completed,
  source: PlaySource.library,
);

Future<int> _book(OxwaldDatabase db, int trackId, {required int progress, required int updated}) async {
  final id = await db.booksDao.insertBook(
    Book(
      id: 0,
      title: 'Book',
      author: 'Writer',
      totalMs: 180000,
      positionMs: progress,
      status: progress == 0 ? BookStatus.notStarted : BookStatus.listening,
      updatedAt: updated,
    ),
  );
  await db.booksDao.setChapters(id, [
    BookChapter(bookId: id, idx: 0, trackId: trackId, title: '1', startMs: 0, endMs: 180000),
  ]);
  return id;
}

void main() {
  late OxwaldDatabase left;
  late OxwaldDatabase right;
  late FakeClock firstTime;
  late FakeClock secondTime;
  late _SharedVault vault;

  setUp(() {
    firstTime = FakeClock(DateTime.fromMillisecondsSinceEpoch(1000));
    secondTime = FakeClock(DateTime.fromMillisecondsSinceEpoch(2000));
    final previous = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    try {
      left = OxwaldDatabase(NativeDatabase.memory(), clock: firstTime);
      right = OxwaldDatabase(NativeDatabase.memory(), clock: secondTime);
    } finally {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = previous;
    }
    vault = _SharedVault();
  });

  tearDown(() async {
    await left.close();
    await right.close();
  });

  test('incompatible decrypted fields fail before modifying the local data', () {
    final payload = const PlayerSyncData().toJson();
    payload['books'] = {
      'bad-book': {'total': 'missing-duration'},
    };
    expect(() => PlayerSyncData.fromJson(payload), throwsFormatException);
  });

  test('preserves both devices across a version conflict and resolves explicit rating removal', () async {
    final source = (await left.tracksDao.upsertAll([_track('/phone-a/song.mp3')])).single;
    final target = (await right.tracksDao.upsertAll([
      _track('/phone-b/unrelated.mp3', hash: 'unrelated').copyWith(title: 'Another song'),
      _track('/phone-b/moved/song.mp3'),
    ])).last;
    final sourceBook = await _book(left, source, progress: 60000, updated: 1000);
    final targetBook = await _book(right, target, progress: 125000, updated: 2000);
    await left.statsDao.setRating(source, Rating.like);
    await right.statsDao.setRating(target, Rating.none);
    await left.playEventsDao.insert(_play('play-one', source));
    await right.playEventsDao.insert(_play('play-two', target));
    final alpha = PlayerSyncEngine(PlayerSyncStore(left));
    final beta = PlayerSyncEngine(PlayerSyncStore(right));
    vault.beforeWrite = () async {
      await beta.synchronize(vault);
    };

    expect(await alpha.synchronize(vault), isFalse);
    expect(vault.conflicts, 1);
    expect(await beta.synchronize(vault), isFalse);
    expect((await left.playEventsDao.eventsBetween(0, 1000)).map((item) => item.trackId), [source, source]);
    expect((await right.playEventsDao.eventsBetween(0, 1000)).map((item) => item.trackId), [target, target]);
    expect(await left.statsDao.rating(source), Rating.none);
    expect(await right.statsDao.rating(target), Rating.none);
    expect((await left.booksDao.bookById(sourceBook))?.positionMs, 125000);
    expect((await right.booksDao.bookById(targetBook))?.positionMs, 125000);
    final cloud = await vault.read();
    expect(jsonEncode(cloud?.data), isNot(contains('/phone-')));
    final settledVersion = cloud?.version;
    await alpha.synchronize(vault);
    expect((await vault.read())?.version, settledVersion);
  });

  test('new device preserves unmatched history until audio is scanned', () async {
    final source = (await left.tracksDao.upsertAll([_track('/old/then-reinstalled/song.mp3')])).single;
    await _book(left, source, progress: 89000, updated: 1000);
    await left.statsDao.setRating(source, Rating.like);
    await left.playEventsDao.insert(_play('only-play', source));
    await PlayerSyncEngine(PlayerSyncStore(left)).synchronize(vault);
    final restore = PlayerSyncEngine(PlayerSyncStore(right));
    expect(await restore.synchronize(vault), isTrue);
    expect(await right.playEventsDao.byId('only-play'), isNull);

    final target = (await right.tracksDao.upsertAll([_track('/new/playlist/track.mp3', hash: 'retagged')])).single;
    final targetBook = await _book(right, target, progress: 0, updated: 0);
    expect(await restore.synchronize(vault), isFalse);
    expect((await right.playEventsDao.byId('only-play'))?.trackId, target);
    expect(await right.statsDao.rating(target), Rating.like);
    expect((await right.booksDao.bookById(targetBook))?.positionMs, 89000);
  });

  group('Vault sync controller', () {
    late _SyncAccount account;
    late _StallingSyncEngine engine;
    late PlayerSyncController controller;

    setUp(() async {
      final storage = InMemorySecureStorage();
      final issuer = Uri.parse('https://pass.example.test/pass');
      account = _SyncAccount(issuer, storage);
      final accountKey = sha256.convert(utf8.encode('$issuer|${account.userId}'));
      await storage.write('player.vault.v1.$accountKey', base64UrlEncode(List<int>.filled(32, 1)).replaceAll('=', ''));
      engine = _StallingSyncEngine(PlayerSyncStore(left));
      controller = PlayerSyncController(
        account: account,
        engine: engine,
        storage: storage,
        vaultFactory: (_, _, _) => vault,
        operationTimeout: const Duration(milliseconds: 200),
      );
      addTearDown(account.dispose);
      addTearDown(controller.dispose);
    });

    test('reconnects for the same account while a previous sync is stalled', () async {
      final first = controller.synchronize();
      await engine.firstStarted.future;
      expect(engine.calls, 1);
      expect(controller.state, PlayerSyncState.running);

      account.setOnline(false);
      expect(controller.state, PlayerSyncState.idle);
      account.setOnline(true);
      await controller.synchronize();
      expect(engine.calls, 2);
      expect(controller.state, PlayerSyncState.synced);

      engine.firstResult.complete(true);
      await first;
      expect(controller.state, PlayerSyncState.synced);
    });

    test('times out a stalled sync and allows a new attempt', () async {
      final first = controller.synchronize();
      await engine.firstStarted.future;
      expect(engine.calls, 1);
      expect(controller.state, PlayerSyncState.running);

      await first;
      expect(controller.state, PlayerSyncState.failed);
      await controller.synchronize(force: true);
      expect(engine.calls, 2);
      expect(controller.state, PlayerSyncState.synced);

      engine.firstResult.complete(true);
      await Future<void>.delayed(Duration.zero);
      expect(controller.state, PlayerSyncState.synced);
    });
  });
}

class _SyncAccount extends PlayerAccount {
  _SyncAccount(Uri issuer, InMemorySecureStorage storage)
    : super(
        auth: PlayerPassAuth(issuer: issuer, storage: storage, channel: ClientChannel(issuer.host)),
        storage: storage,
      );

  bool _online = true;

  @override
  String get userId => 'approved-account';

  @override
  bool get isOnline => _online;

  @override
  Future<CallOptions> authenticatedOptions() async => CallOptions();

  void setOnline(bool online) {
    _online = online;
    notifyListeners();
  }
}

class _StallingSyncEngine extends PlayerSyncEngine {
  _StallingSyncEngine(super.store);

  final firstStarted = Completer<void>();
  final firstResult = Completer<bool>();
  int calls = 0;

  @override
  Future<bool> synchronize(PlayerSyncVault vault, {bool Function()? active}) async {
    calls++;
    if (calls > 1) return false;
    firstStarted.complete();
    return firstResult.future;
  }
}
