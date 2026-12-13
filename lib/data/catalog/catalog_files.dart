import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// The platform side of Export and Import: the share sheet and file picker.
abstract class CatalogFiles {
  /// Offers [json] to the share sheet as `catalog.json`.
  Future<void> export(String json);

  /// Lets the user pick a file and returns its text, or null if cancelled.
  Future<String?> pick();
}

class PlatformCatalogFiles implements CatalogFiles {
  @override
  Future<void> export(String json) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/catalog.json');
    await file.writeAsString(json);
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'application/json')],
      title: 'catalog.json',
    ));
  }

  @override
  Future<String?> pick() async {
    final picked = await FilePicker.pickFile(
      type: FileType.any,
      dialogTitle: 'Choose catalog.json',
    );
    if (picked == null) return null;
    return utf8.decode(await picked.readAsBytes());
  }
}
