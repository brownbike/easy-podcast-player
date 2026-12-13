import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalog/feed_previewer.dart';
import '../../data/catalog/podcast_catalog.dart';
import '../../domain/models.dart';
import '../home/home_providers.dart';
import 'parent_providers.dart';
import 'podcast_preview_card.dart';

/// Lets a Parent add a Podcast to the Catalog. Nothing joins the Catalog
/// without an explicit Approve.
class AddPodcastScreen extends ConsumerStatefulWidget {
  const AddPodcastScreen({super.key});

  @override
  ConsumerState<AddPodcastScreen> createState() => _AddPodcastScreenState();
}

class _AddPodcastScreenState extends ConsumerState<AddPodcastScreen> {
  final _url = TextEditingController();
  Podcast? _preview;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    setState(() {
      _busy = true;
      _error = null;
      _preview = null;
    });
    try {
      final existing = await ref.read(catalogProvider.future);
      final p = await ref
          .read(feedPreviewerProvider)
          .preview(_url.text, existing: existing);
      if (mounted) setState(() => _preview = p);
    } on FeedPreviewException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> add(Podcast podcast) async {
    try {
      await (ref.read(podcastCatalogProvider) as EditablePodcastCatalog)
          .add(podcast);
    } on DuplicatePodcastException {
      if (mounted) setState(() => _error = 'That podcast is already in the catalog.');
      return;
    }
    ref.invalidate(catalogProvider);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add a podcast')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'Feed address (RSS)'),
            onSubmitted: (_) => _lookup(),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _lookup,
            child: Text(_busy ? 'Looking up...' : 'Preview'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          if (_preview != null) ...[
            const SizedBox(height: 12),
            PodcastPreviewCard(
              podcast: _preview!,
              onApprove: () => add(_preview!),
            ),
          ],
        ],
      ),
    );
  }
}
