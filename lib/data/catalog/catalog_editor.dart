import '../../domain/models.dart';
import '../download/episode_downloader.dart';
import '../playback/local_episode_store.dart';
import '../playback/playback_controller.dart';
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

  /// Adds [podcast]; the Catalog gives it an id that is unique in it.
  /// Throws [DuplicatePodcastException] if its feed is already listed.
  Future<void> addPodcast(Podcast podcast) async {
    await catalog.add(podcast);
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
    await catalog.replaceAll(next);
    // Purge by what is stored on the device, not by the old Catalog: that
    // still works when the old Catalog was unreadable, and it also cleans up
    // anything an earlier failed purge left behind.
    final playingFeed = playback.current.episode?.feedUrl;
    final orphans = <String>{
      for (final e in await store.readAll()) ?e.feedUrl,
      ?playingFeed,
    }..removeWhere((feed) => kept.contains(normalizeFeedUrl(feed)));
    // Purge every feed even if one fails, then report the first failure.
    Object? failure;
    StackTrace? trace;
    for (final feedUrl in orphans) {
      try {
        await _purge(feedUrl);
      } catch (e, st) {
        failure ??= e;
        trace ??= st;
      }
    }
    if (failure != null) Error.throwWithStackTrace(failure, trace!);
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
