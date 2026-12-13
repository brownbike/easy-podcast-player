import 'package:epp/data/catalog/device_catalog.dart';
import 'package:epp/data/catalog/feed_previewer.dart';
import 'package:epp/data/catalog/podcast_catalog.dart';
import 'package:epp/domain/models.dart';
import 'package:epp/ui/home/home_providers.dart';
import 'package:epp/ui/parent/add_podcast_screen.dart';
import 'package:epp/ui/parent/parent_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Seed implements PodcastCatalog {
  @override
  Future<List<Podcast>> load() async => const [];
}

void main() {
  testWidgets('preview then approve adds the Podcast', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final catalog = DeviceCatalog(seed: _Seed());
    final previewer = FeedPreviewer(
      client: MockClient((_) async => http.Response(
          '<rss><channel><title>Fresh Show</title></channel></rss>', 200)),
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        podcastCatalogProvider.overrideWithValue(catalog),
        feedPreviewerProvider.overrideWithValue(previewer),
      ],
      child: const MaterialApp(home: AddPodcastScreen()),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'https://x/feed');
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(find.text('Fresh Show'), findsOneWidget);
    expect(await catalog.load(), isEmpty, reason: 'not added before Approve');

    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect((await catalog.load()).single.title, 'Fresh Show');
  });

  testWidgets('shows an error for a bad feed', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final previewer = FeedPreviewer(
      client: MockClient((_) async => http.Response('<html/>', 200)),
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        podcastCatalogProvider.overrideWithValue(DeviceCatalog(seed: _Seed())),
        feedPreviewerProvider.overrideWithValue(previewer),
      ],
      child: const MaterialApp(home: AddPodcastScreen()),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'https://x/feed');
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(find.text('That address is not a podcast feed.'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
  });
}
