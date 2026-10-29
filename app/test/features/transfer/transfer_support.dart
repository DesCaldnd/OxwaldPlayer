// drift / oxwald_core are workspace dependencies reached through oxwald_data; tests import them directly.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:oxwald_app/domain/transfer.dart';
import 'package:oxwald_app/features/transfer/logic/self_signed_cert.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';

SelfSignedIdentity? _identity;

/// One real RSA-2048 self-signed identity for the whole test run.
SelfSignedIdentity sharedIdentity() => _identity ??= generateSelfSignedIdentitySync(ips: ['127.0.0.1']);

Uint8List randomBytes(int n, [int seed = 1]) {
  final r = Random(seed);
  return Uint8List.fromList(List.generate(n, (_) => r.nextInt(256)));
}

OxwaldDatabase openDb() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return OxwaldDatabase(NativeDatabase.memory(), clock: FakeClock(DateTime.utc(2026, 10, 29, 12)));
}

const musicRoot = '/storage/emulated/0/Music';

Track mkTrack(int i, {String? root}) => Track(
  id: 0,
  path: '${root ?? musicRoot}/a/t$i.mp3',
  size: 1000 + i,
  mtime: 10,
  durationMs: 200000,
  title: 'Song $i',
  artist: 'Artist ${i % 2}',
  album: 'Album',
  headHash: 'h$i',
  addedAt: 1,
);

/// [n] tracks, a few listening events, a like and a playlist.
Future<List<int>> seedLibrary(OxwaldDatabase db, {int n = 4, bool state = true}) async {
  final ids = await db.tracksDao.upsertAll([for (var i = 0; i < n; i++) mkTrack(i)]);
  if (!state) return ids;
  final events = [
    for (var k = 0; k < 6; k++)
      PlayEvent(
        id: 'e$k',
        trackId: ids[k % n],
        startedAt: 1000000 + k * 1000,
        endedAt: 1000000 + k * 1000 + 60000,
        playedMs: 60000,
        durationMs: 200000,
        endReason: EndReason.completed,
        source: PlaySource.playlist,
        speed: 1,
        exitPositionMs: 5,
      ),
  ];
  await db.batch((b) => b.insertAll(db.playEvents, [for (final e in events) e.toCompanion()]));
  for (final t in {for (final e in events) e.trackId}) {
    await db.playEventsDao.recomputeStats(t);
  }
  await db.statsDao.setRating(ids[0], Rating.like);
  final pl = await db.playlistsDao.create('Road');
  await db.playlistsDao.addTracks(pl, [ids[1], ids[2]]);
  return ids;
}

/// [TransferService] fake for widget and controller tests.
class FakeTransferService implements TransferService {
  FakeTransferService({this.overviewValue = const TransferOverview()});

  TransferOverview overviewValue;
  TransferEstimate estimateValue = const TransferEstimate(
    totalBytes: 38200000000,
    sizeLabel: '38,2 ГБ',
    timeLabel: '~25 мин',
  );
  final estimates = <TransferOptions>[];
  final sends = <TransferOptions>[];
  final exports = <TransferOptions>[];
  final scanned = <String>[];
  final imported = <String>[];
  final shared = <String>[];
  FakeSendSession? session;
  Object? sendError;
  Object? exportError;
  Object? receiveError;
  Completer<TransferResult>? receiveGate;
  TransferResult result = const TransferResult(
    matched: 3,
    total: 4,
    summary: 'Сопоставлено 3 из 4, 1 не найдено',
    unmatched: ['A — B'],
  );
  String? pickResult;
  String exportPath = '/tmp/oxwald.oxbak';

  @override
  Future<TransferOverview> overview() async => overviewValue;

  @override
  Future<TransferEstimate> estimate(TransferOptions options) async {
    estimates.add(options);
    return estimateValue;
  }

  @override
  Future<SendSession> startSend(TransferOptions options, {void Function(TransferProgress)? onProgress}) async {
    sends.add(options);
    onProgress?.call(const TransferProgress(TransferPhase.preparing, doneBytes: 1, totalBytes: 2));
    if (sendError != null) throw sendError!;
    return session = FakeSendSession();
  }

  @override
  Future<String> exportFile(TransferOptions options, {void Function(TransferProgress)? onProgress}) async {
    exports.add(options);
    if (exportError != null) throw exportError!;
    return exportPath;
  }

  @override
  Future<void> shareFile(String path) async => shared.add(path);

  @override
  Future<TransferResult> receive(
    String qrPayload, {
    void Function(TransferProgress)? onProgress,
    TransferCancel? cancel,
  }) async {
    scanned.add(qrPayload);
    onProgress?.call(const TransferProgress(TransferPhase.transferring, doneBytes: 1, totalBytes: 4));
    if (receiveError != null) throw receiveError!;
    final g = receiveGate;
    if (g != null) {
      cancel?.onCancel = () => g.completeError(const TransferException(TransferErrorKind.cancelled, 'x'));
      return g.future;
    }
    return result;
  }

  @override
  Future<String?> pickBackupFile() async => pickResult;

  @override
  Future<TransferResult> importFile(String path, {void Function(TransferProgress)? onProgress}) async {
    imported.add(path);
    onProgress?.call(const TransferProgress(TransferPhase.importing));
    if (receiveError != null) throw receiveError!;
    return result;
  }
}

class FakeSendSession implements SendSession {
  final progressController = StreamController<TransferProgress>.broadcast(sync: true);
  final done = Completer<void>();
  bool cancelled = false;

  @override
  String get qrPayload => '{"v":1,"fake":true}';

  @override
  Stream<TransferProgress> get progress => progressController.stream;

  @override
  Future<void> get finished => done.future;

  @override
  Future<void> cancel() async => cancelled = true;
}
