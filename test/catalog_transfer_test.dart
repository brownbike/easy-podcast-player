import 'dart:io';

import 'package:epp/data/catalog/catalog_transfer.dart';
import 'package:epp/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

const _a = Podcast(id: 'a', title: 'Alpha', feedUrl: 'https://a/f', artworkUrl: 'https://a/i');
const _b = Podcast(id: 'b', title: 'Beta', feedUrl: 'https://b/f');

void main() {
  test('encode then decode round-trips', () {
    expect(CatalogTransfer.decode(CatalogTransfer.encode([_a, _b])), [_a, _b]);
  });

  test('the bundled seed file is a valid import', () {
    // Keeps the export format and assets/catalog.json compatible.
    expect(CatalogTransfer.decode(_bundledSeed()), isNotEmpty);
  });

  test('allowEmpty is only for reading the stored Catalog', () {
    expect(CatalogTransfer.decode('[]', allowEmpty: true), isEmpty);
    expect(() => CatalogTransfer.decode('[]'),
        throwsA(isA<CatalogImportException>()));
  });

  test('a duplicate feed is caught even with different host case or slash', () {
    expect(
      () => CatalogTransfer.decode(
          '[{"id":"a","title":"T","feedUrl":"https://X.com/f"},'
          '{"id":"b","title":"U","feedUrl":"https://x.com/f/"}]'),
      throwsA(isA<CatalogImportException>()),
    );
  });

  void rejects(String source, String reason) {
    expect(() => CatalogTransfer.decode(source),
        throwsA(isA<CatalogImportException>()),
        reason: reason);
  }

  test('rejects bad input', () {
    rejects('not json', 'malformed');
    rejects('{"a":1}', 'not a list');
    rejects('[]', 'empty');
    rejects('[1]', 'not an object');
    rejects('[{"title":"T","feedUrl":"https://x/f"}]', 'no id');
    rejects('[{"id":"a","feedUrl":"https://x/f"}]', 'no title');
    rejects('[{"id":"a","title":"T"}]', 'no feed');
    rejects('[{"id":"a","title":"T","feedUrl":"ftp://x/f"}]', 'bad scheme');
    rejects('[{"id":"a","title":"T","feedUrl":"http://x/f"}]', 'cleartext http');
    rejects('[{"id":"a","title":"T","feedUrl":"https://x/f","artworkUrl":5}]', 'bad artwork');
    rejects(
        '[{"id":"a","title":"T","feedUrl":"https://x/f"},{"id":"a","title":"U","feedUrl":"https://y/f"}]',
        'duplicate id');
    rejects(
        '[{"id":"a","title":"T","feedUrl":"https://x/f"},{"id":"b","title":"U","feedUrl":"https://x/f"}]',
        'duplicate feed');
  });
}

String _bundledSeed() => File('assets/catalog.json').readAsStringSync();
