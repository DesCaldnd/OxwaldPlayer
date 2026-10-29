import '../../../domain/discover.dart';
import '../data/archive_client.dart';
import '../data/fetcher.dart';
import '../data/jamendo_client.dart';
import '../data/listenbrainz_client.dart';
import '../data/musicbrainz_client.dart';
import 'discover_repository.dart';

/// Assembles the default [DiscoverRepository] from the ports.
DiscoverRepository buildDiscoverRepository({
  required DiscoverHttp http,
  required DiscoverCacheStore cache,
  required DiscoverDownloader downloader,
  required DiscoverLibrarySource library,
  required String musicRoot,
  DiscoverAfterDownload? afterDownload,
  String? jamendoClientId,
}) {
  final fetcher = DiscoverFetcher(http: http, cache: cache);
  return DefaultDiscoverRepository(
    fetcher: fetcher,
    musicBrainz: MusicBrainzClient(fetcher),
    listenBrainz: ListenBrainzClient(fetcher),
    jamendo: JamendoClient(fetcher, clientId: jamendoClientId),
    archive: ArchiveClient(fetcher),
    library: library,
    downloader: downloader,
    musicRoot: musicRoot,
    afterDownload: afterDownload,
  );
}
