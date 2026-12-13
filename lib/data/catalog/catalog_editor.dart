import '../../domain/models.dart';
import '../download/episode_downloader.dart';
import '../playback/local_episode_store.dart';
import '../playback/playback_controller.dart';
import 'podcast_catalog.dart';

/// Changes to the Catalog that also have to clean up after themselves.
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

  /// Removes [podcast] from the Catalog, stops playback if one of its
  /// episodes is playing, and deletes its downloads and saved progress.
  Future<void> removePodcast(Podcast podcast) async {
    await _purge(podcast.feedUrl);
    await catalog.remove(podcast.id);
  }

  /// Replaces the Catalog, purging every Podcast that is no longer in it.
  Future<void> replaceCatalog(List<Podcast> next) async {
    final nextFeeds = next.map((p) => p.feedUrl).toSet();
    for (final old in await catalog.load()) {
      if (!nextFeeds.contains(old.feedUrl)) await _purge(old.feedUrl);
    }
    await catalog.replaceAll(next);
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
