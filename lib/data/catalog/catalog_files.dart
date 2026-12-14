import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'catalog_transfer.dart';

/// The platform side of Export and Import: the share sheet and file picker.
abstract class CatalogFiles {
  /// Offers [json] to the share sheet as `catalog.json`.
  Future<void> export(String json);

  /// Lets the user pick a file and returns its text, or null if cancelled.
  /// Throws [CatalogImportException] for a file that cannot be a catalog.
  Future<String?> pick();
}

class PlatformCatalogFiles implements CatalogFiles {
  /// A real catalog is a few KB; anything this large is not one.
  static const maxImportBytes = 1024 * 1024;

  @override
  Future<void> export(String json) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/catalog.json');
    await file.writeAsString(json);
    // The file stays: share completes when a target is chosen, not when it
    // has read the file. The next export overwrites it, and the OS clears
    // the cache directory.
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'application/json')],
      title: 'catalog.json',
    ));
  }

  @override
  Future<String?> pick() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      dialogTitle: 'Choose catalog.json',
    );
    if (picked == null) return null;
    // An unknown size counts as too large.
    if ((await picked.length() ?? maxImportBytes + 1) > maxImportBytes) {
      throw const CatalogImportException('That file is too large to be a catalog.');
    }
    try {
      return utf8.decode(await picked.readAsBytes());
    } on FormatException {
      throw const CatalogImportException('That file is not valid JSON.');
    }
  }
}
