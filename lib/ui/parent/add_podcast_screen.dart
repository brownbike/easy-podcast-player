import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalog/feed_previewer.dart';
import '../../data/catalog/itunes_search.dart';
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

const _unreadableMessage =
    "The saved catalog can't be read. Import a catalog.json to repair it.";

class _AddPodcastScreenState extends ConsumerState<AddPodcastScreen> {
  final _url = TextEditingController();
  final _term = TextEditingController();
  List<Podcast>? _results;
  bool _searching = false;
  String? _searchError;
  Podcast? _preview;
  String? _error;
  bool _busy = false;
  bool _adding = false;

  @override
  void dispose() {
    _url.dispose();
    _term.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _searching = true;
      _searchError = null;
    });
    final stored = ref.read(catalogProvider.future);
    final search = ref.read(itunesSearchProvider);
    try {
      final found = await search.search(_term.text, existing: await stored);
      if (mounted) setState(() => _results = found);
    } on ItunesSearchException catch (e) {
      if (mounted) setState(() => _searchError = e.message);
    } on FormatException {
      if (mounted) setState(() => _searchError = _unreadableMessage);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _lookup() async {
    setState(() {
      _busy = true;
      _error = null;
      _preview = null;
    });
    final stored = ref.read(catalogProvider.future);
    final previewer = ref.read(feedPreviewerProvider);
    try {
      final p = await previewer.preview(_url.text, existing: await stored);
      if (mounted) setState(() => _preview = p);
    } on FeedPreviewException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on FormatException {
      if (mounted) setState(() => _error = _unreadableMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add(Podcast podcast) async {
    if (_adding) return;
    setState(() {
      _adding = true;
      _error = null;
    });
    final editor = ref.read(catalogEditorProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await editor.addPodcast(podcast);
      container.invalidate(catalogProvider);
      if (mounted) Navigator.of(context).pop();
    } on DuplicatePodcastException {
      if (mounted) setState(() => _error = 'That podcast is already in the catalog.');
    } catch (_) {
      if (mounted) setState(() => _error = "Couldn't add that podcast.");
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add a podcast')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Search', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: _term,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              labelText: 'Search kids & family podcasts',
            ),
            onSubmitted: (_) => _search(),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _searching ? null : _search,
            child: Text(_searching ? 'Searching...' : 'Search'),
          ),
          if (_searchError != null) ...[
            const SizedBox(height: 12),
            Text(_searchError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          if (_results != null && _results!.isEmpty && _searchError == null)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('No kids & family podcasts found.'),
            ),
          for (final p in _results ?? const <Podcast>[])
            PodcastPreviewCard(podcast: p, onApprove: () => _add(p)),
          const Divider(height: 32),
          Text('Or paste a feed address',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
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
              onApprove: () => _add(_preview!),
            ),
          ],
        ],
      ),
    );
  }
}
