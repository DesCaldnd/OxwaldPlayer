import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../domain/discover.dart';

/// Commits a downloaded temp file at [sourcePath] into the device Music collection (e.g. Android MediaStore).
typedef DiscoverCommitFile =
    Future<String?> Function({required String sourcePath, required String relativeDir, required String fileName});

/// [DiscoverHttp] over `dart:io` [HttpClient].
class IoDiscoverHttp implements DiscoverHttp {
  IoDiscoverHttp({HttpClient? client, this.timeout = const Duration(seconds: 20)}) : _client = client ?? HttpClient();

  final HttpClient _client;
  final Duration timeout;

  @override
  Future<DiscoverHttpResponse> get(Uri url, {Map<String, String> headers = const {}}) async {
    final req = await _client.getUrl(url).timeout(timeout);
    headers.forEach(req.headers.set);
    final res = await req.close().timeout(timeout);
    final body = await res.transform(utf8.decoder).join().timeout(timeout);
    return DiscoverHttpResponse(res.statusCode, body);
  }
}

/// [DiscoverDownloader] over `dart:io`.
///
/// When [commit] is supplied (e.g. Android Scoped Storage via MediaStore), downloads into a temporary file and commits
/// it through [commit], always deleting the temp file afterwards. Otherwise writes `<dest>.part` and renames it into
/// place atomically.
class IoDiscoverDownloader implements DiscoverDownloader {
  IoDiscoverDownloader({
    HttpClient? client,
    this.timeout = const Duration(seconds: 30),
    Directory? tempDir,
    this.commit,
  }) : _client = client ?? HttpClient(),
       _tempDir = tempDir;

  final HttpClient _client;
  final Duration timeout;
  final Directory? _tempDir;
  final DiscoverCommitFile? commit;

  static int _seq = 0;
  static final RegExp _storagePrefix = RegExp(r'^/(?:storage/emulated/\d+|sdcard)/');

  /// Splits [destPath] into a MediaStore `RELATIVE_PATH` (e.g. `Music/OxwaldPlayer/Artist/Album`) and
  /// `DISPLAY_NAME` (e.g. `01 - Track.mp3`).
  static ({String relativeDir, String fileName}) splitMediaStorePath(String destPath) {
    final normalized = destPath.replaceAll('\\', '/');
    final slash = normalized.lastIndexOf('/');
    final fileName = slash >= 0 ? normalized.substring(slash + 1) : normalized;
    var dir = slash > 0 ? normalized.substring(0, slash) : '';
    if (_storagePrefix.hasMatch(dir)) {
      dir = dir.replaceFirst(_storagePrefix, '');
    } else {
      final musicIdx = dir.indexOf('/Music/');
      if (musicIdx >= 0) {
        dir = dir.substring(musicIdx + 1);
      } else if (dir.endsWith('/Music')) {
        dir = 'Music';
      } else {
        dir = dir.replaceFirst(RegExp(r'^/+'), '');
      }
    }
    if (dir.isEmpty) dir = 'Music/OxwaldPlayer';
    return (relativeDir: dir, fileName: fileName);
  }

  @override
  Future<void> download(Uri url, String destPath, {void Function(int received, int? total)? onProgress}) async {
    final commitFn = commit;
    File? part;
    IOSink? sink;
    try {
      if (commitFn != null) {
        final dir = _tempDir ?? Directory.systemTemp;
        if (!dir.existsSync()) await dir.create(recursive: true);
        part = File('${dir.path}/oxwald_dl_${DateTime.now().microsecondsSinceEpoch}_${_seq++}.part');
      } else {
        final dest = File(destPath);
        await dest.parent.create(recursive: true);
        part = File('$destPath.part');
      }

      final req = await _client.getUrl(url).timeout(timeout);
      req
        ..followRedirects = true
        ..maxRedirects = 10
        ..headers.set('User-Agent', 'OxwaldPlayer/0.1 ( https://github.com/DesCaldnd/OxwaldPlayer )');
      final res = await req.close().timeout(timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        await res.drain<void>();
        throw DiscoverException('HTTP ${res.statusCode} for ${url.host}');
      }
      final total = res.contentLength >= 0 ? res.contentLength : null;
      var received = 0;
      sink = part.openWrite();
      await sink.addStream(
        res.map((chunk) {
          received += chunk.length;
          onProgress?.call(received, total);
          return chunk;
        }),
      );
      await sink.close();
      sink = null;

      if (commitFn != null) {
        final (:relativeDir, :fileName) = splitMediaStorePath(destPath);
        await commitFn(sourcePath: part.path, relativeDir: relativeDir, fileName: fileName);
      } else {
        await part.rename(destPath);
      }
    } on Object catch (e) {
      throw e is DiscoverException ? e : DiscoverException('Download failed: $e');
    } finally {
      try {
        await sink?.close();
      } on Object {
        // ignored: the original error is more useful
      }
      if (part != null && part.existsSync()) {
        try {
          await part.delete();
        } on Object {
          // ignored: best-effort temp cleanup
        }
      }
    }
  }
}
