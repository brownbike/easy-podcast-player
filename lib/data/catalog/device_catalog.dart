import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models.dart';
import 'podcast_catalog.dart';

/// The Catalog stored on the device. On first launch it is copied from the
/// [seed]; after that the device copy is the only source of truth.
class DeviceCatalog implements EditablePodcastCatalog {
  DeviceCatalog({required this.seed, Future<SharedPreferences>? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance();

  static const _key = 'catalog';

  final PodcastCatalog seed;
  final Future<SharedPreferences> _prefs;

  @override
  Future<List<Podcast>> load() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_key);
    if (raw == null) {
      final seeded = await seed.load();
      await _save(seeded);
      return seeded;
    }
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      throw const FormatException('stored catalog must be a JSON array');
    }
    return decoded
        .cast<Map<String, dynamic>>()
        .map(Podcast.fromJson)
        .toList(growable: false);
  }

  @override
  Future<void> add(Podcast podcast) async {
    final current = await load();
    if (current.any((p) => p.feedUrl == podcast.feedUrl)) {
      throw DuplicatePodcastException(podcast.feedUrl);
    }
    await _save([...current, podcast]);
  }

  @override
  Future<void> remove(String id) async {
    final current = await load();
    await _save(current.where((p) => p.id != id).toList());
  }

  @override
  Future<void> replaceAll(List<Podcast> podcasts) => _save(podcasts);

  Future<void> _save(List<Podcast> podcasts) async {
    await (await _prefs).setString(
      _key,
      jsonEncode(podcasts.map((p) => p.toJson()).toList()),
    );
  }
}
