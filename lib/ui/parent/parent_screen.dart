import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalog/catalog_transfer.dart';
import '../../data/parent/pin_service.dart';
import '../../domain/models.dart';
import '../home/home_providers.dart';
import 'add_podcast_screen.dart';
import 'parent_providers.dart';

/// The Parent section. Reached only through the PIN gate.
class ParentScreen extends ConsumerWidget {
  const ParentScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Parent')),
      body: ListView(
        children: [
          const _SectionHeader('Podcasts'),
          ...ref.watch(catalogProvider).maybeWhen(
                data: (podcasts) => [
                  for (final p in podcasts) _PodcastRow(podcast: p),
                ],
                orElse: () => const <Widget>[],
              ),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Add a podcast'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AddPodcastScreen()),
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: const Text('Export catalog'),
            subtitle: const Text('Share the list as catalog.json'),
            onTap: () => _export(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.download),
            title: const Text('Import catalog'),
            subtitle: const Text('Replace the list from a catalog.json file'),
            onTap: () => _import(context, ref),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.password),
            title: const Text('Change PIN'),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => const _ChangePinDialog(),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _export(BuildContext context, WidgetRef ref) async {
  final podcasts = await ref.read(catalogProvider.future);
  await ref.read(catalogFilesProvider).export(CatalogTransfer.encode(podcasts));
}

Future<void> _import(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final text = await ref.read(catalogFilesProvider).pick();
  if (text == null) return;

  final List<Podcast> next;
  try {
    next = CatalogTransfer.decode(text);
  } on CatalogImportException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
    return;
  }
  final current = await ref.read(catalogProvider.future);
  if (!context.mounted) return;

  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('Replace the catalog?'),
      content: Text(
        'This replaces ${current.length} podcasts with ${next.length}. '
        'Downloads and progress for podcasts that are no longer listed are deleted.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Replace'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  await ref.read(catalogEditorProvider).replaceCatalog(next);
  ref.invalidate(catalogProvider);
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}

class _PodcastRow extends ConsumerWidget {
  const _PodcastRow({required this.podcast});
  final Podcast podcast;

  Future<void> _confirmRemove(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Remove ${podcast.title}?'),
        content: const Text(
          'Its downloaded episodes and saved progress are deleted, and '
          'playback stops if it is playing.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(catalogEditorProvider).removePodcast(podcast);
    ref.invalidate(catalogProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      title: Text(podcast.title),
      trailing: IconButton(
        tooltip: 'Remove ${podcast.title}',
        icon: const Icon(Icons.delete_outline),
        onPressed: () => _confirmRemove(context, ref),
      ),
    );
  }
}

class _ChangePinDialog extends ConsumerStatefulWidget {
  const _ChangePinDialog();

  @override
  ConsumerState<_ChangePinDialog> createState() => _ChangePinDialogState();
}

class _ChangePinDialogState extends ConsumerState<_ChangePinDialog> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!PinService.isValidPin(_new.text)) {
      setState(() => _error = 'Use ${PinService.minLength}-${PinService.maxLength} digits.');
      return;
    }
    final check = await ref.read(pinServiceProvider).changePin(_old.text, _new.text);
    if (!mounted) return;
    switch (check.status) {
      case PinStatus.ok:
        Navigator.of(context).pop();
      case PinStatus.wrong:
        setState(() => _error = 'Current PIN is wrong.');
      case PinStatus.locked:
        setState(() => _error = 'Locked. Try again later.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change PIN'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _old,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Current PIN'),
          ),
          TextField(
            controller: _new,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'New PIN'),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
