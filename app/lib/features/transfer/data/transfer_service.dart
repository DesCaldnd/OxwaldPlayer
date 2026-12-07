import 'dart:async';
import 'dart:io';

import 'package:oxwald_core/oxwald_core.dart' show Clock, Rating, SystemClock;
import 'package:oxwald_data/oxwald_data.dart' show OxwaldDatabase;
import 'package:oxwald_transfer/oxwald_transfer.dart';

import '../../../domain/transfer.dart';
import '../logic/lan_addresses.dart';
import '../logic/pairing_payload.dart';
import '../logic/self_signed_cert.dart';
import '../logic/transfer_client.dart';
import '../logic/transfer_server.dart';

typedef IdentityFactory = Future<SelfSignedIdentity> Function(List<String> ips);
typedef FilePick = Future<String?> Function();
typedef ShareFile = Future<void> Function(String path);

/// Default [TransferService]: the library database + `.oxbak` + HTTPS over the LAN.
class DbTransferService implements TransferService {
  DbTransferService({
    required this.db,
    required this.tempDir,
    required this.exportDirs,
    required this.scanRoots,
    required this.pickFile,
    required this.share,
    required this.audioRestoreRoot,
    this.beforeExport,
    this.afterAudioRestore,
    this.appVersion = '0.0.0',
    this.device = 'Android',
    this.addresses = privateIPv4Addresses,
    this.identityFactory = _defaultIdentity,
    this.audio = const FileAudioProvider(),
    this.clock = const SystemClock(),
    this.chunkSize = defaultChunkSize,
    this.idleTimeout = const Duration(minutes: 10),
    this.maxAttempts = 6,
    this.baseDelay = const Duration(milliseconds: 500),
  });

  final OxwaldDatabase db;

  /// Scratch space for the archive being sent / received.
  final Future<Directory> Function() tempDir;

  /// Candidate directories for «Сохранить файлом», first writable wins (e.g. `Download/OxwaldPlayer`, app storage).
  final List<String> exportDirs;
  final Future<List<String>> Function() scanRoots;
  final FilePick pickFile;
  final ShareFile share;

  /// Where audio files of an imported archive are restored.
  final String audioRestoreRoot;
  final Future<void> Function()? beforeExport;
  final Future<void> Function()? afterAudioRestore;
  final String appVersion;
  final String device;
  final Future<List<String>> Function() addresses;
  final IdentityFactory identityFactory;
  final AudioProvider audio;
  final Clock clock;
  final int chunkSize;
  final Duration idleTimeout;
  final int maxAttempts;
  final Duration baseDelay;

  static Future<SelfSignedIdentity> _defaultIdentity(List<String> ips) => generateSelfSignedIdentity(ips: ips);

  BackupExporter get _exporter => BackupExporter(db, audio: audio, clock: clock);

  @override
  Future<TransferOverview> overview() async {
    Future<int> count(String sql) async => (await db.customSelect(sql).getSingle()).read<int>('n');
    final stats = await db.statsDao.allStats();
    return TransferOverview(
      events: await count('SELECT COUNT(*) AS n FROM play_event'),
      ratings: stats.where((s) => s.rating != Rating.none).length,
      playlists: (await db.playlistsDao.all()).length,
      books: (await db.booksDao.allBooks()).length,
      analyzedTracks: await count('SELECT COUNT(*) AS n FROM embedding'),
      folders: await scanRoots(),
    );
  }

  @override
  Future<TransferEstimate> estimate(TransferOptions options) async {
    final e = await _exporter.estimate(ExportOptions(audioFolders: options.effectiveFolders));
    return TransferEstimate(
      totalBytes: e.totalBytes,
      sizeLabel: formatBytesRu(e.totalBytes),
      timeLabel: '~${formatDurationRu(e.duration)}',
    );
  }

  ExportOptions _exportOptions(TransferOptions o) =>
      ExportOptions(audioFolders: o.effectiveFolders, appVersion: appVersion, device: device);

