import 'dart:async';

import '../../domain/models.dart';
import 'connectivity_checker.dart';
import 'local_episode_store.dart';
import 'playback_controller.dart';

typedef FeedLoader = Future<List<Episode>> Function(String feedUrl);

/// Listens for episode completion and automatically starts the next episode.
///
/// Priority order:
///   1. WiFi available → next episode in the live feed (may stream).
///   2. No WiFi / offline → next downloaded episode in the same show by
///      publish date.
///   3. Same show exhausted → most recently downloaded episode from any
///      other show.
class AutoadvanceListener {
  AutoadvanceListener({
    required this.playback,
    required this.store,
    required this.loadFeed,
    required this.connectivity,
  });

  final PlaybackController playback;
  final LocalEpisodeStore store;
  final FeedLoader loadFeed;
  final ConnectivityChecker connectivity;

  StreamSubscription<PlaybackSnapshot>? _sub;

  void start() {
    _sub = playback.snapshots.listen((snap) async {
      if (!snap.completed) return;
      final ep = snap.episode;
      if (ep == null) return;
      final next = await _pickNext(ep);
      if (next != null) await playback.play(next);
    });
  }

  Future<Episode?> _pickNext(Episode completed) async {
    if (await connectivity.hasWifi()) {
      try {
        final episodes = await loadFeed(completed.feedUrl);
        final idx = episodes.indexWhere((e) => e.guid == completed.guid);
        if (idx != -1 && idx + 1 < episodes.length) {
          return episodes[idx + 1];
        }
      } catch (_) {
        // Network or parse error — fall through to downloads.
      }
    }

    final all = await store.readAll();

    // Same-show downloaded episodes, sorted newest-first (mirrors feed order).
    final sameShow = all
        .where((e) => e.localPath != null && e.feedUrl == completed.feedUrl)
        .toList()
      ..sort(_byPublishedAtDesc);

    final next = _firstDownloadedAfter(sameShow, completed);
    if (next != null) return next;

    // Other shows: pick the most recently downloaded episode across all shows.
    final others = all
        .where((e) => e.localPath != null && e.feedUrl != completed.feedUrl)
        .toList()
      ..sort(_byDownloadedAtDesc);

    for (final d in others) {
      final ep = d.toEpisode();
      if (ep != null) return ep;
    }

    return null;
  }

  /// Returns the first [LocalEpisode] in [sorted] (newest-first) that was
  /// published before [after].  If [after] has no publish date, falls back to
  /// a guid-based index lookup.
  Episode? _firstDownloadedAfter(
    List<LocalEpisode> sorted,
    Episode after,
  ) {
    final afterPub = after.publishedAt;
    if (afterPub != null) {
      for (final d in sorted) {
        final p = d.publishedAt;
        if (p != null && p.isBefore(afterPub)) return d.toEpisode();
      }
      return null;
    }
    final idx = sorted.indexWhere((e) => e.guid == after.guid);
    if (idx != -1 && idx + 1 < sorted.length) {
      return sorted[idx + 1].toEpisode();
    }
    return null;
  }

  static int _byPublishedAtDesc(LocalEpisode a, LocalEpisode b) {
    final pa = a.publishedAt;
    final pb = b.publishedAt;
    if (pa == null && pb == null) return 0;
    if (pa == null) return 1;
    if (pb == null) return -1;
    return pb.compareTo(pa);
  }

  static int _byDownloadedAtDesc(LocalEpisode a, LocalEpisode b) {
    final da = a.downloadedAt;
    final db = b.downloadedAt;
    if (da == null && db == null) return 0;
    if (da == null) return 1;
    if (db == null) return -1;
    return db.compareTo(da);
  }

  Future<void> dispose() async {
    await _sub?.cancel();
  }
}
