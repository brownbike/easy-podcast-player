import 'dart:async';
import 'dart:convert';

import 'package:epp/data/catalog/itunes_search.dart';
import 'package:epp/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> _r(
  String name, {
  List<String> genreIds = const ['26', '1305'],
  String advisory = 'Clean',
  String explicitness = 'notExplicit',
  String? feed,
}) =>
    {
      'collectionName': name,
      'feedUrl': feed ?? 'https://feeds/${name.toLowerCase().replaceAll(' ', '')}',
      'genreIds': genreIds,
      'contentAdvisoryRating': advisory,
      'collectionExplicitness': explicitness,
      'trackExplicitness': explicitness,
      'artworkUrl100': 'https://img/$name/100',
      'artworkUrl600': 'https://img/$name/600',
    };

ItunesSearch _search(List<Map<String, dynamic>> results,
    {int status = 200, DateTime Function()? now}) {
  return ItunesSearch(
    client: MockClient((req) async {
      expect(req.url.host, 'itunes.apple.com');
      expect(req.url.queryParameters['term'], isNotEmpty);
      return http.Response(jsonEncode({'results': results}), status);
    }),
    now: now,
  );
}

void main() {
  test('keeps Kids & Family results and uses the large artwork', () async {
    final found = await _search([_r('Good Show')]).search('good');
    expect(found.single.title, 'Good Show');
    expect(found.single.artworkUrl, 'https://img/Good Show/600');
    expect(found.single.id, 'good-show');
  });

  test('drops other genres and explicit results the API let through', () async {
    final found = await _search([
      _r('Kid Show'),
      _r('Grown Up Show', genreIds: ['26', '1324']),
      _r('Rated Explicit', advisory: 'Explicit'),
      _r('Flagged Explicit', explicitness: 'explicit'),
    ]).search('show');
    expect(found.map((p) => p.title), ['Kid Show']);
  });

  test('skips results already in the Catalog and results without a feed', () async {
    final noFeed = _r('No Feed')..remove('feedUrl');
    final found = await _search([
      _r('Have It', feed: 'https://have/f'),
      noFeed,
      _r('New One'),
    ]).search('x', existing: const [
      Podcast(id: 'have-it', title: 'Have It', feedUrl: 'https://have/f'),
    ]);
    expect(found.map((p) => p.title), ['New One']);
  });

  test('ids stay unique within the results', () async {
    final found = await _search([
      _r('Same', feed: 'https://a/f'),
      _r('Same', feed: 'https://b/f'),
    ]).search('same');
    expect(found.map((p) => p.id), ['same', 'same-2']);
  });

  test('blank term makes no request', () async {
    final s = ItunesSearch(client: MockClient((_) async => fail('no request')));
    expect(await s.search('  '), isEmpty);
  });

  test('refuses searches closer together than the interval', () async {
    var now = DateTime(2026);
    final s = _search([_r('A')], now: () => now);
    await s.search('a');
    expect(s.search('b'), throwsA(isA<ItunesSearchException>()));
    now = now.add(const Duration(seconds: 4));
    expect(await s.search('b'), isNotEmpty);
  });

  test('reports HTTP errors and bad bodies', () async {
    expect(_search([], status: 500).search('x'), throwsA(isA<ItunesSearchException>()));
    final bad = ItunesSearch(client: MockClient((_) async => http.Response('nope', 200)));
    expect(bad.search('x'), throwsA(isA<ItunesSearchException>()));
  });

  test('skips feeds that are not https', () async {
    final found = await _search([
      _r('Plain Http', feed: 'http://feeds/plain'),
      _r('Secure', feed: 'https://feeds/secure'),
    ]).search('x');
    expect(found.map((p) => p.title), ['Secure']);
  });

  test('falls back to the small artwork, ignores non-string artwork', () async {
    final small = _r('Small')..remove('artworkUrl600');
    final odd = _r('Odd')
      ..['artworkUrl600'] = 5
      ..remove('artworkUrl100');
    final found = await _search([small, odd]).search('x');
    expect(found[0].artworkUrl, 'https://img/Small/100');
    expect(found[1].artworkUrl, isNull);
  });

  test('says how long to wait when searching too fast', () async {
    var now = DateTime(2026);
    final s = _search([_r('A')], now: () => now);
    await s.search('a');
    now = now.add(const Duration(seconds: 1));
    expect(
      s.search('b'),
      throwsA(predicate((e) => e.toString().contains('3 seconds'))),
    );
  });

  test('a service that never answers times out with a message', () async {
    final s = ItunesSearch(
      client: MockClient((_) => Completer<http.Response>().future),
      timeout: const Duration(milliseconds: 10),
    );
    expect(s.search('x'), throwsA(isA<ItunesSearchException>()));
  });

  test('a network failure is reported', () async {
    final s = ItunesSearch(
      client: MockClient((_) async => throw http.ClientException('offline')),
    );
    expect(s.search('x'), throwsA(isA<ItunesSearchException>()));
  });
}
