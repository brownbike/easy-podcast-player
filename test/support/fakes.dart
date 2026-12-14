import 'package:epp/data/catalog/podcast_catalog.dart';
import 'package:epp/data/download/episode_downloader.dart';
import 'package:epp/data/playback/local_episode_store.dart';
import 'package:epp/data/playback/playback_controller.dart';
import 'package:epp/ui/downloads/downloads_providers.dart';
import 'package:epp/ui/home/home_providers.dart';
import 'package:epp/ui/player/playback_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:epp/data/parent/pin_service.dart';
import 'package:epp/domain/models.dart';

/// A seed with two Podcasts, `a` (Alpha) and `b` (Beta).
class TwoPodcastSeed implements PodcastCatalog {
  @override
  Future<List<Podcast>> load() async => const [
        Podcast(id: 'a', title: 'Alpha', feedUrl: 'https://a/f'),
        Podcast(id: 'b', title: 'Beta', feedUrl: 'https://b/f'),
      ];
}

/// A seed with no Podcasts.
class EmptySeed implements PodcastCatalog {
  @override
  Future<List<Podcast>> load() async => const [];
}

class InMemorySecretStore implements SecretStore {
  final map = <String, String>{};

  /// Makes every write throw, like a full disk or a broken Keystore.
  bool failWrites = false;
  @override
  Future<String?> read(String key) async => map[key];
  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('write failed');
    map[key] = value;
  }
  @override
  Future<void> delete(String key) async => map.remove(key);
}

/// A secret store whose every call fails, like secure storage after a
/// backup restore (the Keystore key is gone).
class BrokenSecretStore implements SecretStore {
  @override
  Future<String?> read(String key) async => throw StateError('keystore');
  @override
  Future<void> write(String key, String value) async => throw StateError('keystore');
  @override
  Future<void> delete(String key) async => throw StateError('keystore');
}

/// Everything the Parent section reads, backed by fakes.
List<Override> parentOverrides(
  EditablePodcastCatalog catalog, {
  InMemoryLocalEpisodeStore? store,
}) {
  final episodes = store ?? InMemoryLocalEpisodeStore();
  return [
    editableCatalogProvider.overrideWithValue(catalog),
    localEpisodeStoreProvider.overrideWithValue(episodes),
    episodeDownloaderProvider
        .overrideWithValue(FakeEpisodeDownloader(store: episodes)),
    playbackControllerProvider.overrideWithValue(FakePlaybackController()),
  ];
}
