/// Data transfer to a new phone (§11.2, screen 20): contract between the UI and the transport.
///
/// `features/transfer` provides the default implementation (database + HTTPS/LAN + `.oxbak` files);
/// tests override [transferServiceProvider] with fakes.
library;

/// What to transfer besides the data: audio files from [audioFolders] (empty / [includeAudio] false = none).
class TransferOptions {
  const TransferOptions({this.includeAudio = false, this.audioFolders = const []});

  final bool includeAudio;
  final List<String> audioFolders;

  /// Folders that actually go into the archive.
  List<String> get effectiveFolders => includeAudio ? audioFolders : const [];
}

/// Counters for the «Что перенести» card and the folders the user may pick for audio.
class TransferOverview {
  const TransferOverview({
    this.events = 0,
    this.ratings = 0,
    this.playlists = 0,
    this.books = 0,
    this.analyzedTracks = 0,
    this.folders = const [],
  });

  final int events;
  final int ratings;
  final int playlists;
  final int books;
  final int analyzedTracks;

  /// Library roots offered for «Передать аудиофайлы».
  final List<String> folders;
}

/// Estimated size and time, `label` = «38,2 ГБ, ~25 мин по Wi-Fi».
class TransferEstimate {
  const TransferEstimate({required this.totalBytes, required this.sizeLabel, required this.timeLabel});

  final int totalBytes;

  /// «38,2 ГБ».
  final String sizeLabel;

  /// «~25 мин».
  final String timeLabel;

  /// «38,2 ГБ · ~25 мин».
  String get shortLabel => '$sizeLabel · $timeLabel';
}

enum TransferPhase { preparing, waiting, transferring, verifying, importing, done }

class TransferProgress {
  const TransferProgress(this.phase, {this.doneBytes = 0, this.totalBytes = 0});

  final TransferPhase phase;
  final int doneBytes;
  final int totalBytes;

  /// 0..1, null when unknown.
  double? get fraction => totalBytes <= 0 ? null : (doneBytes / totalBytes).clamp(0.0, 1.0);
}

/// Result of an import (§11.2.2).
class TransferResult {
  const TransferResult({
    required this.matched,
    required this.total,
    required this.summary,
    this.unmatched = const [],
    this.audioRestored = 0,
  });

  final int matched;
  final int total;

  /// «Сопоставлено 4 812 из 4 830, 18 не найдено».
  final String summary;

  /// «Artist — Title» labels of tracks that were not found.
  final List<String> unmatched;
  final int audioRestored;
}

enum TransferErrorKind { invalidCode, auth, certificate, network, timeout, cancelled, corrupt, storage }

/// Any failure of a transfer; [message] is user-facing Russian text.
class TransferException implements Exception {
  const TransferException(this.kind, this.message);

  final TransferErrorKind kind;
  final String message;

  @override
  String toString() => 'TransferException(${kind.name}): $message';
}

/// Cooperative cancel flag for a running receive/import.
class TransferCancel {
  bool _cancelled = false;
  void Function()? onCancel;

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    onCancel?.call();
  }
}

/// A running sender: HTTPS server on the LAN waiting for the receiver.
abstract interface class SendSession {
  /// JSON for the QR code.
  String get qrPayload;

  /// Bytes served so far (phase `waiting` until the receiver connects, then `transferring`).
  Stream<TransferProgress> get progress;

  /// Completes when the receiver confirmed the transfer; fails with [TransferException] (timeout, lockout, …).
  Future<void> get finished;

  /// Stops the server and removes temporary files.
  Future<void> cancel();
}

abstract interface class TransferService {
  Future<TransferOverview> overview();

  Future<TransferEstimate> estimate(TransferOptions options);

  /// Channel A (sender): builds the archive, starts the server. [onProgress] reports the archive preparation.
  Future<SendSession> startSend(TransferOptions options, {void Function(TransferProgress)? onProgress});

  /// Channel B (sender): writes an `.oxbak`; returns its path.
  Future<String> exportFile(TransferOptions options, {void Function(TransferProgress)? onProgress});

  /// Opens the system share sheet for [path].
  Future<void> shareFile(String path);

  /// Channel A (receiver): downloads from the scanned QR payload and imports.
  Future<TransferResult> receive(
    String qrPayload, {
    void Function(TransferProgress)? onProgress,
    TransferCancel? cancel,
  });

  /// Channel B (receiver): lets the user pick an `.oxbak`; null when cancelled.
  Future<String?> pickBackupFile();

  Future<TransferResult> importFile(String path, {void Function(TransferProgress)? onProgress});
}
