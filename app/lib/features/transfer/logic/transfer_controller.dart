import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/providers.dart';
import '../../../domain/transfer.dart';

enum TransferTab { send, receive }

enum TransferStage { idle, preparing, waiting, transferring, verifying, importing, done, saved, error }

class TransferUiState {
  const TransferUiState({
    this.tab = TransferTab.send,
    this.overview,
    this.includeAudio = false,
    this.folders = const [],
    this.audioEstimate,
    this.stage = TransferStage.idle,
    this.progress,
    this.qrPayload,
    this.result,
    this.error,
    this.savedPath,
  });

  final TransferTab tab;
  final TransferOverview? overview;
  final bool includeAudio;

  /// Folders chosen for audio.
  final List<String> folders;

  /// Estimate of the audio folders (shown next to the checkbox even when it is off).
  final TransferEstimate? audioEstimate;
  final TransferStage stage;

  /// 0..1 or null (indeterminate).
  final double? progress;
  final String? qrPayload;
  final TransferResult? result;
  final String? error;
  final String? savedPath;

  bool get busy =>
      stage == TransferStage.preparing ||
      stage == TransferStage.waiting ||
      stage == TransferStage.transferring ||
      stage == TransferStage.verifying ||
      stage == TransferStage.importing;

  TransferOptions get options => TransferOptions(includeAudio: includeAudio, audioFolders: folders);

  TransferUiState copyWith({
    TransferTab? tab,
    TransferOverview? overview,
    bool? includeAudio,
    List<String>? folders,
    TransferEstimate? audioEstimate,
    TransferStage? stage,
    Object? progress = _keep,
    Object? qrPayload = _keep,
    Object? result = _keep,
    Object? error = _keep,
    Object? savedPath = _keep,
  }) => TransferUiState(
    tab: tab ?? this.tab,
    overview: overview ?? this.overview,
    includeAudio: includeAudio ?? this.includeAudio,
    folders: folders ?? this.folders,
    audioEstimate: audioEstimate ?? this.audioEstimate,
    stage: stage ?? this.stage,
    progress: identical(progress, _keep) ? this.progress : progress as double?,
    qrPayload: identical(qrPayload, _keep) ? this.qrPayload : qrPayload as String?,
    result: identical(result, _keep) ? this.result : result as TransferResult?,
    error: identical(error, _keep) ? this.error : error as String?,
    savedPath: identical(savedPath, _keep) ? this.savedPath : savedPath as String?,
  );

  static const Object _keep = Object();
}

final transferControllerProvider = NotifierProvider.autoDispose<TransferController, TransferUiState>(
  TransferController.new,
);

/// State of screen 20: options, sender session, receiver job.
class TransferController extends Notifier<TransferUiState> {
  SendSession? _send;
  StreamSubscription<TransferProgress>? _sub;
  TransferCancel? _cancel;
  bool _disposed = false;

  TransferService get _service => ref.read(transferServiceProvider);

  @override
  TransferUiState build() {
    ref.onDispose(() {
      _disposed = true;
      unawaited(_sub?.cancel());
      unawaited(_send?.cancel());
      _cancel?.cancel();
    });
    unawaited(Future.microtask(_load));
    return const TransferUiState();
  }

  Future<void> _load() async {
    try {
      final o = await _service.overview();
      if (_disposed) return;
      state = state.copyWith(overview: o, folders: o.folders);
      await _reestimate();
    } on Object {
      // The card simply shows no counters.
    }
  }

  Future<void> _reestimate() async {
    try {
      final e = await _service.estimate(TransferOptions(includeAudio: true, audioFolders: state.folders));
      if (!_disposed) state = state.copyWith(audioEstimate: e);
    } on Object {
      // No estimate: the row shows only its title.
    }
  }

  void setTab(TransferTab tab) {
    if (state.busy || tab == state.tab) return;
    state = state.copyWith(tab: tab, stage: TransferStage.idle, error: null, result: null, savedPath: null);
  }

  void toggleAudio() {
    if (state.busy) return;
    state = state.copyWith(includeAudio: !state.includeAudio);
  }

  void toggleFolder(String folder) {
    if (state.busy) return;
    final f = [...state.folders];
    f.contains(folder) ? f.remove(folder) : f.add(folder);
    state = state.copyWith(folders: f);
    unawaited(_reestimate());
  }

