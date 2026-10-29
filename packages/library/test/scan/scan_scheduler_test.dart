import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:test/test.dart';

import 'fakes.dart';

const root = Harness.root;

/// Scanner whose scans block until released, recording modes.
class _GatedScanner extends LibraryScanner {
  _GatedScanner(Harness h) : super(store: h.store, fileSystem: h.fs, tagReader: h.tags, mediaStore: h.media);

  final modes = <ScanMode>[];
  Completer<void>? gate;
  Object? failWith;

  @override
  Future<ScanResult> scan(ScanConfig config, {ScanMode mode = ScanMode.incremental}) async {
    modes.add(mode);
    final g = gate;
    if (g != null) await g.future;
    if (failWith != null) throw failWith!;
    return ScanResult(mode: mode);
  }
}

void main() {
  test('MediaStore change bursts are debounced into one incremental scan', () {
    fakeAsync((async) {
      final h = Harness();
      final scanner = _GatedScanner(h);
      final sched = ScanScheduler(scanner: scanner, config: () => h.config, mediaStore: h.media)..start();
      final outcomes = <ScanOutcome>[];
      sched.outcomes.listen(outcomes.add);
      for (var i = 0; i < 5; i++) {
        h.media!.notify();
        async.elapse(const Duration(milliseconds: 500));
      }
      expect(scanner.modes, isEmpty, reason: 'still within 2 s of the last change');
      async.elapse(const Duration(milliseconds: 1600));
      expect(scanner.modes, [ScanMode.incremental]);
      async.flushMicrotasks();
      expect(outcomes.single.trigger, ScanTrigger.mediaStoreChange);
      h.media!.notify();
      async.elapse(const Duration(seconds: 3));
      expect(scanner.modes, hasLength(2));
      sched.dispose();
      async.flushMicrotasks();
    });
  });

  test('custom debounce and timer factory', () {
    fakeAsync((async) {
      final h = Harness();
      final scanner = _GatedScanner(h);
      final durations = <Duration>[];
      final sched = ScanScheduler(
        scanner: scanner,
        config: () => h.config,
        mediaStore: h.media,
        debounce: const Duration(seconds: 5),
        timerFactory: (d, cb) {
          durations.add(d);
          return Timer(d, cb);
        },
      )..start();
      sched.start(); // idempotent
      h.media!.notify();
      async.elapse(const Duration(seconds: 4));
      expect(scanner.modes, isEmpty);
      async.elapse(const Duration(seconds: 1));
      expect(scanner.modes, hasLength(1));
      expect(durations, [const Duration(seconds: 5)]);
      // A pending debounce is cancelled by dispose.
      h.media!.notify();
      sched.dispose();
      async.elapse(const Duration(seconds: 10));
      expect(scanner.modes, hasLength(1));
    });
  });

  test('launch is incremental, manual is full; requests during a scan merge (full wins)', () async {
    final h = Harness();
    final scanner = _GatedScanner(h)..gate = Completer<void>();
    final sched = ScanScheduler(scanner: scanner, config: () => h.config);
    final outcomes = <ScanTrigger>[];
    sched.outcomes.listen((o) => outcomes.add(o.trigger));
    final launch = sched.onLaunch();
    expect(sched.isScanning, isTrue);
    final a = sched.request(ScanMode.incremental, ScanTrigger.mediaStoreChange);
    final b = sched.rescanNow();
    expect(scanner.modes, [ScanMode.incremental]);
    final g = scanner.gate!;
    scanner.gate = null;
    g.complete();
    expect((await launch).mode, ScanMode.incremental);
    final ra = await a;
    expect(identical(ra, await b), isTrue, reason: 'merged into one follow-up scan');
    expect(ra.mode, ScanMode.full);
    expect(scanner.modes, [ScanMode.incremental, ScanMode.full]);
    expect(sched.isScanning, isFalse);
    expect(outcomes, [ScanTrigger.launch, ScanTrigger.mediaStoreChange]);
    expect((await sched.rescanNow(mode: ScanMode.incremental)).mode, ScanMode.incremental);
    await sched.dispose();
  });

  test('a reread request wins the merge over full and incremental', () async {
    final h = Harness();
    final scanner = _GatedScanner(h)..gate = Completer<void>();
    final sched = ScanScheduler(scanner: scanner, config: () => h.config);
    final first = sched.onLaunch();
    final a = sched.request(ScanMode.reread, ScanTrigger.manual);
    final b = sched.rescanNow();
    final c = sched.request(ScanMode.incremental, ScanTrigger.manual);
    final g = scanner.gate!;
    scanner.gate = null;
    g.complete();
    await first;
    expect((await a).mode, ScanMode.reread);
    expect(identical(await a, await b) && identical(await b, await c), isTrue);
    expect(scanner.modes, [ScanMode.incremental, ScanMode.reread]);
    await sched.dispose();
  });

  test('scan errors reach the caller and the outcomes stream; scheduler recovers', () async {
    final h = Harness();
    final scanner = _GatedScanner(h)..failWith = StateError('db');
    final sched = ScanScheduler(scanner: scanner, config: () => h.config);
    final errors = <Object>[];
    sched.outcomes.listen(null, onError: (Object e) => errors.add(e));
    await expectLater(sched.onLaunch(), throwsStateError);
    await Future<void>.delayed(Duration.zero);
    expect(errors, hasLength(1));
    scanner.failWith = null;
    expect((await sched.onLaunch()).mode, ScanMode.incremental);
    await sched.dispose();
    // After dispose, results are not delivered but scans still return.
    expect((await sched.onLaunch()).mode, ScanMode.incremental);
    scanner.failWith = StateError('x');
    await expectLater(sched.onLaunch(), throwsStateError);
  });

  test('end to end with the real scanner and progress passthrough', () async {
    final h = Harness();
    h.fs.addFile('$root/a.mp3');
    final sched = ScanScheduler(scanner: h.scanner, config: () => h.config, mediaStore: h.media);
    final phases = <ScanPhase>[];
    final sub = sched.progress.listen((p) => phases.add(p.phase));
    final r = await sched.onLaunch();
    await Future<void>.delayed(Duration.zero);
    expect(r.added, 1);
    expect(phases.last, ScanPhase.done);
    await sub.cancel();
    await sched.dispose();
  });
}
