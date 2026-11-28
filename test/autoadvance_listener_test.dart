import 'package:epp/data/playback/autoadvance_listener.dart';
import 'package:epp/data/playback/connectivity_checker.dart';
import 'package:epp/data/playback/local_episode_store.dart';
import 'package:epp/data/playback/playback_controller.dart';
import 'package:epp/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

const _feedA = 'https://feeds.example.com/show-a';
const _feedB = 'https://feeds.example.com/show-b';

Episode _ep(String guid, String feedUrl, {DateTime? publishedAt}) => Episode(
      guid: guid,
      feedUrl: feedUrl,
      title: guid,
      audioUrl: 'https://audio.example.com/$guid.mp3',
      publishedAt: publishedAt,
    );

LocalEpisode _local(
  String guid,
  String feedUrl, {
  DateTime? publishedAt,
  DateTime? downloadedAt,
}) =>
    LocalEpisode(
      guid: guid,
      feedUrl: feedUrl,
      audioUrl: 'https://audio.example.com/$guid.mp3',
      episodeTitle: guid,
      localPath: '/tmp/$guid.mp3',
      downloadedAt: downloadedAt ?? DateTime(2024, 6, 1),
      publishedAt: publishedAt,
    );

void main() {
  late FakePlaybackController playback;
  late InMemoryLocalEpisodeStore store;
  late FakeConnectivityChecker connectivity;

  setUp(() {
    playback = FakePlaybackController();
    store = InMemoryLocalEpisodeStore();
    connectivity = FakeConnectivityChecker(wifi: true);
  });

  tearDown(() => playback.dispose());

  AutoadvanceListener makeListener({FeedLoader? loader}) => AutoadvanceListener(
        playback: playback,
        store: store,
        loadFeed: loader ?? (_) async => [],
        connectivity: connectivity,
      )..start();

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  // ---------------------------------------------------------------------------
  // Online (WiFi) path
  // ---------------------------------------------------------------------------

  test('advances to next episode in feed when wifi available', () async {
    final base = DateTime(2024, 1, 10);
    final episodes = [
      _ep('ep1', _feedA, publishedAt: base),
      _ep('ep2', _feedA, publishedAt: base.subtract(const Duration(days: 7))),
      _ep('ep3', _feedA, publishedAt: base.subtract(const Duration(days: 14))),
    ];
    final listener = makeListener(loader: (_) async => episodes);
    addTearDown(listener.dispose);

    await playback.play(episodes[0]);
    playback.emitCompletion();
    await settle();

    expect(playback.current.episode?.guid, 'ep2');
    expect(playback.current.playing, isTrue);
  });

  test('falls to downloads when completed episode is last in feed', () async {
    final base = DateTime(2024, 1, 10);
    // Feed only has ep1; ep2 is not in the feed anymore but is downloaded.
    final feedEpisodes = [_ep('ep1', _feedA, publishedAt: base)];
    await store.write(_local('ep1', _feedA, publishedAt: base));
    await store
        .write(_local('ep2', _feedA, publishedAt: base.subtract(const Duration(days: 7))));

    final listener = makeListener(loader: (_) async => feedEpisodes);
    addTearDown(listener.dispose);

    await playback.play(feedEpisodes[0]);
    playback.emitCompletion();
    await settle();

    expect(playback.current.episode?.guid, 'ep2');
  });

  test('falls to downloads when feed loader throws', () async {
    final base = DateTime(2024, 1, 10);
    await store.write(_local('ep1', _feedA, publishedAt: base));
    await store
        .write(_local('ep2', _feedA, publishedAt: base.subtract(const Duration(days: 7))));

    final listener = makeListener(
      loader: (_) => Future.error(Exception('network error')),
    );
    addTearDown(listener.dispose);

    await playback.play(_ep('ep1', _feedA, publishedAt: base));
    playback.emitCompletion();
    await settle();

    expect(playback.current.episode?.guid, 'ep2');
  });

  // ---------------------------------------------------------------------------
  // Offline / no-WiFi path
  // ---------------------------------------------------------------------------

  test('plays next downloaded episode in same show when no wifi', () async {
    connectivity.wifi = false;
    final base = DateTime(2024, 1, 10);
    await store.write(_local('ep1', _feedA, publishedAt: base));
    await store
        .write(_local('ep2', _feedA, publishedAt: base.subtract(const Duration(days: 7))));
    await store
        .write(_local('ep3', _feedA, publishedAt: base.subtract(const Duration(days: 14))));

    final listener = makeListener();
    addTearDown(listener.dispose);

    await playback.play(_ep('ep1', _feedA, publishedAt: base));
    playback.emitCompletion();
    await settle();

    expect(playback.current.episode?.guid, 'ep2');
  });

  test('skips to next same-show download even when completed episode is not downloaded',
      () async {
    connectivity.wifi = false;
    final base = DateTime(2024, 1, 10);
    // ep1 was streamed (not in store); ep2 and ep3 are downloaded.
    await store
        .write(_local('ep2', _feedA, publishedAt: base.subtract(const Duration(days: 7))));
    await store
        .write(_local('ep3', _feedA, publishedAt: base.subtract(const Duration(days: 14))));

    final listener = makeListener();
    addTearDown(listener.dispose);

    // ep1 was streamed; it has a publishedAt so we can find the next older download.
    await playback.play(_ep('ep1', _feedA, publishedAt: base));
    playback.emitCompletion();
    await settle();

    expect(playback.current.episode?.guid, 'ep2');
  });

  test('advances to other show when current show has no more downloads', () async {
    connectivity.wifi = false;
    final base = DateTime(2024, 1, 10);
    // Show A has only ep1 downloaded.
    await store.write(_local('ep1', _feedA,
        publishedAt: base, downloadedAt: DateTime(2024, 2, 1)));
    // Show B has a downloaded episode.
    await store.write(_local('ep-b1', _feedB,
        publishedAt: base, downloadedAt: DateTime(2024, 3, 1)));

    final listener = makeListener();
    addTearDown(listener.dispose);

    await playback.play(_ep('ep1', _feedA, publishedAt: base));
    playback.emitCompletion();
    await settle();

    expect(playback.current.episode?.guid, 'ep-b1');
  });

  test('picks most recently downloaded episode from other shows', () async {
    connectivity.wifi = false;
    final base = DateTime(2024, 1, 10);
    await store.write(_local('ep1', _feedA, publishedAt: base));

    await store.write(_local('ep-b-old', _feedB,
        publishedAt: base, downloadedAt: DateTime(2024, 1, 15)));
    await store.write(_local('ep-b-new', _feedB,
        publishedAt: base, downloadedAt: DateTime(2024, 3, 1)));

    final listener = makeListener();
    addTearDown(listener.dispose);

    await playback.play(_ep('ep1', _feedA, publishedAt: base));
    playback.emitCompletion();
    await settle();

    expect(playback.current.episode?.guid, 'ep-b-new');
  });

  test('does nothing when no next episode and no other downloads', () async {
    connectivity.wifi = false;
    final base = DateTime(2024, 1, 10);
    await store.write(_local('ep1', _feedA, publishedAt: base));

    final listener = makeListener();
    addTearDown(listener.dispose);

    await playback.play(_ep('ep1', _feedA, publishedAt: base));
    playback.emitCompletion();
    await settle();

    // Player stays in the completed state — nothing new was started.
    expect(playback.current.completed, isTrue);
    expect(playback.current.episode?.guid, 'ep1');
  });

  test('ignores non-completion snapshots', () async {
    final base = DateTime(2024, 1, 10);
    final episodes = [
      _ep('ep1', _feedA, publishedAt: base),
      _ep('ep2', _feedA, publishedAt: base.subtract(const Duration(days: 7))),
    ];

    final listener = makeListener(loader: (_) async => episodes);
    addTearDown(listener.dispose);

    await playback.play(episodes[0]);
    await playback.pauseOrResume(); // pause, not completion
    await settle();

    expect(playback.current.episode?.guid, 'ep1');
    expect(playback.current.completed, isFalse);
  });
}
