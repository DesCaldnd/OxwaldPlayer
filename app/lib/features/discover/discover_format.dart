import '../../domain/discover.dart';
import '../../l10n/l10n.dart';

/// «Похоже на: A, B», «У вас 2 из 5 альбомов», …
String reasonText(AppLocalizations l10n, DiscoverReason r) => switch (r.kind) {
  DiscoverReasonKind.similarTo => l10n.discoverSimilarTo(_joinNames(l10n, r.names)),
  DiscoverReasonKind.haveAlbums => l10n.discoverReasonHaveAlbums(r.owned, r.total),
  DiscoverReasonKind.listenedWith => l10n.discoverReasonListenedWith(r.names.isEmpty ? '' : r.names.first),
  DiscoverReasonKind.newRelease => l10n.discoverReasonNewRelease,
  DiscoverReasonKind.earlyAlbum => l10n.discoverReasonEarlyAlbum,
};

/// Names are listed with commas (no conjunction), so no case inflection is needed in any language.
String _joinNames(AppLocalizations l10n, List<String> names) => names.take(2).join(', ');

/// Tile title: «Исполнитель: X», or «Артист — «Альбом» (2020)» / «(сингл, 2025)».
String suggestionTitle(AppLocalizations l10n, DiscoverItem item) {
  if (item.kind == DiscoverKind.artist) return l10n.discoverArtistPrefix(item.title);
  final buf = StringBuffer('${item.artist} — «${item.title}»');
  final year = item.year;
  if (item.isSingle && year != null) {
    buf.write(' ${l10n.discoverSingleYear('$year')}');
  } else if (year != null) {
    buf.write(' ($year)');
  }
  return buf.toString();
}

/// Text copied by «Скопировать»: «Скачать: Артист — «Альбом» (2020)».
String copyText(AppLocalizations l10n, DiscoverItem item) => l10n.discoverCopyLine(suggestionTitle(l10n, item));

/// «Солёный Ветер · альбом · 9 треков» / «Нетлейбл «Полынь» · трек».
String cardMeta(AppLocalizations l10n, DiscoverItem item) => item.kind == DiscoverKind.album
    ? l10n.discoverAlbumMeta(item.artist, l10n.commonTracks(item.files.length))
    : l10n.discoverTrackMeta(item.artist);
