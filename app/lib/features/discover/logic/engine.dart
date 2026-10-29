import '../../../domain/discover.dart';
import '../data/archive_client.dart';
import '../data/jamendo_client.dart';
import '../data/listenbrainz_client.dart';
import '../data/musicbrainz_client.dart';

/// Pure ranking / filtering logic of the recommendation engine (no I/O).

/// How many top artists seed the recommendations.
const int discoverSeedCount = 20;

/// Name normalised for comparisons: lower case, ё→е, no «the », no punctuation or spaces.
String normalizeName(String s) {
  var t = s.toLowerCase().replaceAll('ё', 'е').trim();
  if (t.startsWith('the ')) t = t.substring(4);
  return t.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
}

/// Album title normalised for «have it?» checks: also drops «(Deluxe Edition)» / «[Remastered]» suffixes.
String normalizeAlbum(String s) => normalizeName(
  s.toLowerCase().replaceAll(RegExp(r'\s*[\(\[][^\)\]]*[\)\]]'), '').replaceAll(RegExp(r'\s+-\s*(ep|single)$'), ''),
);

/// The [count] heaviest artists of [lib] (weight > 0), heaviest first.
List<SeedArtist> selectSeeds(DiscoverLibrary lib, {int count = discoverSeedCount}) {
  final seeds = lib.topArtists.where((s) => s.weight > 0 && s.name.trim().isNotEmpty).toList()
    ..sort((a, b) => b.weight.compareTo(a.weight));
  return seeds.take(count).toList();
}

class RankedArtist {
  const RankedArtist({required this.name, required this.mbid, required this.score, required this.because});

  final String name;
  final String mbid;
  final double score;

  /// Seed artists that contributed most, strongest first.
  final List<String> because;
}

/// Ranks artists similar to your seeds.
///
/// Every seed contributes `weight/maxWeight × score/maxScoreOfThatSeed` to each of its similar artists; artists you
/// already have (and the seeds) are excluded; ties break by name. [because] lists the two strongest contributors.
List<RankedArtist> rankSimilarArtists({
  required List<SeedArtist> seeds,
  required Map<String, List<SimilarArtist>> similar,
  required Set<String> ownedArtists,
  int limit = 20,
}) {
  final owned = {for (final a in ownedArtists) normalizeName(a), for (final s in seeds) normalizeName(s.name)};
  final maxWeight = seeds.fold<double>(0, (m, s) => s.weight > m ? s.weight : m);
  if (maxWeight <= 0) return const [];
  final acc = <String, _Acc>{};
  for (final seed in seeds) {
    final list = similar[seed.name] ?? const [];
    final maxScore = list.fold<double>(0, (m, s) => s.score > m ? s.score : m);
    if (maxScore <= 0) continue;
    for (final s in list) {
      final key = normalizeName(s.name);
      if (key.isEmpty || owned.contains(key) || s.score <= 0) continue;
      final part = (seed.weight / maxWeight) * (s.score / maxScore);
      final a = acc.putIfAbsent(key, () => _Acc(s.name, s.mbid));
      a.score += part;
      a.parts[seed.name] = (a.parts[seed.name] ?? 0) + part;
    }
  }
  final ranked = acc.values.toList()
    ..sort((a, b) {
      final c = b.score.compareTo(a.score);
      return c != 0 ? c : a.name.compareTo(b.name);
    });
  return [
    for (final a in ranked.take(limit))
      RankedArtist(
        name: a.name,
        mbid: a.mbid,
        score: a.score,
        because: (a.parts.entries.toList()..sort((x, y) => y.value.compareTo(x.value)))
            .take(2)
            .map((e) => e.key)
            .toList(),
      ),
  ];
}

class _Acc {
  _Acc(this.name, this.mbid);

  final String name;
  final String mbid;
  double score = 0;
  final Map<String, double> parts = {};
}

const Set<String> _excludedSecondary = {
  'live',
  'compilation',
  'remix',
  'dj-mix',
  'mixtape/street',
  'demo',
  'soundtrack',
  'spokenword',
  'interview',
  'audiobook',
  'audio drama',
  'field recording',
};

/// A discography entry we may suggest: album / EP / single without live / compilation / remix… types.
bool isSuggestibleRelease(MbReleaseGroup g) {
  final p = g.primaryType.toLowerCase();
  if (p != 'album' && p != 'ep' && p != 'single') return false;
  return !g.secondaryTypes.any((s) => _excludedSecondary.contains(s.toLowerCase()));
}

