import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/equalizer.dart';
import 'package:oxwald_app/features/equalizer/logic/eq_controller.dart';
import 'package:oxwald_app/features/equalizer/logic/eq_model.dart';
import 'package:oxwald_app/features/equalizer/logic/eq_state.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_platform/oxwald_platform.dart' show OutputDevice;

import 'fake_eq_engine.dart';

const sony = OutputDevice(kind: AudioOutput.headphones, id: 'bt:AA', name: 'Sony');
const car = OutputDevice(kind: AudioOutput.car, id: 'bt:CAR', name: 'Car');

class Harness {
  Harness({FakeEqualizerEngine? engine, MemoryEqualizerStore? store, int? session})
    : engine = engine ?? FakeEqualizerEngine(),
      store = store ?? MemoryEqualizerStore() {
    c = EqualizerController(
      engine: this.engine,
      store: this.store,
      devices: devices.stream,
      sessionIds: sessions.stream,
      bookMode: books.stream,
      initialSessionId: session,
      initialDevice: sony,
    );
  }

  final FakeEqualizerEngine engine;
  final MemoryEqualizerStore store;
  final devices = StreamController<OutputDevice>.broadcast();
  final sessions = StreamController<int?>.broadcast();
  final books = StreamController<bool>.broadcast();
  late final EqualizerController c;

  Future<void> start() async {
    await c.start();
    await c.idle;
  }

  Future<void> pump() async {
    await Future<void>.delayed(Duration.zero);
    await c.idle;
  }
}

