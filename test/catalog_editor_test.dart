import 'package:epp/data/catalog/catalog_editor.dart';
import 'package:epp/data/catalog/device_catalog.dart';
import 'package:epp/data/catalog/podcast_catalog.dart';
import 'package:epp/data/download/episode_downloader.dart';
import 'package:epp/data/playback/local_episode_store.dart';
import 'package:epp/data/playback/playback_controller.dart';
import 'package:epp/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/fakes.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    catalog = DeviceCatalog(seed: TwoPodcastSeed());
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

  test('addPodcast gives the Podcast an id that is not taken', () async {
    await editor.addPodcast(
        const Podcast(id: 'alpha', title: 'Alpha', feedUrl: 'https://new/f'));
    await editor.addPodcast(
        const Podcast(id: 'a', title: 'A again', feedUrl: 'https://new2/f'));
    final ids = (await catalog.load()).map((p) => p.id).toList();
    expect(ids, ['a', 'b', 'alpha', 'a-2']);
  });

  test('addPodcast rejects a feed that is already listed', () async {
    expect(
      editor.addPodcast(
          const Podcast(id: 'x', title: 'X', feedUrl: 'https://a/f')),
      throwsA(isA<DuplicatePodcastException>()),
    );
  });

  test('if writing the Catalog fails, downloads and progress are kept',
      () async {
    final failing = CatalogEditor(
      catalog: _FailingCatalog(catalog),
      store: store,
      downloader: downloader,
      playback: playback,
    );
    await expectLater(
      failing.removePodcast(
          const Podcast(id: 'a', title: 'Alpha', feedUrl: 'https://a/f')),
      throwsStateError,
    );
    await expectLater(
      failing.replaceCatalog(const [
        Podcast(id: 'b', title: 'Beta', feedUrl: 'https://b/f'),
      ]),
      throwsStateError,
    );
    expect(await store.read('a1'), isNotNull);
    expect(await store.read('a2'), isNotNull);
    expect((await catalog.load()).map((p) => p.id), ['a', 'b']);
  });

  test('replaceCatalog repairs a stored Catalog that no longer reads',
      () async {
    SharedPreferences.setMockInitialValues({
      'catalog': '[{"id":"a","title":"Alpha","feedUrl":"http://a/f"}]',
    });
    final broken = DeviceCatalog(seed: TwoPodcastSeed());
    final fixer = CatalogEditor(
      catalog: broken,
      store: store,
      downloader: downloader,
      playback: playback,
    );
    await expectLater(broken.load(), throwsA(isA<FormatException>()));
    await fixer.replaceCatalog(
        const [Podcast(id: 'b', title: 'Beta', feedUrl: 'https://b/f')]);
    expect((await broken.load()).map((p) => p.id), ['b']);
    // Downloads of Podcasts the Import dropped are gone, even though the
    // old Catalog could not be read.
    expect(await store.read('a1'), isNull);
    expect(await store.read('a2'), isNull);
    expect(await store.read('b1'), isNotNull);
  });

  test('replaceCatalog keeps purging after one feed fails', () async {
    await downloader.enqueue(_ep('c1', 'https://c/f'));
    await catalog.add(
        const Podcast(id: 'c', title: 'Gamma', feedUrl: 'https://c/f'));
    final flaky = CatalogEditor(
      catalog: catalog,
      store: store,
      downloader: _FailingFor(downloader, 'a1'),
      playback: playback,
    );
    await expectLater(
        flaky.replaceCatalog(const []), throwsA(isA<StateError>()));
    expect(await catalog.load(), isEmpty);
    expect(await store.read('b1'), isNull);
    expect(await store.read('c1'), isNull);
  });
}

/// Reads work; every write fails.
class _FailingCatalog implements EditablePodcastCatalog {
  _FailingCatalog(this._inner);
  final EditablePodcastCatalog _inner;

  @override
  Future<List<Podcast>> load() => _inner.load();
  @override
  Future<void> add(Podcast podcast) async => throw StateError('disk full');
  @override
  Future<void> remove(String id) async => throw StateError('disk full');
  @override
  Future<void> replaceAll(List<Podcast> podcasts) async =>
      throw StateError('disk full');
}

/// Delegates to [inner] but fails to delete one episode.
class _FailingFor implements EpisodeDownloader {
  _FailingFor(this.inner, this.guid);
  final FakeEpisodeDownloader inner;
  final String guid;

  @override
  Future<void> deleteDownload(String g) =>
      g == guid ? Future.error(StateError('disk')) : inner.deleteDownload(g);

  @override
  Stream<DownloadStatus> get updates => inner.updates;
  @override
  Future<void> enqueue(Episode episode) => inner.enqueue(episode);
  @override
  Future<void> cancel(String guid) => inner.cancel(guid);
}
