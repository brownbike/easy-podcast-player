import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import '../../domain/models.dart';
import 'catalog_transfer.dart';
import 'podcast_catalog.dart';

class BundledCatalog implements PodcastCatalog {
  BundledCatalog({AssetBundle? bundle, this.assetKey = 'assets/catalog.json'})
      : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  final String assetKey;

  @override
  Future<List<Podcast>> load() async {
    return CatalogTransfer.decode(
      await _bundle.loadString(assetKey),
      allowEmpty: true,
    );
  }
}
