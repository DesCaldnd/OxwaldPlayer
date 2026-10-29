import 'dart:async';

import 'package:oxwald_platform/oxwald_platform.dart' show OutputDevice;

import '../../../domain/equalizer.dart';
import 'eq_model.dart';
import 'eq_state.dart';

/// What the equalizer screen shows: the active output, mode, its settings and the preset library.
class EqView {
  const EqView({
    required this.device,
    required this.books,
    required this.settings,
    required this.state,
    required this.available,
  });

  final OutputDevice device;

  /// Playing a book (the books profile of [device] is active).
  final bool books;
  final EqSettings settings;
  final EqState state;

  /// The native engine can do anything at all.
  final bool available;

  List<UserPreset> get userPresets => state.userPresets;
  bool get booksSpeechByDefault => state.booksSpeechByDefault;
}

/// Orchestrates the equalizer: picks the profile for the current output device and music/book mode,
/// applies it to the engine whenever the device, the audio session or the settings change, and persists
/// every edit through the [EqualizerStore].
class EqualizerController {
  EqualizerController({
    required this.engine,
    required this.store,
    required Stream<OutputDevice> devices,
    required Stream<int?> sessionIds,
    Stream<bool> bookMode = const Stream.empty(),
    int? initialSessionId,
    OutputDevice initialDevice = OutputDevice.unknown,
    bool initialBooks = false,
  }) : _devicesIn = devices,
       _sessionsIn = sessionIds,
       _booksIn = bookMode,
       _sessionId = initialSessionId,
       _device = initialDevice,
       _books = initialBooks;

  final EqualizerEngine engine;
  final EqualizerStore store;
  final Stream<OutputDevice> _devicesIn;
  final Stream<int?> _sessionsIn;
  final Stream<bool> _booksIn;

  final _changes = StreamController<EqView>.broadcast();
  final _subs = <StreamSubscription<Object?>>[];

  EqState _state = const EqState();
  OutputDevice _device;
  bool _books;
  int? _sessionId;
  int? _attached;
  List<double> _frequencies = eqBandFrequencies;
  bool _available = false;
  bool _disposed = false;
  Future<void> _queue = Future.value();
  int _applyGen = 0;
  int _saveGen = 0;

  EqView get view => EqView(
    device: _device,
    books: _books,
    settings: _state.resolve(_device, books: _books),
    state: _state,
    available: _available,
  );

  /// Emits after every change of [view].
  Stream<EqView> get changes => _changes.stream;

  /// The current [view] followed by every change (no gap between the two).
  Stream<EqView> watch() => Stream.multi((c) {
    c.add(view);
    final sub = _changes.stream.listen(c.add, onDone: c.close);
    c.onCancel = sub.cancel;
  });

  /// Completes when queued engine/store work is done (tests, shutdown).
  Future<void> get idle async {
    Future<void> q;
    do {
      q = _queue;
      await q;
    } while (!identical(q, _queue));
  }

  /// Loads stored data, probes the engine and starts listening; applies the profile once.
  Future<void> start() async {
    _state = EqState.decode(await _guard<String?>(store.read));
    _available = await _guard(engine.isAvailable) ?? false;
    if (_disposed) return;
    _subs
      ..add(
        _devicesIn.listen((d) {
          if (d == _device) return;
          _device = d;
          _changed();
        }),
      )
      ..add(
        _sessionsIn.listen((id) {
          if (id == _sessionId) return;
          _sessionId = id;
          _enqueueApply();
        }),
      )
      ..add(
        _booksIn.listen((b) {
          if (b == _books) return;
          _books = b;
          _changed();
        }),
      );
    _changed();
  }

  Future<void> dispose() async {
    _disposed = true;
    for (final s in _subs) {
      await s.cancel();
    }
    await _queue;
    await _changes.close();
  }

  // ------------------------------------------------------------------ edits

  Future<void> setEnabled(bool value) => _edit((s) => s.copyWith(enabled: value));

  Future<void> setBand(int index, double db) => _edit((s) => s.withBand(index, db));

  Future<void> setPreamp(double db) => _edit((s) => s.withPreamp(db));

  /// Preamp = −(max positive gain) of the current curve.
  Future<void> applyAntiClip() => _edit((s) => s.withPreamp(suggestPreamp(s.gains)));

  /// Switches to a built-in preset (and turns the equalizer on).
  Future<void> selectPreset(EqPreset preset) => _edit((_) => EqSettings.fromPreset(preset));

  Future<void> selectUserPreset(String id) {
    final p = _state.presetById(id);
    if (p == null) return Future.value();
    return _edit((_) => EqSettings.fromUser(p));
  }

  /// Flat curve, no preamp; the switch stays as it is.
  Future<void> reset() => _edit((s) => EqSettings(enabled: s.enabled, gains: EqSettings.off.gains, presetId: 'flat'));

  /// Stores the current curve as a user preset called [name] and marks it as the selected one.
  /// Returns the new preset (null when [name] is blank).
  Future<UserPreset?> saveAsPreset(String name) async {
    final (next, preset) = _state.savePreset(name, view.settings);
    if (preset == null) return null;
    _state = next;
    await _edit((s) => s.copyWith(presetId: '$userPresetPrefix${preset.id}'));
    return preset;
  }

  Future<void> renamePreset(String id, String name) async {
    final next = _state.renamePreset(id, name);
    if (identical(next, _state)) return;
    _state = next;
    _changed(reapply: false);
  }

  Future<void> deletePreset(String id) async {
    _state = _state.deletePreset(id);
    _changed(reapply: false);
  }

  /// Books default: «Речь» (true) or equalizer off.
  Future<void> setBooksSpeechDefault(bool value) async {
    if (_state.booksSpeechByDefault == value) return;
    _state = _state.withBooksSpeech(value);
    _changed();
  }

  Future<void> _edit(EqSettings Function(EqSettings) fn) async {
    final cur = view.settings;
    final next = fn(cur);
    if (next == cur && _state.hasOwnProfile(_device, books: _books)) return;
    _state = _state.withProfile(_device, next, books: _books);
    _changed();
  }

  // ------------------------------------------------------------------ side effects

  void _changed({bool reapply = true}) {
    if (_disposed) return;
    if (!_changes.isClosed) _changes.add(view);
    _enqueueSave();
    if (reapply) _enqueueApply();
  }

  void _enqueueSave() {
    final gen = ++_saveGen;
    _queue = _queue.then((_) async {
      if (gen != _saveGen) return; // a newer save follows
      await _guard(() => store.write(_state.encode()));
    });
  }

  void _enqueueApply() {
    final gen = ++_applyGen;
    _queue = _queue.then((_) async {
      if (gen != _applyGen) return;
      await _guard(_applyNow);
    });
  }

  Future<void> _applyNow() async {
    if (!_available) return;
    final id = _sessionId;
    if (id == null) {
      if (_attached != null) {
        _attached = null;
        await engine.detach();
      }
      return;
    }
    if (_attached != id) {
      await engine.attach(id);
      _attached = id;
      final f = await engine.deviceBandFrequencies();
      _frequencies = f.isEmpty ? eqBandFrequencies : f;
    }
    final s = view.settings;
    if (s.enabled) {
      await engine.apply(frequenciesHz: _frequencies, gainsDb: s.gainsAt(_frequencies), preampDb: s.preampDb);
    }
    await engine.setEnabled(s.enabled);
  }

  /// Native / storage failures must never break the UI or the listening streams.
  Future<T?> _guard<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on Object {
      return null;
    }
  }
}
