import 'dart:async';
import 'dart:convert';

import 'package:oxwald_app/domain/discover.dart';

/// Scripted [DiscoverHttp]: first matching route wins; records every request.
class FakeDiscoverHttp implements DiscoverHttp {
  final routes = <({bool Function(Uri) match, FutureOr<DiscoverHttpResponse> Function(Uri) reply})>[];
  final requests = <({Uri url, Map<String, String> headers})>[];
  bool offline = false;

  void on(bool Function(Uri) match, String body, {int status = 200}) =>
      routes.add((match: match, reply: (_) => DiscoverHttpResponse(status, body)));

  void onPath(String pathPart, String body, {int status = 200}) =>
      on((u) => u.path.contains(pathPart), body, status: status);

  int count(bool Function(Uri) f) => requests.where((r) => f(r.url)).length;

  @override
  Future<DiscoverHttpResponse> get(Uri url, {Map<String, String> headers = const {}}) async {
    requests.add((url: url, headers: headers));
    if (offline) throw const FormatException('socket closed');
    for (final r in routes) {
      if (r.match(url)) return r.reply(url);
    }
    return const DiscoverHttpResponse(404, '{}');
  }
}

/// Downloader that "writes" nothing: records calls and reports progress.
class FakeDiscoverDownloader implements DiscoverDownloader {
  final calls = <({Uri url, String dest})>[];
  Object? failWith;
  Completer<void>? gate;
  void Function(void Function(int, int?) progress)? onStart;

  @override
  Future<void> download(Uri url, String destPath, {void Function(int received, int? total)? onProgress}) async {
    calls.add((url: url, dest: destPath));
    onProgress?.call(50, 100);
    onStart?.call(onProgress ?? (_, _) {});
    if (gate != null) await gate!.future;
    if (failWith != null) throw failWith!;
    onProgress?.call(100, 100);
  }
}

String jsonOf(Object o) => jsonEncode(o);