  void _fail(Object e) {
    if (_disposed) return;
    final msg = e is TransferException ? e.message : 'Что-то пошло не так: $e';
    state = state.copyWith(stage: TransferStage.error, error: msg, progress: null);
  }

  void _onProgress(TransferProgress p) {
    if (_disposed) return;
    final stage = switch (p.phase) {
      TransferPhase.preparing => TransferStage.preparing,
      TransferPhase.waiting => TransferStage.waiting,
      TransferPhase.transferring => TransferStage.transferring,
      TransferPhase.verifying => TransferStage.verifying,
      TransferPhase.importing => TransferStage.importing,
      TransferPhase.done => null,
    };
    // A late progress event must not undo a finished / failed state.
    if (stage == null || !state.busy) return;
    state = state.copyWith(stage: stage, progress: p.fraction);
  }

  // ------------------------------------------------------------------ sender

  /// Builds the archive, starts the LAN server and shows the QR code.
  Future<void> startSend() async {
    if (state.busy) return;
    state = state.copyWith(stage: TransferStage.preparing, progress: null, error: null, qrPayload: null, result: null);
    try {
      final s = await _service.startSend(state.options, onProgress: _onProgress);
      if (_disposed) return unawaited(s.cancel());
      _send = s;
      state = state.copyWith(stage: TransferStage.waiting, qrPayload: s.qrPayload, progress: null);
      _sub = s.progress.listen(_onProgress);
      unawaited(
        s.finished.then(
          (_) {
            if (_disposed || _send != s) return;
            state = state.copyWith(stage: TransferStage.done, qrPayload: null, progress: 1.0);
          },
          onError: (Object e) {
            if (_send == s) _fail(e);
          },
        ),
      );
    } on Object catch (e) {
      _fail(e);
    }
  }

  Future<void> cancelSend() async {
    final s = _send;
    _send = null;
    unawaited(_sub?.cancel());
    _sub = null;
    await s?.cancel();
    if (!_disposed) state = state.copyWith(stage: TransferStage.idle, qrPayload: null, progress: null);
  }

  /// Channel B: writes the `.oxbak`.
  Future<void> saveFile() async {
    if (state.busy) return;
    state = state.copyWith(stage: TransferStage.preparing, progress: null, error: null, savedPath: null);
    try {
      final path = await _service.exportFile(state.options, onProgress: _onProgress);
      if (!_disposed) state = state.copyWith(stage: TransferStage.saved, savedPath: path, progress: null);
    } on Object catch (e) {
      _fail(e);
    }
  }

  Future<void> shareSaved() async {
    final p = state.savedPath;
    if (p == null) return;
    try {
      await _service.shareFile(p);
    } on Object catch (e) {
      _fail(e);
    }
  }

  // ---------------------------------------------------------------- receiver

  /// A QR code was scanned: download and import. Repeated detections are ignored.
  Future<void> onScanned(String code) async {
    if (state.busy) return;
    final cancel = _cancel = TransferCancel();
    state = state.copyWith(stage: TransferStage.transferring, progress: null, error: null, result: null);
    try {
      final r = await _service.receive(code, onProgress: _onProgress, cancel: cancel);
      if (!_disposed) state = state.copyWith(stage: TransferStage.done, result: r, progress: 1.0);
    } on Object catch (e) {
      if (e is TransferException && e.kind == TransferErrorKind.cancelled) {
        if (!_disposed) state = state.copyWith(stage: TransferStage.idle, progress: null);
      } else {
        _fail(e);
      }
    } finally {
      _cancel = null;
    }
  }

  void cancelReceive() => _cancel?.cancel();

  Future<void> pickAndImport() async {
    if (state.busy) return;
    final String? path;
    try {
      path = await _service.pickBackupFile();
    } on Object catch (e) {
      return _fail(e);
    }
    if (path == null) return;
    state = state.copyWith(stage: TransferStage.importing, progress: null, error: null, result: null);
    try {
      final r = await _service.importFile(path, onProgress: _onProgress);
      if (!_disposed) state = state.copyWith(stage: TransferStage.done, result: r, progress: 1.0);
    } on Object catch (e) {
      _fail(e);
    }
  }

  /// Back to the options / scanner after a result or an error.
  void reset() {
    if (state.busy) return;
    state = state.copyWith(stage: TransferStage.idle, error: null, result: null, savedPath: null, qrPayload: null);
  }
}
