import 'dart:convert';
import 'dart:io';

import '../logic/lyrics_service.dart';

/// [LyricsFiles] over dart:io (UTF-8; tolerant of invalid bytes).
class IoLyricsFiles implements LyricsFiles {
  const IoLyricsFiles();

  @override
  Future<String?> readText(String path) async {
    try {
      final f = File(path);
      if (!await f.exists()) return null;
      return utf8.decode(await f.readAsBytes(), allowMalformed: true);
    } on Object {
      return null;
    }
  }

  @override
  Future<bool> writeText(String path, String content) async {
    try {
      await File(path).writeAsString(content, flush: true);
      return true;
    } on Object {
      return false;
    }
  }
}

/// [HttpGetPort] over dart:io [HttpClient] with a request timeout.
class IoHttpGet implements HttpGetPort {
  const IoHttpGet({this.timeout = const Duration(seconds: 10)});

  final Duration timeout;

  @override
  Future<HttpResponse> get(Uri uri, {Map<String, String> headers = const {}}) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client.getUrl(uri).timeout(timeout);
      headers.forEach(req.headers.set);
      final res = await req.close().timeout(timeout);
      final body = await res.transform(utf8.decoder).join().timeout(timeout);
      return HttpResponse(res.statusCode, body);
    } finally {
      client.close(force: true);
    }
  }
}
