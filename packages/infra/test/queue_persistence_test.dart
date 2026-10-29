import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_player/oxwald_player.dart';
import 'package:test/test.dart';

import 'helpers.dart';

class FakeTimer implements Timer {
  FakeTimer(this.duration, this.callback, {this.periodic = false});
  final Duration duration;
  final void Function(Timer) callback;
  final bool periodic;
  bool _active = true;
  int _tick = 0;

  void fire() {
    if (!_active) return;
    _tick++;
    if (!periodic) _active = false;
    callback(this);
  }

  @override
  void cancel() => _active = false;
  @override
  bool get isActive => _active;
  @override
  int get tick => _tick;
}

class Timers {
  final all = <FakeTimer>[];
  Timer oneShot(Duration d, void Function() cb) => _add(FakeTimer(d, (_) => cb()));
  Timer periodic(Duration d, void Function(Timer) cb) => _add(FakeTimer(d, cb, periodic: true));
  FakeTimer _add(FakeTimer t) {
    all.add(t);
    return t;
  }

  List<FakeTimer> get active => all.where((t) => t.isActive).toList();
  FakeTimer get debounce => active.firstWhere((t) => !t.periodic);
  FakeTimer get positionTimer => active.firstWhere((t) => t.periodic);
}

/// Lets queued async writes complete.
Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

QueueState sample() {
  final c = QueueController(random: Random(1));
  c.setQueue([for (var i = 1; i <= 6; i++) QueueTrack(i, artistKey: 'a${i % 3}')], startIndex: 2, sourceLabel: 'Album');
  c.setOrder(QueueOrder.shuffle);
  c.setRepeat(RepeatMode.all);
  c.setSeeds([4, 5]);
  return c.state;
}

void expectSameState(QueueState a, QueueState b) => expect(jsonEncode(a.toJson()), jsonEncode(b.toJson()));

class FailingPersistence extends QueuePersistence {
  FailingPersistence(super.db);
  var failSave = 0;
  var failPosition = 0;
  var saves = 0;
  var positions = <int>[];

  @override
  Future<void> save(QueueState state, {int positionMs = 0}) async {
    if (failSave > 0) {
      failSave--;
      throw StateError('disk full');
    }
    saves++;
    await super.save(state, positionMs: positionMs);
  }

  @override
  Future<void> savePosition(int currentIdx, int positionMs) async {
    if (failPosition > 0) {
      failPosition--;
      throw StateError('disk full');
    }
    positions.add(positionMs);
    await super.savePosition(currentIdx, positionMs);
  }
}

