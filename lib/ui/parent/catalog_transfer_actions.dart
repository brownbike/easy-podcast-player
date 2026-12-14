import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalog/catalog_files.dart';
import '../../data/catalog/catalog_transfer.dart';
import '../../domain/models.dart';
import '../home/home_providers.dart';
import 'parent_providers.dart';

void _say(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Shares the current Catalog as `catalog.json`.
Future<void> exportCatalog(BuildContext context, WidgetRef ref) async {
  final files = ref.read(catalogFilesProvider);
  final stored = ref.read(catalogProvider.future);
  try {
    await files.export(CatalogTransfer.encode(await stored));
  } catch (_) {
    if (context.mounted) _say(context, "Couldn't export the catalog.");
  }
}

/// Picks a `catalog.json`, asks the Parent to confirm, then replaces the
/// Catalog with it.
Future<void> importCatalog(BuildContext context, WidgetRef ref) async {
  // Take everything the provider scope offers before the first await: the
  // Parent may leave this screen while a dialog or the file picker is open.
  final files = ref.read(catalogFilesProvider);
  final editor = ref.read(catalogEditorProvider);
  final stored = ref.read(catalogProvider.future);
  final container = ProviderScope.containerOf(context, listen: false);

  final next = await _pickAndDecode(context, files);
  if (next == null || !context.mounted) return;

  // An unreadable stored Catalog is what an Import is for, so it must not
  // block the import: just say nothing about how many it replaces.
  int? currentCount;
  try {
    currentCount = (await stored).length;
  } catch (_) {}
  if (!context.mounted) return;
  if (!await _confirmReplace(context, currentCount, next.length)) return;

  try {
    await editor.replaceCatalog(next);
  } catch (_) {
    if (context.mounted) _say(context, "Couldn't replace the catalog.");
  } finally {
    // Home must reload even when a purge failed after the write.
    container.invalidate(catalogProvider);
  }
}

/// The Podcasts in the chosen file, or null if nothing usable was chosen
/// (the Parent is told why).
Future<List<Podcast>?> _pickAndDecode(
  BuildContext context,
  CatalogFiles files,
) async {
  try {
    final text = await files.pick();
    if (text == null) return null;
    return CatalogTransfer.decode(text);
  } on CatalogImportException catch (e) {
    if (context.mounted) _say(context, e.message);
  } catch (_) {
    if (context.mounted) _say(context, "Couldn't read that file.");
  }
  return null;
}

Future<bool> _confirmReplace(BuildContext context, int? from, int to) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Replace the catalog?'),
      content: Text(
        '${from == null ? 'This replaces the unreadable catalog with $to podcast${to == 1 ? "" : "s"}.' : 'This replaces $from podcasts with $to.'} '
        'Downloads and progress for '
        'podcasts that are no longer listed are deleted.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Replace'),
        ),
      ],
    ),
  );
  return ok == true;
}
