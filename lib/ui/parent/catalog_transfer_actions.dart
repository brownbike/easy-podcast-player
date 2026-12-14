import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalog/catalog_transfer.dart';
import '../../domain/models.dart';
import '../home/home_providers.dart';
import 'parent_providers.dart';

void _say(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Shares the current Catalog as `catalog.json`.
Future<void> exportCatalog(BuildContext context, WidgetRef ref) async {
  try {
    final podcasts = await ref.read(catalogProvider.future);
    await ref.read(catalogFilesProvider).export(CatalogTransfer.encode(podcasts));
  } catch (_) {
    if (context.mounted) _say(context, "Couldn't export the catalog.");
  }
}

/// Picks a `catalog.json`, asks the Parent to confirm, then replaces the
/// Catalog with it.
Future<void> importCatalog(BuildContext context, WidgetRef ref) async {
  final next = await _pickAndDecode(context, ref);
  if (next == null || !context.mounted) return;

  final current = await ref.read(catalogProvider.future);
  if (!context.mounted) return;
  if (!await _confirmReplace(context, current.length, next.length)) return;
  if (!context.mounted) return;

  try {
    await ref.read(catalogEditorProvider).replaceCatalog(next);
    ref.invalidate(catalogProvider);
  } catch (_) {
    if (context.mounted) _say(context, "Couldn't replace the catalog.");
  }
}

/// The Podcasts in the chosen file, or null if nothing usable was chosen
/// (the Parent is told why).
Future<List<Podcast>?> _pickAndDecode(BuildContext context, WidgetRef ref) async {
  try {
    final text = await ref.read(catalogFilesProvider).pick();
    if (text == null) return null;
    return CatalogTransfer.decode(text);
  } on CatalogImportException catch (e) {
    if (context.mounted) _say(context, e.message);
  } catch (_) {
    if (context.mounted) _say(context, "Couldn't read that file.");
  }
  return null;
}

Future<bool> _confirmReplace(BuildContext context, int from, int to) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Replace the catalog?'),
      content: Text(
        'This replaces $from podcasts with $to. Downloads and progress for '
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
