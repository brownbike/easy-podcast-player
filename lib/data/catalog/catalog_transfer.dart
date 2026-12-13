import 'dart:convert';

import '../../domain/models.dart';

class CatalogImportException implements Exception {
  const CatalogImportException(this.message);
  final String message;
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
  /// list, missing fields, non-http(s) feeds, or duplicate ids or feeds.
  static List<Podcast> decode(String source) {
    final Object? json;
    try {
      json = jsonDecode(source);
    } on FormatException {
      throw const CatalogImportException('That file is not valid JSON.');
    }
    if (json is! List) {
      throw const CatalogImportException('The file must contain a list of podcasts.');
    }
    if (json.isEmpty) {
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
      final uri = feed is String ? Uri.tryParse(feed) : null;
      if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https') || uri.host.isEmpty) {
        throw CatalogImportException('$where has no valid feed address.');
      }
      if (art != null && art is! String) {
        throw CatalogImportException('$where has an invalid artwork address.');
      }
      if (!ids.add(id)) throw CatalogImportException('Duplicate id "$id".');
      if (!feeds.add(feed as String)) {
        throw CatalogImportException('Duplicate feed address for "$title".');
      }
      podcasts.add(Podcast(id: id, title: title, feedUrl: feed, artworkUrl: art as String?));
    }
    return podcasts;
  }
}
