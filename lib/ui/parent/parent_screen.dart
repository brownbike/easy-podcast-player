import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/parent/pin_service.dart';
import '../../domain/models.dart';
import '../home/home_providers.dart';
import 'add_podcast_screen.dart';
import 'catalog_transfer_actions.dart';
import 'parent_providers.dart';
import 'pin_field.dart';

/// The Parent section. Reached only through the PIN gate.
class ParentScreen extends ConsumerWidget {
  const ParentScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Parent')),
      body: ListView(
        children: [
          const _SectionHeader('Podcasts'),
          ...catalog.when(
            data: (podcasts) => [
              for (final p in podcasts) _PodcastRow(podcast: p),
            ],
            loading: () => const [
              Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
            error: (err, _) => [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text("Couldn't load the catalog: $err"),
              ),
            ],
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
            onTap: () => exportCatalog(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.download),
            title: const Text('Import catalog'),
            subtitle: const Text('Replace the list from a catalog.json file'),
            onTap: () => importCatalog(context, ref),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.password),
            title: const Text('Change PIN'),
            onTap: () => showDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (_) => const _ChangePinDialog(),
            ),
          ),
        ],
      ),
    );
  }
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
    // Taken before the dialog: the Parent may leave this screen meanwhile.
    final editor = ref.read(catalogEditorProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove ${podcast.title}?'),
        content: const Text(
          'Its downloaded episodes and saved progress are deleted, and '
          'playback stops if it is playing.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await editor.removePodcast(podcast);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Couldn't remove ${podcast.title}.")),
        );
      }
    } finally {
      container.invalidate(catalogProvider);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      title: Text(podcast.title),
      // The host tells apart two podcasts with the same title.
      subtitle: Text(Uri.tryParse(podcast.feedUrl)?.host ?? podcast.feedUrl),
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
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!PinService.isValidPin(_new.text)) {
      setState(() => _error = pinLengthMessage);
      return;
    }
    if (_new.text != _confirm.text) {
      setState(() => _error = 'The new PINs do not match.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final check =
          await ref.read(pinServiceProvider).changePin(_old.text, _new.text);
      if (!mounted) return;
      final message = pinCheckMessage(check);
      if (message == null) {
        Navigator.pop(context);
      } else {
        setState(() => _error = message);
      }
    } catch (_) {
      if (mounted) setState(() => _error = pinStorageMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change PIN'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          PinField(controller: _old, label: 'Current PIN'),
          PinField(controller: _new, label: 'New PIN'),
          PinField(controller: _confirm, label: 'Confirm new PIN'),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