  Future<void> _writeArchive(File file, TransferOptions o, void Function(TransferProgress)? onProgress) async {
    final total = (await estimate(o)).totalBytes;
    onProgress?.call(TransferProgress(TransferPhase.preparing, totalBytes: total));
    final sink = FileSink(file);
    try {
      await beforeExport?.call();
      await _exporter.export(
        sink,
        options: _exportOptions(o),
        onProgress: (_, written) =>
            onProgress?.call(TransferProgress(TransferPhase.preparing, doneBytes: written, totalBytes: total)),
      );
    } on Object catch (e) {
      try {
        await sink.close();
      } on Object {
        // Already closed by the writer.
      }
      if (file.existsSync()) await file.delete();
      throw TransferException(TransferErrorKind.storage, 'Не удалось подготовить данные: $e');
    }
  }

  // --------------------------------------------------------------- channel A

  @override
  Future<SendSession> startSend(TransferOptions options, {void Function(TransferProgress)? onProgress}) async {
    final ips = await addresses();
    if (ips.isEmpty) {
      throw const TransferException(TransferErrorKind.network, 'Нет подключения к Wi‑Fi. Подключитесь к сети.');
    }
    final dir = await tempDir();
    final id = newToken();
    final file = File('${dir.path}/send-$id.oxbak');
    await _writeArchive(file, options, onProgress);
    final source = FileSource(file);
    final progress = StreamController<TransferProgress>.broadcast();
    final finished = Completer<void>()..future.ignore();
    TransferServer? server;
    Future<void> cleanup() async {
      await source.close();
      if (file.existsSync()) await file.delete();
      if (!progress.isClosed) await progress.close();
    }

    try {
      final identity = await identityFactory(ips);
      final total = await source.length();
      server = await TransferServer.start(
        identity: identity,
        source: source,
        token: newToken(),
        transferId: id,
        name: file.uri.pathSegments.last,
        chunkSize: chunkSize,
        withSha: total <= 256 * 1024 * 1024,
        idleTimeout: idleTimeout,
        onProgress: (served, t) => progress.isClosed
            ? null
            : progress.add(TransferProgress(TransferPhase.transferring, doneBytes: served, totalBytes: t)),
      );
      final payload = PairingPayload(ips: ips, port: server.port, token: server.token, certSha256: identity.sha256);
      final session = _LanSendSession(payload.encode(), progress.stream, finished.future, () async {
        await server!.stop();
      });
      progress.add(TransferProgress(TransferPhase.waiting, totalBytes: total));
      unawaited(
        server.outcome.then((o) async {
          switch (o) {
            case ServerOutcome.done:
              progress.add(TransferProgress(TransferPhase.done, doneBytes: total, totalBytes: total));
              finished.complete();
            case ServerOutcome.stopped:
              finished.complete();
            case ServerOutcome.timeout:
              finished.completeError(const TransferException(TransferErrorKind.timeout, 'Время ожидания истекло'));
            case ServerOutcome.lockedOut:
              finished.completeError(
                const TransferException(TransferErrorKind.auth, 'Слишком много неверных попыток подключения'),
              );
            case ServerOutcome.receiverFailed:
              finished.completeError(
                const TransferException(TransferErrorKind.corrupt, 'Новый телефон не смог проверить данные'),
              );
          }
          await cleanup();
        }),
      );
      return session;
    } on Object {
      await server?.stop();
      await cleanup();
      rethrow;
    }
  }

  @override
  Future<TransferResult> receive(
    String qrPayload, {
    void Function(TransferProgress)? onProgress,
    TransferCancel? cancel,
  }) async {
    final PairingPayload payload;
    try {
      payload = PairingPayload.decode(qrPayload);
    } on FormatException {
      throw const TransferException(TransferErrorKind.invalidCode, 'Это не QR-код OxwaldPlayer');
    }
    final dir = await tempDir();
    final target = File('${dir.path}/recv-${payload.token.substring(0, 8)}.oxbak');
    final store = FileChunkStore(target);
    final client = TransferClient(payload);
    cancel?.onCancel = client.close;
    final session = TransferSession(store, checkpoints: MemoryCheckpointStore());
    final receiver = TransferReceiver(
      client,
      session,
      maxAttempts: maxAttempts,
      baseDelay: baseDelay,
      isCancelled: () => cancel?.isCancelled ?? false,
      onProgress: (got, total) =>
          onProgress?.call(TransferProgress(TransferPhase.transferring, doneBytes: got, totalBytes: total)),
    );
    try {
      await receiver.run();
      onProgress?.call(const TransferProgress(TransferPhase.verifying));
      await receiver.finish();
      return await _import(target.path, onProgress);
    } on TransferClientException catch (e) {
      if (cancel?.isCancelled ?? false) {
        throw const TransferException(TransferErrorKind.cancelled, 'Перенос отменён');
      }
      if (session.state == TransferState.receiving) await session.abort();
      throw _mapClient(e);
    } finally {
      client.close();
      if (target.existsSync()) await target.delete();
      final part = File('${target.path}.part');
      if (part.existsSync()) await part.delete();
    }
  }

