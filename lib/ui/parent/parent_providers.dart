import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalog/catalog_editor.dart';
import '../../data/catalog/catalog_files.dart';
import '../../data/catalog/feed_previewer.dart';
import '../../data/catalog/itunes_search.dart';
import '../../data/parent/pin_service.dart';
import '../downloads/downloads_providers.dart';
import '../home/home_providers.dart';
import '../player/playback_providers.dart';

/// Throws unless overridden, like the other injected services.
final pinServiceProvider = Provider<PinService>((ref) {
  throw UnimplementedError('pinServiceProvider must be overridden');
});

/// The editable Catalog. [podcastCatalogProvider] reads from it, so readers
/// of the Catalog never need to know it can be edited.
final catalogEditorProvider = Provider<CatalogEditor>((ref) {
  return CatalogEditor(
    catalog: ref.watch(editableCatalogProvider),
    store: ref.watch(localEpisodeStoreProvider),
    downloader: ref.watch(episodeDownloaderProvider),
    playback: ref.watch(playbackControllerProvider),
  );
});

final feedPreviewerProvider = Provider<FeedPreviewer>((ref) => FeedPreviewer());

final itunesSearchProvider = Provider<ItunesSearch>((ref) => ItunesSearch());

final catalogFilesProvider = Provider<CatalogFiles>((ref) => PlatformCatalogFiles());