void main() {
  test('applies the profile when the audio session id changes', () async {
    final h = Harness();
    await h.start();
    await h.c.selectPreset(EqPreset.bass);
    await h.c.idle;
    expect(h.engine.calls, isEmpty, reason: 'no session yet');

    h.sessions.add(11);
    await h.pump();
    expect(h.engine.calls, ['attach:11', 'apply', 'enabled:true']);
    expect(h.engine.lastGains, EqPreset.bass.gains);
    expect(h.engine.lastFrequencies, eqBandFrequencies);
    expect(h.engine.lastPreamp, -6);

    h.engine.calls.clear();
    h.sessions.add(11); // duplicate is ignored
    h.sessions.add(12);
    await h.pump();
    expect(h.engine.calls, ['attach:12', 'apply', 'enabled:true']);

    h.engine.calls.clear();
    h.sessions.add(null);
    await h.pump();
    expect(h.engine.calls, ['detach']);
    h.sessions.add(null);
    h.sessions.add(null);
    await h.pump();
    expect(h.engine.calls, ['detach']);
    await h.c.dispose();
  });

  test('initial session id attaches on start; disabled profile only bypasses', () async {
    final h = Harness(session: 5);
    await h.start();
    expect(h.engine.calls, ['attach:5', 'enabled:false']);
    await h.c.dispose();
  });

  test('profile switches automatically when the output changes', () async {
    final h = Harness(session: 1);
    await h.start();
    await h.c.selectPreset(EqPreset.bass); // sony
    await h.c.idle;
    h.engine.calls.clear();

    h.devices.add(car);
    await h.pump();
    expect(h.c.view.device, car);
    expect(h.c.view.settings.enabled, isFalse, reason: 'car has no profile yet');
    expect(h.engine.calls, ['enabled:false']);

    await h.c.selectPreset(EqPreset.rock); // car profile
    await h.c.idle;
    expect(h.engine.lastGains, EqPreset.rock.gains);

    h.engine.calls.clear();
    h.devices.add(sony);
    h.devices.add(sony);
    await h.pump();
    expect(h.c.view.settings.presetId, 'bass');
    expect(h.engine.calls, ['apply', 'enabled:true']);
    expect(h.engine.lastGains, EqPreset.bass.gains);
    await h.c.dispose();
  });

  test('books mode: default «Речь» then off by setting; edits go to the books profile', () async {
    final h = Harness(session: 1);
    await h.start();
    await h.c.selectPreset(EqPreset.bass);
    h.books.add(true);
    await h.pump();
    expect(h.c.view.books, isTrue);
    expect(h.c.view.settings.presetId, 'speech');
    expect(h.engine.lastGains, EqPreset.speech.gains);

    await h.c.setBooksSpeechDefault(false);
    await h.c.setBooksSpeechDefault(false);
    await h.c.idle;
    expect(h.c.view.settings.enabled, isFalse);
    expect(h.engine.calls.last, 'enabled:false');

    await h.c.setBand(0, 3); // creates the books profile
    h.books.add(false);
    await h.pump();
    expect(h.c.view.settings.presetId, 'bass', reason: 'music profile untouched');
    h.books.add(false);
    h.books.add(true);
    await h.pump();
    expect(h.c.view.settings.gains[0], 3);
    await h.c.dispose();
  });

  test('edits: switch, band, preamp, anti-clip, reset, no-op edits are ignored', () async {
    final h = Harness(session: 1);
    await h.start();
    await h.c.setEnabled(true);
    await h.c.setBand(2, 8);
    await h.c.setPreamp(-1);
    await h.c.idle;
    expect(h.c.view.settings.gains[2], 8);
    expect(h.c.view.settings.preampDb, -1);
    expect(h.c.view.settings.presetId, isNull);
    await h.c.applyAntiClip();
    expect(h.c.view.settings.preampDb, -8);

    final writes = h.store.writes;
    await h.c.setBand(2, 8);
    await h.c.idle;
    expect(h.store.writes, writes, reason: 'unchanged → nothing saved');

    await h.c.reset();
    expect(h.c.view.settings.isFlat, isTrue);
    expect(h.c.view.settings.enabled, isTrue);
    expect(h.c.view.settings.presetId, 'flat');
    await h.c.idle;
    expect(h.engine.lastGains, List.filled(10, 0.0));
    await h.c.dispose();
  });

  test('user presets through the controller; persisted and restored', () async {
    final store = MemoryEqualizerStore();
    final h = Harness(store: store);
    await h.start();
    await h.c.setBand(0, 5);
    expect(await h.c.saveAsPreset('  '), isNull);
    final p = (await h.c.saveAsPreset('Мой'))!;
    expect(h.c.view.settings.presetId, 'user:${p.id}');
    expect(h.c.view.userPresets.single.name, 'Мой');
    await h.c.renamePreset(p.id, 'Другой');
    await h.c.renamePreset(p.id, ' ');
    expect(h.c.view.userPresets.single.name, 'Другой');

    await h.c.selectPreset(EqPreset.rock);
    await h.c.selectUserPreset('missing');
    await h.c.selectUserPreset(p.id);
    expect(h.c.view.settings.gains[0], 5);
    expect(h.c.view.settings.enabled, isTrue);
    await h.c.idle;

    final h2 = Harness(store: store);
    await h2.start();
    expect(h2.c.view.userPresets.single.name, 'Другой');
    expect(h2.c.view.settings.gains[0], 5, reason: 'profile restored');

    await h.c.deletePreset(p.id);
    expect(h.c.view.userPresets, isEmpty);
    expect(h.c.view.settings.presetId, isNull);
    await h.c.dispose();
    await h2.c.dispose();
  });

  test('legacy device with 5 bands gets an interpolated curve', () async {
    final engine = FakeEqualizerEngine(frequencies: [60, 230, 910, 3600, 14000]);
    final h = Harness(engine: engine, session: 3);
    await h.start();
    await h.c.selectPreset(EqPreset.bass);
    await h.c.idle;
    expect(engine.lastFrequencies, [60, 230, 910, 3600, 14000]);
    expect(engine.lastGains, hasLength(5));
    expect(engine.lastGains!.first, greaterThan(engine.lastGains![1]));
    await h.c.dispose();
  });

  test('unavailable engine: UI state works, engine untouched', () async {
    final engine = FakeEqualizerEngine(available: false);
    final h = Harness(engine: engine, session: 3);
    await h.start();
    await h.c.selectPreset(EqPreset.bass);
    await h.c.idle;
    expect(h.c.view.available, isFalse);
    expect(engine.calls, isEmpty);
    expect(h.store.writes, greaterThan(0));
    await h.c.dispose();
  });

  test('native / storage failures do not break the controller', () async {
    final engine = FakeEqualizerEngine(throwing: true);
    final h = Harness(engine: engine, session: 3);
    await h.start();
    await h.c.selectPreset(EqPreset.bass);
    await h.c.idle;
    expect(h.c.view.settings.presetId, 'bass');

    final broken = EqualizerController(
      engine: const NoopEqualizerEngine(),
      store: _BrokenStore(),
      devices: const Stream.empty(),
      sessionIds: const Stream.empty(),
    );
    await broken.start();
    await broken.setEnabled(true);
    await broken.idle;
    expect(broken.view.settings.enabled, isTrue);
    expect(broken.view.available, isFalse);
    await broken.dispose();
    await h.c.dispose();
  });

  test('watch emits current view then changes; dispose stops everything', () async {
    final h = Harness();
    await h.start();
    final seen = <EqView>[];
    final sub = h.c.watch().listen(seen.add);
    await h.pump();
    expect(seen, hasLength(1));
    await h.c.setEnabled(true);
    await h.pump();
    expect(seen.last.settings.enabled, isTrue);
    await h.c.dispose();
    await sub.cancel();
    await h.c.setEnabled(false); // after dispose: no throw
    expect(h.store.value, isNotNull);
    expect(EqState.decode(h.store.value).profiles, isNotEmpty);
  });
}

class _BrokenStore implements EqualizerStore {
  @override
  Future<String?> read() async => throw StateError('disk');

  @override
  Future<void> write(String json) async => throw StateError('disk');
}