  TransferException _mapClient(TransferClientException e) => switch (e.kind) {
    ClientErrorKind.auth => const TransferException(
      TransferErrorKind.auth,
      'Код уже использован или устарел. Создайте новый QR-код на старом телефоне.',
    ),
    ClientErrorKind.certificate => const TransferException(
      TransferErrorKind.certificate,
      'Сертификат не совпадает с QR-кодом. Соединение отклонено.',
    ),
    ClientErrorKind.network => const TransferException(
      TransferErrorKind.network,
      'Не удалось подключиться. Убедитесь, что оба телефона в одной Wi‑Fi сети.',
    ),
    ClientErrorKind.protocol => const TransferException(TransferErrorKind.corrupt, 'Получены повреждённые данные'),
    ClientErrorKind.interrupted => const TransferException(TransferErrorKind.cancelled, 'Перенос прерван'),
  };

  // --------------------------------------------------------------- channel B

  @override
  Future<String> exportFile(TransferOptions options, {void Function(TransferProgress)? onProgress}) async {
    final stamp = clock.now().toUtc().toIso8601String().replaceAll(RegExp(r'[-:]'), '').substring(0, 13);
    final name = 'oxwald-$stamp.oxbak';
    Object? lastError;
    for (final d in exportDirs) {
      final file = File('$d/$name');
      try {
        await file.parent.create(recursive: true);
        await _writeArchive(file, options, onProgress);
        return file.path;
      } on Object catch (e) {
        lastError = e;
      }
    }
    throw TransferException(TransferErrorKind.storage, 'Не удалось сохранить файл: $lastError');
  }

  @override
  Future<void> shareFile(String path) => share(path);

  @override
  Future<String?> pickBackupFile() => pickFile();

  @override
  Future<TransferResult> importFile(String path, {void Function(TransferProgress)? onProgress}) =>
      _import(path, onProgress);

  Future<TransferResult> _import(String path, void Function(TransferProgress)? onProgress) async {
    onProgress?.call(const TransferProgress(TransferPhase.importing));
    final file = File(path);
    if (!file.existsSync()) throw const TransferException(TransferErrorKind.storage, 'Файл не найден');
    final source = FileSource(file);
    try {
      final reader = await BackupReader.open(source);
      final hasAudio = (reader.manifest.counts['audioFiles'] ?? 0) > 0;
      final report = await BackupImporter(db).import(
        reader,
        ImportOptions(
          audioRestorer: hasAudio ? FileAudioRestorer(Directory(audioRestoreRoot)) : null,
          afterAudioRestore: afterAudioRestore,
        ),
      );
      onProgress?.call(const TransferProgress(TransferPhase.done));
      return TransferResult(
        matched: report.matched,
        total: report.total,
        summary: report.booksSkipped == 0
            ? report.summaryRu
            : '${report.summaryRu}. Прогресс книг будет восстановлен, когда их файлы появятся в медиатеке.',
        unmatched: [for (final t in report.unmatched) t.artist.isEmpty ? t.title : '${t.artist} — ${t.title}'],
        audioRestored: report.audioRestored,
      );
    } on UnsupportedBackupVersion {
      throw const TransferException(TransferErrorKind.corrupt, 'Файл создан более новой версией приложения');
    } on BackupException catch (e) {
      throw TransferException(TransferErrorKind.corrupt, 'Файл повреждён или не является .oxbak (${e.message})');
    } finally {
      await source.close();
    }
  }
}

class _LanSendSession implements SendSession {
  _LanSendSession(this.qrPayload, this.progress, this.finished, this._stop);

  @override
  final String qrPayload;
  @override
  final Stream<TransferProgress> progress;
  @override
  final Future<void> finished;
  final Future<void> Function() _stop;

  @override
  Future<void> cancel() => _stop();
}
