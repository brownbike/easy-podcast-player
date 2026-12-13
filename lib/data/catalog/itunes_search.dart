import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models.dart';
import 'feed_previewer.dart';

class ItunesSearchException implements Exception {
  const ItunesSearchException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Searches the public iTunes Search API (no key) for kid-appropriate
/// podcasts.
///
/// The API's own `explicit` and `genreId` parameters are NOT reliable: an
/// explicit-rated show comes back with `explicit=No`, and `genreId` is
/// ignored. So the filtering here is done on the results. This only narrows
/// the list; the Parent's approval is the real filter.
class ItunesSearch {
  ItunesSearch({
    http.Client? client,
    DateTime Function()? now,
    this.minInterval = const Duration(seconds: 3),
  })  : _http = client ?? http.Client(),
        _now = now ?? DateTime.now;

  /// iTunes genre id for Kids & Family.
  static const kidsAndFamilyGenreId = '1305';

  final http.Client _http;
  final DateTime Function() _now;

  /// The API allows roughly 20 calls a minute, so searches closer together
  /// than this are refused.
  final Duration minInterval;
  DateTime? _lastCall;

  Future<List<Podcast>> search(String term, {List<Podcast> existing = const []}) async {
    final q = term.trim();
    if (q.isEmpty) return const [];

    final last = _lastCall;
    if (last != null && _now().difference(last) < minInterval) {
      throw const ItunesSearchException('Searching too fast. Wait a moment and try again.');
    }
    _lastCall = _now();

    final uri = Uri.https('itunes.apple.com', '/search', {
      'media': 'podcast',
      'entity': 'podcast',
      'term': q,
      'limit': '50',
      'explicit': 'No',
    });
    final http.Response resp;
    try {
      resp = await _http.get(uri);
    } catch (_) {
      throw const ItunesSearchException('Could not reach the search service.');
    }
    if (resp.statusCode != 200) {
      throw ItunesSearchException('Search failed (HTTP ${resp.statusCode}).');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(resp.body);
    } on FormatException {
      throw const ItunesSearchException('Search returned an unreadable answer.');
    }
    final results = decoded is Map ? decoded['results'] : null;
    if (results is! List) {
      throw const ItunesSearchException('Search returned an unreadable answer.');
    }

    final taken = existing.map((p) => p.id).toSet();
    final haveFeeds = existing.map((p) => p.feedUrl).toSet();
    final out = <Podcast>[];
    for (final r in results) {
      if (r is! Map || !_isKidFriendly(r)) continue;
      final feed = r['feedUrl'];
      final title = r['collectionName'];
      if (feed is! String || title is! String || !feed.startsWith('http')) continue;
      if (haveFeeds.contains(feed)) continue;
      final id = FeedPreviewer.uniqueId(title, taken);
      taken.add(id);
      out.add(Podcast(
        id: id,
        title: title,
        feedUrl: feed,
        artworkUrl: (r['artworkUrl600'] ?? r['artworkUrl100']) as String?,
      ));
    }
    return out;
  }

  static bool _isKidFriendly(Map r) {
    final genreIds = r['genreIds'];
    if (genreIds is! List || !genreIds.map((g) => '$g').contains(kidsAndFamilyGenreId)) {
      return false;
    }
    if (r['contentAdvisoryRating'] == 'Explicit') return false;
    for (final k in ['collectionExplicitness', 'trackExplicitness']) {
      if (r[k] == 'explicit') return false;
    }
    return true;
  }
}
