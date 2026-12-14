import 'package:epp/data/catalog/device_catalog.dart';
import 'package:epp/data/download/episode_downloader.dart';
import 'package:epp/data/playback/local_episode_store.dart';
import 'package:epp/data/playback/playback_controller.dart';
import 'package:epp/ui/downloads/downloads_providers.dart';
import 'package:epp/ui/home/home_providers.dart';
import 'package:epp/ui/parent/parent_screen.dart';
import 'package:epp/ui/player/playback_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/fakes.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Parent removes a Podcast after confirming', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = InMemoryLocalEpisodeStore();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        editableCatalogProvider.overrideWithValue(DeviceCatalog(seed: TwoPodcastSeed())),
        localEpisodeStoreProvider.overrideWithValue(store),
        episodeDownloaderProvider
            .overrideWithValue(FakeEpisodeDownloader(store: store)),
        playbackControllerProvider.overrideWithValue(FakePlaybackController()),
      ],
      child: const MaterialApp(home: ParentScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove Alpha'));
    await tester.pumpAndSettle();
    expect(find.text('Remove Alpha?'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();

    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Beta'), findsOneWidget);
  });

  testWidgets('Cancel keeps the Podcast', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = InMemoryLocalEpisodeStore();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        editableCatalogProvider.overrideWithValue(DeviceCatalog(seed: TwoPodcastSeed())),
        localEpisodeStoreProvider.overrideWithValue(store),
        episodeDownloaderProvider
            .overrideWithValue(FakeEpisodeDownloader(store: store)),
        playbackControllerProvider.overrideWithValue(FakePlaybackController()),
      ],
      child: const MaterialApp(home: ParentScreen()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove Alpha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);
  });
}
