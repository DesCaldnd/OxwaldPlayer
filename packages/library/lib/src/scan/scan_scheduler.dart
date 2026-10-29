/// When scans run (§3.1): at launch, on the manual button, and after MediaStore
/// change notifications (debounced).
library;

import 'dart:async';

import 'library_scanner.dart';
import 'scan_models.dart';
import 'scan_ports.dart';

/// Creates a one-shot timer. Defaults to [Timer.new]; tests use `fake_async`.
typedef TimerFactory = Timer Function(Duration duration, void Function() callback);

/// A finished scan and what started it.
class ScanOutcome {
  const ScanOutcome(this.trigger, this.result);

  final ScanTrigger trigger;
  final ScanResult result;
}

/// Serializes scan requests: while a scan runs, further requests merge into one
/// follow-up scan (full wins over incremental).
class ScanScheduler {
  ScanScheduler({
    required this.scanner,
    required this.config,
    this.mediaStore,
    this.debounce = const Duration(seconds: 2),
    TimerFactory? timerFactory,
  }) : _timerFactory = timerFactory ?? Timer.new;

  final LibraryScanner scanner;

  /// Read at the start of every scan, so settings changes apply.
  final ScanConfig Function() config;
  final MediaStorePort? mediaStore;
  final Duration debounce;
  final TimerFactory _timerFactory;

  final _outcomes = StreamController<ScanOutcome>.broadcast();
  StreamSubscription<void>? _sub;
  Timer? _debounceTimer;
  Future<ScanResult>? _running;
  _Pending? _pending;

  /// Every finished scan (errors of debounced scans are reported here too).
  Stream<ScanOutcome> get outcomes => _outcomes.stream;
  Stream<ScanProgress> get progress => scanner.progress;
  bool get isScanning => _running != null;

  /// Starts listening to MediaStore change notifications.
  void start() {
    _sub ??= mediaStore?.changes.listen((_) => _onChange());
  }

  /// Scan at app launch (incremental).
  Future<ScanResult> onLaunch() => request(ScanMode.incremental, ScanTrigger.launch);

  /// The library screen's "rescan" button (full by default).
  Future<ScanResult> rescanNow({ScanMode mode = ScanMode.full}) => request(mode, ScanTrigger.manual);

  Future<ScanResult> request(ScanMode mode, ScanTrigger trigger) {
    if (_running == null) return _run(mode, trigger);
    final p = _pending ??= _Pending(mode, trigger);
    if (mode == ScanMode.full) p.mode = ScanMode.full;
    return p.completer.future;
  }

  void _onChange() {
    _debounceTimer?.cancel();
    _debounceTimer = _timerFactory(debounce, () {
      _debounceTimer = null;
      request(ScanMode.incremental, ScanTrigger.mediaStoreChange).ignore();
    });
  }

  Future<ScanResult> _run(ScanMode mode, ScanTrigger trigger) {
    final f = _running = _execute(mode, trigger);
    return f;
  }

  Future<ScanResult> _execute(ScanMode mode, ScanTrigger trigger) async {
    try {
      final r = await scanner.scan(config(), mode: mode);
      if (!_outcomes.isClosed) _outcomes.add(ScanOutcome(trigger, r));
      return r;
    } catch (e, st) {
      if (!_outcomes.isClosed) _outcomes.addError(e, st);
      rethrow;
    } finally {
      _running = null;
      final next = _pending;
      _pending = null;
      if (next != null) {
        next.completer.complete(_run(next.mode, next.trigger));
      }
    }
  }

  Future<void> dispose() async {
    _debounceTimer?.cancel();
    await _sub?.cancel();
    _sub = null;
    await _outcomes.close();
  }
}

class _Pending {
  _Pending(this.mode, this.trigger);

  ScanMode mode;
  final ScanTrigger trigger;
  final completer = Completer<ScanResult>();
}
