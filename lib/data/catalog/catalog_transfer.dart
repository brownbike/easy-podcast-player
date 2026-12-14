import 'dart:convert';

import '../../domain/models.dart';
import 'feed_url.dart';

/// A catalog file that cannot be used. A [FormatException] so callers that
/// only care that the data is malformed can catch that.
class CatalogImportException implements FormatException {
  const CatalogImportException(this.message);
  @override
  final String message;
  @override
  String? get source => null;
  @override
  int? get offset => null;
  @override
  String toString() => message;
}

/// Reads and writes the Catalog as `catalog.json`, the same format as the
/// bundled Seed (`assets/catalog.json`).
class CatalogTransfer {
  const CatalogTransfer._();

  static String encode(List<Podcast> podcasts) =>
      '${const JsonEncoder.withIndent('  ').convert(podcasts.map((p) => p.toJson()).toList())}\n';

  /// Parses and validates [source]. Throws [CatalogImportException] for
  /// anything that should not replace the Catalog: malformed JSON, an empty
  /// list (unless [allowEmpty]), missing fields, non-https feeds, or
  /// duplicate ids or feeds.
  ///
  /// [allowEmpty] is for reading the stored Catalog, which may legitimately
  /// be empty; an imported file never is.
  static List<Podcast> decode(String source, {bool allowEmpty = false}) {
    final Object? json;
    try {
      json = jsonDecode(source);
    } on FormatException {
      throw const CatalogImportException('That file is not valid JSON.');
    }
    if (json is! List) {
      throw const CatalogImportException('The file must contain a list of podcasts.');
    }
    if (json.isEmpty && !allowEmpty) {
      throw const CatalogImportException('The file has no podcasts, so it was not imported.');
    }

    final podcasts = <Podcast>[];
    final ids = <String>{};
    final feeds = <String>{};
    for (var i = 0; i < json.length; i++) {
      final item = json[i];
      final where = 'Podcast ${i + 1}';
      if (item is! Map) throw CatalogImportException('$where is not an object.');
      final id = item['id'];
      final title = item['title'];
      final feed = item['feedUrl'];
      final art = item['artworkUrl'];
      if (id is! String || id.trim().isEmpty) {
        throw CatalogImportException('$where has no id.');
      }
      if (title is! String || title.trim().isEmpty) {
        throw CatalogImportException('$where has no title.');
      }
      if (feed is! String || !isFeedUrl(feed)) {
        throw CatalogImportException('$where has no valid https feed address.');
      }
      if (art != null && art is! String) {
        throw CatalogImportException('$where has an invalid artwork address.');
      }
      if (!ids.add(id)) throw CatalogImportException('Duplicate id "$id".');
      if (!feeds.add(normalizeFeedUrl(feed))) {
        throw CatalogImportException('Duplicate feed address for "$title".');
      }
      podcasts.add(Podcast(id: id, title: title, feedUrl: feed, artworkUrl: art as String?));
    }
    return podcasts;
  }
}
