import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../domain/discover.dart';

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

/// [DiscoverDownloader] over `dart:io`: writes `<dest>.part`, renames when complete, deletes it on failure.
class IoDiscoverDownloader implements DiscoverDownloader {
  IoDiscoverDownloader({HttpClient? client}) : _client = client ?? HttpClient();

  final HttpClient _client;

  @override
  Future<void> download(Uri url, String destPath, {void Function(int received, int? total)? onProgress}) async {
    final dest = File(destPath);
    await dest.parent.create(recursive: true);
    final part = File('$destPath.part');
    IOSink? sink;
    try {
      final req = await _client.getUrl(url);
      req.headers.set('User-Agent', 'OxwaldPlayer/0.1 ( https://github.com/DesCaldnd/OxwaldPlayer )');
      final res = await req.close();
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
      await part.rename(destPath);
    } on Object catch (e) {
      try {
        await sink?.close();
      } on Object {
        // ignored: the original error is more useful
      }
      if (part.existsSync()) await part.delete();
      throw e is DiscoverException ? e : DiscoverException('Download failed: $e');
    }
  }
}