/// «Альбомы»: releases from the discography [groups] of [artist] that are not in [ownedTitles].
///
/// Reason: `haveAlbums` («У вас 2 из 5 альбомов») when you own at least one of the artist's albums, `newRelease` for
/// a release in the last year, `earlyAlbum` for the oldest missing album otherwise. Singles only count as «new».
List<DiscoverItem> missingAlbums({
  required String artist,
  required List<MbReleaseGroup> groups,
  required List<String> ownedTitles,
  required DateTime now,
  int limit = 2,
}) {
  final have = {for (final t in ownedTitles) normalizeAlbum(t)};
  final real = groups.where(isSuggestibleRelease).toList();
  final albums = real.where((g) => g.primaryType.toLowerCase() == 'album').toList();
  final ownedAlbums = albums.where((g) => have.contains(normalizeAlbum(g.title))).length;
  final missing = real.where((g) => !have.contains(normalizeAlbum(g.title))).toList()
    ..sort((a, b) {
      final ay = a.year ?? 1 << 20;
      final by = b.year ?? 1 << 20;
      return by.compareTo(ay);
    });
  // dedupe by normalised title (several release groups for the same record)
  final seen = <String>{};
  final unique = [
    for (final g in missing)
      if (seen.add(normalizeAlbum(g.title))) g,
  ];
  final oldest = unique.where((g) => g.year != null && g.primaryType.toLowerCase() == 'album').toList()
    ..sort((a, b) => a.year!.compareTo(b.year!));
  final out = <DiscoverItem>[];
  for (final g in unique) {
    final isSingle = g.primaryType.toLowerCase() != 'album';
    final recent = g.year != null && _isRecent(g, now);
    final DiscoverReason reason;
    if (recent) {
      reason = const DiscoverReason(DiscoverReasonKind.newRelease);
    } else if (isSingle) {
      continue; // old singles are noise
    } else if (ownedAlbums > 0) {
      reason = DiscoverReason(DiscoverReasonKind.haveAlbums, owned: ownedAlbums, total: albums.length);
    } else if (oldest.isNotEmpty && identical(oldest.first, g)) {
      reason = const DiscoverReason(DiscoverReasonKind.earlyAlbum);
    } else {
      continue;
    }
    out.add(
      DiscoverItem(
        id: 'mb:${g.id}',
        kind: DiscoverKind.album,
        title: g.title,
        artist: artist,
        album: g.title,
        year: g.year,
        reason: reason,
        source: DiscoverSource.musicBrainz,
        isSingle: isSingle,
      ),
    );
    if (out.length >= limit) break;
  }
  return out;
}

bool _isRecent(MbReleaseGroup g, DateTime now) {
  final d = g.firstReleaseDate;
  if (d == null) return false;
  final parts = d.split('-').map(int.tryParse).toList();
  final date = DateTime(parts[0] ?? 0, parts.length > 1 ? (parts[1] ?? 1) : 1, parts.length > 2 ? (parts[2] ?? 1) : 1);
  return now.difference(date).inDays <= 365;
}

/// Jamendo track → downloadable item, or null when not legally free.
DiscoverItem? jamendoTrackItem(JamendoTrack t, DiscoverReason reason) {
  final license = t.freeLicense;
  if (license == null) return null;
  return DiscoverItem(
    id: 'jamendo:t${t.id}',
    kind: DiscoverKind.track,
    title: t.name,
    artist: t.artist,
    album: t.albumName,
    year: t.year,
    coverUrl: t.image,
    reason: reason,
    source: DiscoverSource.jamendo,
    license: license,
    files: [RemoteAudio(url: Uri.parse(t.downloadUrl!), title: t.name, trackNo: t.position)],
    isSingle: true,
  );
}

/// Jamendo album → downloadable item; every track must be free and downloadable, otherwise null.
DiscoverItem? jamendoAlbumItem(JamendoAlbum a, DiscoverReason reason) {
  if (a.tracks.isEmpty) return null;
  final licenses = [for (final t in a.tracks) t.freeLicense];
  if (licenses.any((l) => l == null)) return null;
  return DiscoverItem(
    id: 'jamendo:a${a.id}',
    kind: DiscoverKind.album,
    title: a.name,
    artist: a.artist,
    album: a.name,
    year: a.year,
    coverUrl: a.image,
    reason: reason,
    source: DiscoverSource.jamendo,
    license: licenses.first,
    files: [
      for (final (i, t) in a.tracks.indexed)
        RemoteAudio(url: Uri.parse(t.downloadUrl!), title: t.name, trackNo: t.position ?? i + 1),
    ],
  );
}

/// Internet Archive item + its mp3 files → downloadable item, or null (no CC licence / no files).
DiscoverItem? archiveItem(ArchiveItem a, List<RemoteAudio> files, DiscoverReason reason, {String? fallbackArtist}) {
  final license = a.license;
  if (license == null || files.isEmpty) return null;
  return DiscoverItem(
    id: 'ia:${a.identifier}',
    kind: files.length > 1 ? DiscoverKind.album : DiscoverKind.track,
    title: a.title,
    artist: a.creator ?? fallbackArtist ?? '',
    album: a.title,
    year: a.year,
    coverUrl: a.coverUrl,
    reason: reason,
    source: DiscoverSource.internetArchive,
    license: license,
    files: files,
    isSingle: files.length == 1,
  );
}
