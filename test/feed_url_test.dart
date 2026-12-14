import 'package:epp/data/catalog/feed_url.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('isFeedUrl accepts only https with a host', () {
    expect(isFeedUrl('https://x.com/feed'), isTrue);
    expect(isFeedUrl('http://x.com/feed'), isFalse);
    expect(isFeedUrl('httpfoo://x.com'), isFalse);
    expect(isFeedUrl('https://'), isFalse);
    expect(isFeedUrl('not a url'), isFalse);
  });

  test('normalizeFeedUrl ignores host case and a trailing slash', () {
    expect(normalizeFeedUrl('https://X.com/feed/'),
        normalizeFeedUrl('https://x.com/feed'));
    expect(normalizeFeedUrl('https://x.com/'), normalizeFeedUrl('https://x.com'));
  });

  test('normalizeFeedUrl keeps different feeds different', () {
    expect(normalizeFeedUrl('https://x.com/a'),
        isNot(normalizeFeedUrl('https://x.com/b')));
    expect(normalizeFeedUrl('https://x.com/a?x=1'),
        isNot(normalizeFeedUrl('https://x.com/a?x=2')));
  });

  test('feed addresses with a login are rejected, fragments are ignored', () {
    expect(isFeedUrl('https://user:pw@x.com/feed'), isFalse);
    expect(normalizeFeedUrl('https://x.com/feed#top'),
        normalizeFeedUrl('https://x.com/feed'));
  });
}
