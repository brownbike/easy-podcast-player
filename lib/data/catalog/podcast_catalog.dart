import '../../domain/models.dart';

abstract class PodcastCatalog {
  Future<List<Podcast>> load();
}

/// A [PodcastCatalog] the Parent can change.
abstract class EditablePodcastCatalog extends PodcastCatalog {
  /// Adds [podcast]. Throws [DuplicatePodcastException] if its feed is
  /// already in the Catalog.
  Future<void> add(Podcast podcast);

  Future<void> remove(String id);

  /// Replaces the whole Catalog.
  Future<void> replaceAll(List<Podcast> podcasts);
}

class DuplicatePodcastException implements Exception {
  const DuplicatePodcastException(this.feedUrl);
  final String feedUrl;

  @override
  String toString() => 'Podcast already in catalog: $feedUrl';
}
