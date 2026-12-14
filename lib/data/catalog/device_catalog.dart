import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models.dart';
import 'catalog_ids.dart';
import 'catalog_transfer.dart';
import 'feed_url.dart';
import 'podcast_catalog.dart';

/// The Catalog stored on the device. On first launch it is copied from the
/// [seed]; after that the device copy is the only source of truth.
class DeviceCatalog implements EditablePodcastCatalog {
  DeviceCatalog({required this.seed, Future<SharedPreferences>? prefs})
      : _prefs = prefs ?? SharedPreferences.getInstance();

  static const _key = 'catalog';

  final PodcastCatalog seed;
  final Future<SharedPreferences> _prefs;

  /// Tail of the queue of writes, so two quick edits cannot overwrite each
  /// other's read-modify-write.
  Future<void> _writes = Future.value();

  /// Reading seeds the store on first use, so a read can write. It happens
  /// once: afterwards the stored copy always exists, even when empty.
  @override
  Future<List<Podcast>> load() async {
    final raw = (await _prefs).getString(_key);
    if (raw == null) return _serialized(_seedIfMissing);
    return CatalogTransfer.decode(raw, allowEmpty: true);
  }

  @override
  Future<void> add(Podcast podcast) => _serialized(() async {
        final current = await _seedIfMissing();
        final key = normalizeFeedUrl(podcast.feedUrl);
        if (current.any((p) => normalizeFeedUrl(p.feedUrl) == key)) {
          throw DuplicatePodcastException(podcast.feedUrl);
        }
        final id = uniqueId(podcast.id, current.map((p) => p.id).toSet());
        await _save([
          ...current,
          Podcast(
            id: id,
            title: podcast.title,
            feedUrl: podcast.feedUrl,
            artworkUrl: podcast.artworkUrl,
          ),
        ]);
      });

  @override
  Future<void> remove(String id) => _serialized(() async {
        final current = await _seedIfMissing();
        await _save(current.where((p) => p.id != id).toList());
      });

  @override
  Future<void> replaceAll(List<Podcast> podcasts) =>
      _serialized(() => _save(podcasts));

  Future<List<Podcast>> _seedIfMissing() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_key);
    if (raw != null) return CatalogTransfer.decode(raw, allowEmpty: true);
    final seeded = await seed.load();
    await _save(seeded);
    return seeded;
  }

  Future<void> _save(List<Podcast> podcasts) async {
    await (await _prefs).setString(_key, CatalogTransfer.encode(podcasts));
  }

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _writes.then((_) => action());
    _writes = result.then<void>((_) {}, onError: (_) {});
    return result;
  }
}
