import 'package:http/http.dart' as http;

import '../../domain/models.dart';
import '../feed/rss_parser.dart';

class FeedPreviewException implements Exception {
  const FeedPreviewException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Turns a feed URL into a [Podcast] the Parent can approve. The title and
/// artwork come from the feed itself, never from the Parent.
class FeedPreviewer {
  FeedPreviewer({http.Client? client, RssParser? parser})
      : _http = client ?? http.Client(),
        _parser = parser ?? const RssParser();

  final http.Client _http;
  final RssParser _parser;

  /// [existing] is the current Catalog, used to reject duplicate feeds and to
  /// keep the generated id unique.
  Future<Podcast> preview(String input, {required List<Podcast> existing}) async {
    final url = input.trim();
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https') || uri.host.isEmpty) {
      throw const FeedPreviewException('Enter a full feed address starting with http:// or https://');
    }
    if (existing.any((p) => p.feedUrl == url)) {
      throw const FeedPreviewException('That podcast is already in the catalog.');
    }

    final http.Response resp;
    try {
      resp = await _http.get(uri, headers: {
        'Accept': 'application/rss+xml, application/xml;q=0.9, */*;q=0.5',
      });
    } catch (_) {
      throw const FeedPreviewException('Could not reach that address.');
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw FeedPreviewException('The feed returned HTTP ${resp.statusCode}.');
    }

    final ChannelInfo info;
    try {
      info = _parser.parseChannel(resp.body);
    } on RssParseException {
      throw const FeedPreviewException('That address is not a podcast feed.');
    }
    return Podcast(
      id: uniqueId(info.title, existing.map((p) => p.id).toSet()),
      title: info.title,
      feedUrl: url,
      artworkUrl: info.imageUrl,
    );
  }

  static String slugify(String title) {
    final slug = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return slug.isEmpty ? 'podcast' : slug;
  }

  static String uniqueId(String title, Set<String> taken) {
    final base = slugify(title);
    var id = base;
    for (var n = 2; taken.contains(id); n++) {
      id = '$base-$n';
    }
    return id;
  }
}
