import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/download/episode_downloader.dart';
import 'data/feed/feed_cache.dart';
import 'data/feed/feed_client.dart';
import 'data/feed/feed_repository.dart';
import 'data/playback/audio_service_controller.dart';
import 'data/playback/autodelete_listener.dart';
import 'data/playback/autoadvance_listener.dart';
import 'data/playback/connectivity_checker.dart';
import 'data/playback/local_episode_store.dart';
import 'data/parent/pin_service.dart';
import 'ui/downloads/downloads_providers.dart';
import 'ui/parent/parent_providers.dart';
import 'ui/player/playback_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final store = SharedPrefsLocalEpisodeStore();
  final playback = await AudioServicePlaybackController.init(store: store);
  final downloader = await BackgroundEpisodeDownloader.init(store: store);
  AutodeleteListener(
    playback: playback,
    store: store,
    downloader: downloader,
  ).start();

  final feedRepo = FeedRepository(
    client: FeedClient(),
    cache: FileFeedCache(),
  );
  AutoadvanceListener(
    playback: playback,
    store: store,
    loadFeed: (url) async {
      final result = await feedRepo.refresh(url);
      return result.episodes;
    },
    connectivity: ConnectivityPlusChecker(),
  ).start();

  runApp(
    ProviderScope(
      overrides: [
        pinServiceProvider.overrideWithValue(
          PinService(store: SecureSecretStore()),
        ),
        localEpisodeStoreProvider.overrideWithValue(store),
        playbackControllerProvider.overrideWithValue(playback),
        episodeDownloaderProvider.overrideWithValue(downloader),
      ],
      child: const EppApp(),
    ),
  );
}