void main() {
  late OxwaldDatabase db;
  late QueuePersistence p;
  setUp(() {
    db = openTestDb();
    p = QueuePersistence(db);
  });
  tearDown(() => db.close());

  group('QueuePersistence', () {
    test('round trip keeps every field', () async {
      final s = sample();
      expect(s.shuffled, isNotNull);
      await p.save(s, positionMs: 1234);
      final r = (await p.load())!;
      expectSameState(r.state, s);
      expect(r.positionMs, 1234);
      await p.savePosition(1, 99);
      final r2 = (await p.load())!;
      expect((r2.state.currentIndex, r2.positionMs), (1, 99));
    });

    test('sequential and empty queues', () async {
      final empty = QueueState();
      await p.save(empty);
      expectSameState((await p.load())!.state, empty);
      final seq = QueueState(
        items: const [QueueItem(uid: 1, trackId: 7, origin: QueueOrigin.manual)],
        currentIndex: 0,
        nextUid: 2,
        hidden: true,
        status: QueueStatus.ended,
      );
      await p.save(seq);
      final row = (await db.queueStateDao.load())!;
      expect(row.shuffleItemsJson, isNull);
      expectSameState((await p.load())!.state, seq);
    });

    test('nothing saved → null; corrupt row → null and cleared', () async {
      expect(await p.load(), isNull);
      await db.queueStateDao.save(const SavedQueue(itemsJson: '[]', currentIdx: 3, modesJson: '{}', positionMs: 0));
      expect(await p.load(), isNull);
      expect(await db.queueStateDao.load(), isNull);
      await db.queueStateDao.save(const SavedQueue(itemsJson: '{', currentIdx: 0, modesJson: '{}', positionMs: 0));
      expect(await p.load(), isNull);
    });

    test('decode tolerates missing seeds / seenUntil and negative positions', () {
      final s = QueueState();
      final enc = QueuePersistence.encode(s);
      final r = QueuePersistence.decode(
        SavedQueue(itemsJson: enc.itemsJson, currentIdx: -1, modesJson: enc.modesJson, positionMs: -5),
      );
      expect(r.positionMs, 0);
      expect(r.state.seeds, isEmpty);
      expect(r.state.seenUntil, -1);
      expect(
        () =>
            QueuePersistence.decode(const SavedQueue(itemsJson: '[]', currentIdx: -1, modesJson: '[]', positionMs: 0)),
        throwsFormatException,
      );
    });

    test('clear', () async {
      await p.save(sample());
      await p.clear();
      expect(await p.load(), isNull);
    });

    test('restart: a new database over the same file restores the queue', () async {
      final dir = await Directory.systemTemp.createTemp('oxwald_infra_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/oxwald.db');
      final s = sample();
      final db1 = OxwaldDatabase(NativeDatabase(file));
      final saver = QueueAutosaver(QueuePersistence(db1));
      final c = QueueController(random: Random(3), initial: s);
      saver.attach(c.changes);
      c.next();
      saver.position(4321);
      await saver.dispose();
      final expected = c.state;
      await db1.close();

      final db2 = OxwaldDatabase(NativeDatabase(file));
      final r = (await QueuePersistence(db2).load())!;
      expectSameState(r.state, expected);
      expect(r.positionMs, 4321);
      final restored = QueueController(random: Random(3))..restore(r.state);
      expect(restored.state.current, expected.current);
      await db2.close();
    });
  });

  group('QueueAutosaver', () {
    late Timers timers;
    late FailingPersistence fp;
    late QueueAutosaver saver;
    setUp(() {
      timers = Timers();
      fp = FailingPersistence(db);
      saver = QueueAutosaver(fp, timer: timers.oneShot, periodic: timers.periodic);
    });

    test('structural changes are debounced into one write', () async {
      final s = sample();
      saver.stateChanged(QueueState());
      saver.stateChanged(s);
      expect(timers.all.where((t) => !t.periodic), hasLength(2));
      expect(timers.debounce.duration, const Duration(milliseconds: 300));
      timers.debounce.fire();
      await settle();
      expect(fp.saves, 1);
      expectSameState((await fp.load())!.state, s);
    });

    test('position saved every interval only when changed', () async {
      saver.position(-10);
      final tick = timers.positionTimer;
      expect(tick.duration, const Duration(seconds: 5));
      tick.fire();
      await settle();
      expect(fp.positions, isEmpty, reason: 'no state yet');
      saver.stateChanged(sample());
      tick.fire();
      await settle();
      expect(fp.saves, 1, reason: 'a pending structural change is flushed by the tick');
      saver.position(1000);
      tick.fire();
      tick.fire();
      await settle();
      expect(fp.positions, [1000]);
      saver.position(6000);
      tick.fire();
      await settle();
      expect(fp.positions, [1000, 6000]);
      expect((await fp.load())!.positionMs, 6000);
    });

    test('failed writes are retried', () async {
      saver.stateChanged(sample());
      fp.failSave = 1;
      await expectLater(saver.flush(), throwsStateError);
      await settle();
      await saver.flush();
      expect(fp.saves, 1);
      saver.position(500);
      fp.failPosition = 1;
      await expectLater(saver.flush(), throwsStateError);
      await saver.flush();
      expect(fp.positions, [500]);
    });

    test('timer-driven failures do not escape', () async {
      saver.stateChanged(sample());
      fp.failSave = 1;
      timers.debounce.fire();
      await settle();
      expect(fp.saves, 0);
      timers.positionTimer.fire();
      await settle();
      expect(fp.saves, 1);
    });

    test('flush without state is a no-op; dispose flushes and stops', () async {
      await saver.flush();
      expect(fp.saves, 0);
      final c = QueueController(random: Random(2));
      saver.attach(c.changes);
      saver.attach(c.changes);
      c.setQueue(const [QueueTrack(1), QueueTrack(2)]);
      await saver.dispose();
      expect(fp.saves, 1);
      await saver.dispose();
      c.setQueue(const [QueueTrack(3)]);
      saver.stateChanged(c.state);
      saver.position(10);
      await settle();
      expect(fp.saves, 1);
      expect(timers.active, isEmpty);
      await c.dispose();
    });

    test('default timers', () async {
      final real = QueueAutosaver(p, debounce: Duration.zero, positionInterval: const Duration(milliseconds: 10));
      real.stateChanged(sample());
      real.position(77);
      await settle();
      expect((await p.load())!.positionMs, 77);
      await real.dispose();
    });
  });
}
