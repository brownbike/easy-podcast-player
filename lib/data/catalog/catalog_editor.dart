import '../../domain/models.dart';
import '../download/episode_downloader.dart';
import '../playback/local_episode_store.dart';
import '../playback/playback_controller.dart';
import 'catalog_ids.dart';
import 'feed_url.dart';
import 'podcast_catalog.dart';

/// Changes to the Catalog that also have to clean up after themselves.
///
/// Removals write the new Catalog first and purge afterwards. If the write
/// fails nothing is lost; if a purge fails, orphaned downloads remain and
/// can still be deleted from the Downloads screen.
class CatalogEditor {
  CatalogEditor({
    required this.catalog,
    required this.store,
    required this.downloader,
    required this.playback,
  });

  final EditablePodcastCatalog catalog;
  final LocalEpisodeStore store;
  final EpisodeDownloader downloader;
  final PlaybackController playback;

  /// Adds [podcast], giving it an id that is unique in the Catalog.
  /// Throws [DuplicatePodcastException] if its feed is already listed.
  Future<void> addPodcast(Podcast podcast) async {
    final existing = await catalog.load();
    await catalog.add(Podcast(
      id: uniqueId(podcast.id, existing.map((p) => p.id).toSet()),
      title: podcast.title,
      feedUrl: podcast.feedUrl,
      artworkUrl: podcast.artworkUrl,
    ));
  }

  /// Removes [podcast] from the Catalog, stops playback if one of its
  /// episodes is playing, and deletes its downloads and saved progress.
  Future<void> removePodcast(Podcast podcast) async {
    await catalog.remove(podcast.id);
    await _purge(podcast.feedUrl);
  }

  /// Replaces the Catalog, then purges every Podcast that is no longer in it.
  Future<void> replaceCatalog(List<Podcast> next) async {
    final kept = next.map((p) => normalizeFeedUrl(p.feedUrl)).toSet();
    final removed = [
      for (final old in await catalog.load())
        if (!kept.contains(normalizeFeedUrl(old.feedUrl))) old.feedUrl,
    ];
    await catalog.replaceAll(next);
    for (final feedUrl in removed) {
      await _purge(feedUrl);
    }
  }

  Future<void> _purge(String feedUrl) async {
    if (playback.current.episode?.feedUrl == feedUrl) {
      await playback.stop();
    }
    for (final entry in await store.readAll()) {
      if (entry.feedUrl != feedUrl) continue;
      // Removes the file first, then the store row (progress included).
      await downloader.deleteDownload(entry.guid);
    }
  }
}
