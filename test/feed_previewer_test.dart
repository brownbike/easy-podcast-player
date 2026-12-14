import 'dart:async';

import 'package:epp/data/catalog/feed_previewer.dart';
import 'package:epp/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fixtures/sample_feed.dart';

const _withImage = '''
<rss xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd"><channel>
<title>Kids &amp; Co</title>
<itunes:image href="https://img/k.jpg"/>
</channel></rss>''';

FeedPreviewer _previewer(String body, {int status = 200}) =>
    FeedPreviewer(client: MockClient((_) async => http.Response(body, status)));

void main() {
  test('reads title and artwork from the feed', () async {
    final p = await _previewer(_withImage)
        .preview('https://x/feed', existing: const []);
    expect(p.title, 'Kids & Co');
    expect(p.artworkUrl, 'https://img/k.jpg');
    expect(p.id, 'kids-co');
    expect(p.feedUrl, 'https://x/feed');
  });

  test('a feed without artwork still previews', () async {
    final p = await _previewer(sampleFeedXml)
        .preview('https://x/feed', existing: const []);
    expect(p.title, 'Sample Kids Podcast');
    expect(p.artworkUrl, isNull);
  });

  test('id is made unique against the Catalog', () async {
    final p = await _previewer(_withImage).preview('https://x/feed', existing: const [
      Podcast(id: 'kids-co', title: 'Other', feedUrl: 'https://o/f'),
    ]);
    expect(p.id, 'kids-co-2');
  });

  test('a feed that differs only by host case or trailing slash is a duplicate',
      () async {
    expect(
      _previewer(_withImage).preview('https://X.com/feed/', existing: const [
        Podcast(id: 'k', title: 'K', feedUrl: 'https://x.com/feed'),
      ]),
      throwsA(isA<FeedPreviewException>()),
    );
  });

  test('a feed that never answers times out with a message', () async {
    final previewer = FeedPreviewer(
      client: MockClient((_) => Completer<http.Response>().future),
      timeout: const Duration(milliseconds: 10),
    );
    expect(
      previewer.preview('https://x/f', existing: const []),
      throwsA(isA<FeedPreviewException>()),
    );
  });

  test('rejects a duplicate feed address', () async {
    expect(
      _previewer(_withImage).preview('https://x/feed', existing: const [
        Podcast(id: 'k', title: 'K', feedUrl: 'https://x/feed'),
      ]),
      throwsA(isA<FeedPreviewException>()),
    );
  });

  test('rejects non-https addresses, including plain http', () async {
    expect(_previewer(_withImage).preview('http://x/f', existing: const []),
        throwsA(isA<FeedPreviewException>()));
    expect(_previewer(_withImage).preview('ftp://x/f', existing: const []),
        throwsA(isA<FeedPreviewException>()));
    expect(_previewer(_withImage).preview('not a url', existing: const []),
        throwsA(isA<FeedPreviewException>()));
  });

  test('rejects HTML and bad status', () async {
    expect(_previewer('<html></html>').preview('https://x/f', existing: const []),
        throwsA(isA<FeedPreviewException>()));
    expect(_previewer('', status: 404).preview('https://x/f', existing: const []),
        throwsA(isA<FeedPreviewException>()));
  });

  test('network failure is reported, not thrown raw', () async {
    final previewer = FeedPreviewer(
        client: MockClient((_) async => throw http.ClientException('offline')));
    expect(previewer.preview('https://x/f', existing: const []),
        throwsA(isA<FeedPreviewException>()));
  });
}
