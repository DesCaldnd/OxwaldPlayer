import '../../../domain/discover.dart';
import 'fetcher.dart';

class ArchiveItem {
  const ArchiveItem({required this.identifier, required this.title, this.creator, this.licenseUrl, this.year});

  final String identifier;
  final String title;
  final String? creator;
  final String? licenseUrl;
  final int? year;

  DiscoverLicense? get license => DiscoverLicense.fromUrl(licenseUrl);

  String get coverUrl => 'https://archive.org/services/img/$identifier';
}

/// Internet Archive: advanced search of CC-licensed audio + item file listing. Keyless.
class ArchiveClient {
  ArchiveClient(this.fetcher, {this.host = 'archive.org'});

  final DiscoverFetcher fetcher;
  final String host;

  /// Quotes [s] for the Lucene query (`"` and `\` escaped).
  static String quote(String s) => '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

  Future<List<ArchiveItem>> searchByCreator(String creator, {int rows = 5}) async {
    final url = Uri.https(host, '/advancedsearch.php', {
      'q': 'mediatype:audio AND licenseurl:*creativecommons* AND creator:${quote(creator)}',
      'fl[]': ['identifier', 'title', 'creator', 'licenseurl', 'year'],
      'sort[]': 'downloads desc',
      'rows': '$rows',
      'output': 'json',
    });
    return parseSearch(await fetcher.getJson(url));
  }

  /// MP3 files of [identifier] in track order.
  Future<List<RemoteAudio>> audioFiles(String identifier, {int max = 30}) async {
    final url = Uri.https(host, '/metadata/$identifier');
    return parseFiles(await fetcher.getJson(url), identifier, host: host, max: max);
  }

  static List<ArchiveItem> parseSearch(Object? json) {
    final resp = json is Map ? json['response'] : null;
    final docs = resp is Map ? resp['docs'] : null;
    if (docs is! List) return const [];
    return [
      for (final d in docs)
        if (d is Map && d['identifier'] is String)
          ArchiveItem(
            identifier: d['identifier'] as String,
            title: _str(d['title']) ?? d['identifier'] as String,
            creator: _str(d['creator']),
            licenseUrl: _str(d['licenseurl']),
            year: int.tryParse(_str(d['year']) ?? ''),
          ),
    ];
  }

  /// IA returns a string or a list of strings for most fields.
  static String? _str(Object? v) {
    if (v is String) return v;
    if (v is List && v.isNotEmpty && v.first is String) return v.first as String;
    if (v is num) return '$v';
    return null;
  }

  static List<RemoteAudio> parseFiles(Object? json, String identifier, {String host = 'archive.org', int max = 30}) {
    final files = json is Map ? json['files'] : null;
    if (files is! List) return const [];
    final mp3 = <({String name, String title, int? track})>[];
    for (final f in files) {
      if (f is! Map || f['name'] is! String) continue;
      final name = f['name'] as String;
      final fmt = '${f['format']}'.toLowerCase();
      if (!name.toLowerCase().endsWith('.mp3') || !fmt.contains('mp3') || '${f['source']}' == 'metadata') continue;
      mp3.add((
        name: name,
        title: _str(f['title']) ?? name.substring(name.lastIndexOf('/') + 1).replaceAll(RegExp(r'\.mp3$', caseSensitive: false), ''),
        track: int.tryParse(_str(f['track']) ?? ''),
      ));
    }
    mp3.sort((a, b) {
      final c = (a.track ?? 1 << 30).compareTo(b.track ?? 1 << 30);
      return c != 0 ? c : a.name.compareTo(b.name);
    });
    return [
      for (final (i, f) in mp3.take(max).indexed)
        RemoteAudio(
          url: Uri.https(host, '/download/$identifier/${f.name}'),
          title: f.title,
          trackNo: f.track ?? i + 1,
        ),
    ];
  }
}
