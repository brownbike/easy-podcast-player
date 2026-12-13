import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../common/podcast_artwork.dart';

/// Shows a candidate Podcast so the Parent can approve it.
class PodcastPreviewCard extends StatelessWidget {
  const PodcastPreviewCard({
    super.key,
    required this.podcast,
    required this.onApprove,
  });

  final Podcast podcast;
  final VoidCallback onApprove;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            SizedBox(
              width: 72,
              height: 72,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: PodcastArtwork(url: podcast.artworkUrl),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(podcast.title,
                  maxLines: 3, overflow: TextOverflow.ellipsis),
            ),
            FilledButton(onPressed: onApprove, child: const Text('Approve')),
          ],
        ),
      ),
    );
  }
}
