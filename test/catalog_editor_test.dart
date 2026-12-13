import 'package:epp/data/catalog/catalog_editor.dart';
import 'package:epp/data/catalog/device_catalog.dart';
import 'package:epp/data/catalog/podcast_catalog.dart';
import 'package:epp/data/download/episode_downloader.dart';
import 'package:epp/data/playback/local_episode_store.dart';
import 'package:epp/data/playback/playback_controller.dart';
import 'package:epp/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Seed implements PodcastCatalog {
  @override
  Future<List<Podcast>> load() async => const [
        Podcast(id: 'a', title: 'Alpha', feedUrl: 'https://a/f'),
        Podcast(id: 'b', title: 'Beta', feedUrl: 'https://b/f'),
      ];
}

Episode _ep(String guid, String feed) => Episode(
      guid: guid,
      feedUrl: feed,
      title: guid,
      audioUrl: 'https://x/$guid.mp3',
    );

void main() {
  late DeviceCatalog catalog;
  late InMemoryLocalEpisodeStore store;
  late FakeEpisodeDownloader downloader;
  late FakePlaybackController playback;
  late CatalogEditor editor;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    catalog = DeviceCatalog(seed: _Seed());
    store = InMemoryLocalEpisodeStore();
    downloader = FakeEpisodeDownloader(store: store);
    playback = FakePlaybackController();
    editor = CatalogEditor(
      catalog: catalog,
      store: store,
      downloader: downloader,
      playback: playback,
    );
    await downloader.enqueue(_ep('a1', 'https://a/f'));
    await downloader.enqueue(_ep('b1', 'https://b/f'));
    // Progress-only row, never downloaded.
    await store.write(const LocalEpisode(
      guid: 'a2',
      feedUrl: 'https://a/f',
      position: Duration(minutes: 3),
    ));
  });

  test('removing a Podcast deletes its downloads and progress only', () async {
    await editor.removePodcast(
        const Podcast(id: 'a', title: 'Alpha', feedUrl: 'https://a/f'));

    expect((await catalog.load()).map((p) => p.id), ['b']);
    expect(await store.read('a1'), isNull);
    expect(await store.read('a2'), isNull);
    expect(await store.read('b1'), isNotNull);
  });

  test('removing a Podcast stops its playing episode', () async {
    await playback.play(_ep('a1', 'https://a/f'));
    await editor.removePodcast(
        const Podcast(id: 'a', title: 'Alpha', feedUrl: 'https://a/f'));
    expect(playback.current.episode, isNull);
  });

  test('removing a different Podcast leaves playback alone', () async {
    await playback.play(_ep('b1', 'https://b/f'));
    await editor.removePodcast(
        const Podcast(id: 'a', title: 'Alpha', feedUrl: 'https://a/f'));
    expect(playback.current.episode?.guid, 'b1');
  });

  test('the last Podcast can be removed, leaving an empty Catalog', () async {
    await editor.removePodcast(
        const Podcast(id: 'a', title: 'Alpha', feedUrl: 'https://a/f'));
    await editor.removePodcast(
        const Podcast(id: 'b', title: 'Beta', feedUrl: 'https://b/f'));
    expect(await catalog.load(), isEmpty);
  });

  test('replaceCatalog purges only Podcasts that disappear', () async {
    await editor.replaceCatalog(const [
      Podcast(id: 'b', title: 'Beta', feedUrl: 'https://b/f'),
      Podcast(id: 'c', title: 'Gamma', feedUrl: 'https://c/f'),
    ]);
    expect(await store.read('a1'), isNull);
    expect(await store.read('b1'), isNotNull);
    expect((await catalog.load()).map((p) => p.id), ['b', 'c']);
  });
}
