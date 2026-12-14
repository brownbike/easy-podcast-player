import 'package:epp/data/catalog/catalog_files.dart';
import 'package:epp/data/catalog/catalog_transfer.dart';
import 'package:epp/data/catalog/device_catalog.dart';
import 'package:epp/data/download/episode_downloader.dart';
import 'package:epp/data/playback/local_episode_store.dart';
import 'package:epp/data/playback/playback_controller.dart';
import 'package:epp/domain/models.dart';
import 'package:epp/ui/downloads/downloads_providers.dart';
import 'package:epp/ui/home/home_providers.dart';
import 'package:epp/ui/parent/parent_providers.dart';
import 'package:epp/ui/parent/parent_screen.dart';
import 'package:epp/ui/player/playback_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/fakes.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFiles implements CatalogFiles {
  _FakeFiles(this.toPick);
  String? toPick;
  String? exported;
  Object? exportError;
  Object? pickError;
  @override
  Future<void> export(String json) async {
    if (exportError != null) throw exportError!;
    exported = json;
  }

  @override
  Future<String?> pick() async {
    if (pickError != null) throw pickError!;
    return toPick;
  }
}

Future<(DeviceCatalog, InMemoryLocalEpisodeStore)> _pump(
    WidgetTester tester, _FakeFiles files) async {
  SharedPreferences.setMockInitialValues({});
  final catalog = DeviceCatalog(seed: TwoPodcastSeed());
  final store = InMemoryLocalEpisodeStore();
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      editableCatalogProvider.overrideWithValue(catalog),
      localEpisodeStoreProvider.overrideWithValue(store),
      episodeDownloaderProvider
          .overrideWithValue(FakeEpisodeDownloader(store: store)),
      playbackControllerProvider.overrideWithValue(FakePlaybackController()),
      catalogFilesProvider.overrideWithValue(files),
    ],
    child: const MaterialApp(home: ParentScreen()),
  ));
  await tester.pumpAndSettle();
  return (catalog, store);
}

void main() {
  testWidgets('Export shares the Catalog as catalog.json', (tester) async {
    final files = _FakeFiles(null);
    await _pump(tester, files);
    await tester.tap(find.text('Export catalog'));
    await tester.pumpAndSettle();
    expect(files.exported, contains('"feedUrl": "https://a/f"'));
  });

  testWidgets('Import confirms, then replaces and purges removed podcasts',
      (tester) async {
    final files = _FakeFiles(
        '[{"id":"c","title":"Gamma","feedUrl":"https://c/f"}]');
    final (catalog, store) = await _pump(tester, files);
    await store.write(const LocalEpisode(guid: 'a1', feedUrl: 'https://a/f'));

    await tester.tap(find.text('Import catalog'));
    await tester.pumpAndSettle();
    expect(find.textContaining('replaces 2 podcasts with 1'), findsOneWidget);
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();

    expect((await catalog.load()).map((p) => p.id), ['c']);
    expect(await store.read('a1'), isNull);
  });

  testWidgets('Import can repair a stored Catalog that no longer reads',
      (tester) async {
    final files = _FakeFiles(
        '[{"id":"c","title":"Gamma","feedUrl":"https://c/f"}]');
    final (catalog, _) = await _pump(tester, files);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'catalog', '[{"id":"a","title":"Alpha","feedUrl":"http://a/f"}]');
    ProviderScope.containerOf(tester.element(find.byType(ParentScreen)))
        .invalidate(catalogProvider);
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't load the catalog"), findsOneWidget);

    await tester.tap(find.text('Import catalog'));
    await tester.pumpAndSettle();
    expect(find.textContaining('replaces the unreadable catalog with 1 podcast.'),
        findsOneWidget);
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();

    expect((await catalog.load()).map((p) => p.id), ['c']);
    expect(find.text('Gamma'), findsOneWidget);
  });

  testWidgets('Cancelling the confirmation leaves the Catalog alone',
      (tester) async {
    final files = _FakeFiles('[{"id":"c","title":"G","feedUrl":"https://c/f"}]');
    final (catalog, _) = await _pump(tester, files);
    await tester.tap(find.text('Import catalog'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect((await catalog.load()).map((p) => p.id), ['a', 'b']);
  });

  testWidgets('A bad or empty file is rejected and nothing changes',
      (tester) async {
    for (final bad in ['[]', 'garbage']) {
      final files = _FakeFiles(bad);
      final (catalog, _) = await _pump(tester, files);
      await tester.tap(find.text('Import catalog'));
      await tester.pumpAndSettle();
      expect(find.text('Replace the catalog?'), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect((await catalog.load()).map((p) => p.id), ['a', 'b']);
    }
  });

  testWidgets('a failing export is reported', (tester) async {
    final files = _FakeFiles(null)..exportError = StateError('no share sheet');
    await _pump(tester, files);
    await tester.tap(find.text('Export catalog'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't export the catalog."), findsOneWidget);
  });

  testWidgets('a file the picker rejects is explained', (tester) async {
    final files = _FakeFiles(null)
      ..pickError = const CatalogImportException('That file is too large to be a catalog.');
    final (catalog, _) = await _pump(tester, files);
    await tester.tap(find.text('Import catalog'));
    await tester.pumpAndSettle();
    expect(find.text('That file is too large to be a catalog.'), findsOneWidget);
    expect((await catalog.load()).map((p) => p.id), ['a', 'b']);
  });

  testWidgets('a picker that fails unexpectedly is reported', (tester) async {
    final files = _FakeFiles(null)..pickError = StateError('picker crashed');
    await _pump(tester, files);
    await tester.tap(find.text('Import catalog'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't read that file."), findsOneWidget);
  });

  testWidgets('each Podcast shows its feed host', (tester) async {
    await _pump(tester, _FakeFiles(null));
    // Titles are Alpha and Beta, so a match here is the host line.
    expect(find.text('a'), findsOneWidget);
    expect(find.text('b'), findsOneWidget);
    expect(find.text('Alpha'), findsOneWidget);
  });
}
