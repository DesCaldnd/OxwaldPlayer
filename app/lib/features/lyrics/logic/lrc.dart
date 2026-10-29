import '../../../domain/lyrics.dart';

/// Result of parsing LRC/plain text.
class LrcDocument {
  const LrcDocument(this.lyrics, {this.meta = const {}, this.offsetMs = 0, this.lengthMs});

  final Lyrics lyrics;

  /// Metadata tags (`ti`, `ar`, `al`, `by`, ...), lower-cased keys.
  final Map<String, String> meta;

  /// Value of `[offset:]` (already applied to line times).
  final int offsetMs;

  /// `[length:mm:ss]` in ms, if present.
  final int? lengthMs;
}

final _timeTag = RegExp(r'^(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?$');
final _metaTag = RegExp(r'^([A-Za-z#]+)\s*:(.*)$');
final _wordTag = RegExp(r'<\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?>');

/// Milliseconds of `mm:ss(.xx|.xxx)`; null when [s] is not a time stamp.
int? parseLrcTime(String s) {
  final m = _timeTag.firstMatch(s.trim());
  if (m == null) return null;
  final frac = m.group(3);
  var ms = 0;
  if (frac != null) ms = (int.parse(frac.padRight(3, '0')));
  return int.parse(m.group(1)!) * 60000 + int.parse(m.group(2)!) * 1000 + ms;
}

/// Parses LRC (or plain text). Text without any time stamp becomes `Lyrics.plain`.
LrcDocument parseLrc(String input) {
  var text = input;
  if (text.startsWith('﻿')) text = text.substring(1);
  final rawLines = text.split(RegExp(r'\r\n|\n|\r'));

  final meta = <String, String>{};
  var offset = 0;
  int? length;
  final timed = <LyricLine>[];
  final plainLines = <String>[];

  for (final raw in rawLines) {
    var rest = raw.trimLeft();
    final times = <int>[];
    var sawTag = false;
    while (rest.startsWith('[')) {
      final end = rest.indexOf(']');
      if (end < 0) break;
      final inner = rest.substring(1, end);
      final t = parseLrcTime(inner);
      if (t != null) {
        times.add(t);
      } else {
        final m = _metaTag.firstMatch(inner);
        if (m == null) break;
        final key = m.group(1)!.toLowerCase();
        final value = m.group(2)!.trim();
        if (times.isEmpty) {
          sawTag = true;
          if (key == 'offset') {
            offset = int.tryParse(value.replaceFirst('+', '')) ?? offset;
          } else if (key == 'length') {
            length = parseLrcTime(value) ?? (int.tryParse(value) == null ? null : int.parse(value) * 1000);
          } else {
            meta[key] = value;
          }
        } else {
          break;
        }
      }
      rest = rest.substring(end + 1);
    }
    if (times.isEmpty && sawTag && rest.trim().isEmpty) continue; // pure metadata line
    final content = rest.replaceAll(_wordTag, '').replaceAll(RegExp(r'[ \t]+'), ' ').trim();
    if (times.isNotEmpty) {
      for (final t in times) {
        timed.add(LyricLine(t, content));
      }
    } else {
      plainLines.add(raw.replaceAll(_wordTag, '').trimRight());
    }
  }

  if (timed.isNotEmpty) {
    final shifted = [for (final l in timed) LyricLine((l.timeMs - offset) < 0 ? 0 : l.timeMs - offset, l.text)];
    // Stable sort by time.
    final indexed = [for (var i = 0; i < shifted.length; i++) (i, shifted[i])]
      ..sort((a, b) {
        final c = a.$2.timeMs.compareTo(b.$2.timeMs);
        return c != 0 ? c : a.$1.compareTo(b.$1);
      });
    return LrcDocument(
      Lyrics(synced: [for (final e in indexed) e.$2]),
      meta: meta,
      offsetMs: offset,
      lengthMs: length,
    );
  }
  final body = plainLines.join('\n').trim();
  return LrcDocument(
    Lyrics(plain: body.isEmpty ? null : body),
    meta: meta,
    offsetMs: offset,
    lengthMs: length,
  );
}

/// Index of the line playing at [positionMs]: the last line with `timeMs <= positionMs`, or -1 before the first.
int currentLineIndex(List<LyricLine> lines, int positionMs) {
  var lo = 0;
  var hi = lines.length - 1;
  var ans = -1;
  while (lo <= hi) {
    final mid = (lo + hi) >> 1;
    if (lines[mid].timeMs <= positionMs) {
      ans = mid;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return ans;
}

String _stamp(int ms) {
  final m = ms ~/ 60000;
  final s = (ms % 60000) ~/ 1000;
  final cs = (ms % 1000) ~/ 10;
  String p(int v) => v.toString().padLeft(2, '0');
  return '[${p(m)}:${p(s)}.${p(cs)}]';
}

/// Serializes to LRC (synced) or plain text. Metadata tags are written when given.
String serializeLrc(Lyrics lyrics, {String? title, String? artist, String? album, int? lengthMs}) {
  final b = StringBuffer();
  void tag(String k, String? v) {
    if (v != null && v.isNotEmpty) b.writeln('[$k:$v]');
  }

  if (!lyrics.isSynced) return lyrics.plain ?? '';
  tag('ti', title);
  tag('ar', artist);
  tag('al', album);
  if (lengthMs != null) {
    final s = lengthMs ~/ 1000;
    tag('length', '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}');
  }
  for (final l in lyrics.synced!) {
    b.writeln('${_stamp(l.timeMs)}${l.text}');
  }
  return b.toString();
}
