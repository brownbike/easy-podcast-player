import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalog/bundled_catalog.dart';
import '../../data/catalog/device_catalog.dart';
import '../../data/catalog/podcast_catalog.dart';
import '../../domain/models.dart';

final editableCatalogProvider = Provider<EditablePodcastCatalog>((ref) {
  return DeviceCatalog(seed: BundledCatalog());
});

final podcastCatalogProvider = Provider<PodcastCatalog>((ref) {
  return ref.watch(editableCatalogProvider);
});

final catalogProvider = FutureProvider<List<Podcast>>((ref) {
  return ref.watch(podcastCatalogProvider).load();
});
