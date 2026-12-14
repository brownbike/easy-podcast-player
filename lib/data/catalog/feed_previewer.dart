import 'dart:async';

import 'package:http/http.dart' as http;

import '../../domain/models.dart';
import '../feed/rss_parser.dart';
import 'catalog_ids.dart';
import 'feed_url.dart';

class FeedPreviewException implements Exception {
  const FeedPreviewException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Turns a feed URL into a [Podcast] the Parent can approve. The title and
/// artwork come from the feed itself, never from the Parent.
class FeedPreviewer {
  FeedPreviewer({
    http.Client? client,
    RssParser? parser,
    this.timeout = const Duration(seconds: 15),
  })  : _http = client ?? http.Client(),
        _parser = parser ?? const RssParser();

  final http.Client _http;
  final RssParser _parser;

  /// How long a feed gets to answer.
  final Duration timeout;

  /// [existing] is the current Catalog, used to reject duplicate feeds and to
  /// keep the generated id unique.
  Future<Podcast> preview(String input, {required List<Podcast> existing}) async {
    final url = input.trim();
    if (!isFeedUrl(url)) {
      throw const FeedPreviewException(
          'Enter a full feed address starting with https://');
    }
    final key = normalizeFeedUrl(url);
    if (existing.any((p) => normalizeFeedUrl(p.feedUrl) == key)) {
      throw const FeedPreviewException('That podcast is already in the catalog.');
    }

    final http.Response resp;
    try {
      resp = await _http.get(Uri.parse(url), headers: {
        'Accept': 'application/rss+xml, application/xml;q=0.9, */*;q=0.5',
      }).timeout(timeout);
    } on TimeoutException {
      throw const FeedPreviewException('The feed took too long to answer.');
    } on http.ClientException {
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
}
