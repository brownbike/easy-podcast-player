import 'package:epp/data/catalog/device_catalog.dart';
import 'package:epp/data/catalog/podcast_catalog.dart';
import 'package:epp/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Seed implements PodcastCatalog {
  int loads = 0;
  @override
  Future<List<Podcast>> load() async {
    loads++;
    return const [Podcast(id: 'a', title: 'Alpha', feedUrl: 'https://a/f')];
  }
}

void main() {
  late _Seed seed;
  late DeviceCatalog catalog;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    seed = _Seed();
    catalog = DeviceCatalog(seed: seed);
  });

  test('first load copies the seed', () async {
    final podcasts = await catalog.load();
    expect(podcasts.map((p) => p.id), ['a']);
  });

  test('seed is read only once, device copy wins afterwards', () async {
    await catalog.load();
    await catalog.remove('a');
    expect(await catalog.load(), isEmpty);
    expect(seed.loads, 1);
  });

  test('add persists across instances', () async {
    await catalog.add(
      const Podcast(id: 'b', title: 'Beta', feedUrl: 'https://b/f'),
    );
    final again = DeviceCatalog(seed: _Seed());
    expect((await again.load()).map((p) => p.id), ['a', 'b']);
  });

  test('add rejects a duplicate feed', () async {
    expect(
      catalog.add(const Podcast(id: 'x', title: 'X', feedUrl: 'https://a/f')),
      throwsA(isA<DuplicatePodcastException>()),
    );
  });

  test('replaceAll replaces everything', () async {
    await catalog.replaceAll(const [
      Podcast(
        id: 'z',
        title: 'Zed',
        feedUrl: 'https://z/f',
        artworkUrl: 'https://z/i',
      ),
    ]);
    final podcasts = await catalog.load();
    expect(podcasts.single.artworkUrl, 'https://z/i');
  });

  test('a feed differing only by host case or trailing slash is a duplicate',
      () async {
    expect(
      catalog.add(const Podcast(id: 'x', title: 'X', feedUrl: 'https://A/f/')),
      throwsA(isA<DuplicatePodcastException>()),
    );
  });

  test('quick successive adds are all kept', () async {
    await Future.wait([
      catalog.add(const Podcast(id: 'b', title: 'B', feedUrl: 'https://b/f')),
      catalog.add(const Podcast(id: 'c', title: 'C', feedUrl: 'https://c/f')),
      catalog.add(const Podcast(id: 'd', title: 'D', feedUrl: 'https://d/f')),
    ]);
    expect((await catalog.load()).map((p) => p.id), ['a', 'b', 'c', 'd']);
  });

  test('an emptied Catalog stays empty and is not re-seeded', () async {
    await catalog.replaceAll(const []);
    expect(await catalog.load(), isEmpty);
    expect(seed.loads, 0);
  });

  test('corrupt stored data is reported, not half-read', () async {
    SharedPreferences.setMockInitialValues({'catalog': '[{"id":"a"}]'});
    expect(DeviceCatalog(seed: _Seed()).load(),
        throwsA(isA<FormatException>()));
  });

  test('two quick adds with the same id both get a unique id', () async {
    await Future.wait([
      catalog.add(const Podcast(id: 'x', title: 'X', feedUrl: 'https://x/1')),
      catalog.add(const Podcast(id: 'x', title: 'X', feedUrl: 'https://x/2')),
    ]);
    final ids = (await catalog.load()).map((p) => p.id).toList();
    expect(ids.toSet().length, ids.length);
    expect(ids, containsAll(['x', 'x-2']));
  });

  test('two loads on an empty store seed exactly once', () async {
    await Future.wait([catalog.load(), catalog.load()]);
    expect(seed.loads, 1);
  });
}
