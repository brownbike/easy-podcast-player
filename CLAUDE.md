# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Single-user Flutter (Dart `^3.13.4`) podcast app for a teenager, Android-only. Feeds are whitelisted in a bundled `assets/catalog.json`. No social / chat / comments — flat UI. Downloads are Wi-Fi only via `background_downloader` and go to app-private internal storage. Playback runs through `audio_service` + `just_audio` with lock-screen controls.

## Commands

```bash
flutter pub get
flutter analyze                          # must stay clean
flutter test                             # runs the whole suite
flutter test test/foo_test.dart          # single test file
flutter test --name "<substring>"        # match a test name
flutter run                              # requires a real device for audio/downloads
flutter build apk                        # only Android is scaffolded
```

## Testing on an emulator

`tool/android.sh` wraps ADB and the Android Studio AVDs (`Pixel_5`, `Pixel_7`; default `Pixel_7`):

```bash
tool/android.sh start [avd]     # boot an emulator and wait until ready
tool/android.sh install         # debug build, install, launch
tool/android.sh run             # flutter run with hot reload on the emulator
tool/android.sh shot out.png    # screenshot via adb
tool/android.sh logs            # app-only logcat
tool/android.sh stop
```

Widget tests (`flutter test`) stay the first check; use the emulator to confirm UI and Android-only behaviour (secure storage, share sheet, downloads). Playback and Wi-Fi-only downloads still need a real device.

## Git conventions

- Commits are attributed to the repo owner alone. Never add a `Co-Authored-By: Claude ...` trailer or any other Claude attribution to commit messages.
- Leave the "Generated with Claude Code" line out of pull request bodies.
- Large features use a parent feature branch (for example `feature/parent-catalog`). Each child ticket is built on its own branch and merged into the parent with `--no-ff`, then the parent gets one PR into `main`.
- Commit messages reference their ticket (`Refs #N`).

## Architecture

Layered Riverpod app.

- `lib/data/catalog/` — `PodcastCatalog` interface + `BundledCatalog` impl reading `assets/catalog.json`. Designed so a future PIN-gated editable catalog can be swapped in without touching consumers.
- `lib/data/catalog/` also holds the on-device Catalog: `DeviceCatalog` (shared_preferences, seeded once from the bundled file), `CatalogEditor` (remove/replace with download and playback cleanup), `FeedPreviewer` (pasted RSS URL), `ItunesSearch` (client-side kid filtering; the API's `explicit`/`genreId` params are unreliable), `CatalogTransfer` (export/import validation). `lib/data/parent/pin_service.dart` guards the Parent section (`lib/ui/parent/`). Terms are in `GLOSSARY.md`; see `docs/adr/0001-on-device-catalog-no-backend.md`.
- `lib/data/feed/` — `RssParser`, HTTP `FeedClient` honoring `If-None-Match` / `If-Modified-Since`, `FeedCache` (file-backed prod / in-memory test), and `FeedRepository` gluing them. 304 short-circuits to cached data. Feed cache lives at `<appDocs>/feed_cache/feed_<hash>.json`.
- `lib/data/playback/` — `PlaybackController` interface with a `FakePlaybackController` for widget tests and an `AudioServicePlaybackController` backed by an `EppAudioHandler` (extends `BaseAudioHandler`). Position is persisted every 5s to `LocalEpisodeStore` (shared_preferences JSON blob). `AutodeleteListener` watches for `completed=true`, and when the LocalEpisode has `autodelete=true`, deletes the file **before** the store row.
- `lib/data/download/` — `EpisodeDownloader` interface, `BackgroundEpisodeDownloader` wraps `background_downloader` with `requiresWiFi=true` and files under `<appDocs>/downloads/`, `FakeEpisodeDownloader` completes synchronously for tests.
- `lib/ui/` — home grid, podcast detail (paginated 10-per-page via a `PodcastFeedController`), downloads screen, mini-player + now-playing.

## Testing patterns

- Widget tests inject fakes via Riverpod overrides. `playbackControllerProvider`, `episodeDownloaderProvider`, and `localEpisodeStoreProvider` all throw `UnimplementedError` if not overridden — this is intentional so tests are forced to declare their dependencies explicitly.
- `SharedPreferences.setMockInitialValues({})` in `setUp` for anything touching prefs.
- Screens that overflow a 800×600 test viewport (`NowPlayingScreen`, tall lists in `PodcastDetailScreen`) resize `tester.view.physicalSize` to a taller window and `addTearDown(tester.view.reset)`.
- HTTP tests use `package:http/testing.dart`'s `MockClient`, not real sockets.

## Android specifics

- `minSdk` and `targetSdk` come from Flutter (`flutter.minSdkVersion` is 24 on the current Flutter; `android/app/build.gradle.kts` does not pin them). The target SDK blocks cleartext http, so feed addresses must be https.
- Manifest declares `INTERNET`, `ACCESS_NETWORK_STATE`, `WAKE_LOCK`, `POST_NOTIFICATIONS`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`. `audio_service`'s own manifest handles the service/receiver merge.
- `res/xml/backup_rules.xml` and `res/xml/data_extraction_rules.xml` exclude `downloads/`, `feed_cache/` and the `flutter_secure_storage` prefs (`FlutterSecureStorage.xml`, `FlutterSecureStorageConfiguration.xml` and `FlutterSecureKeyStorage.xml`, which hold the Parent PIN hash and the wrapped encryption key; the Keystore key is not backed up) from auto-backup.
- Runtime `POST_NOTIFICATIONS` prompt on Android 13+ is not yet requested by the app; users must grant it manually until this is wired up.

## Planning artifacts

The design doc backing this app lives at `~/.claude/plans/please-create-a-planning-functional-kahn.md`. Two deviations from the plan:

- Local persistence uses `shared_preferences` (JSON blob) rather than drift/sqlite. Reasonable while the schema is a single tiny KV; revisit if the schema grows.
- Artwork fallback is a `Material` icon inside a colored container, not a bundled illustration asset.

## Agent skills

### Issue tracker

Issues live in GitHub Issues for `brownbike/easy-podcast-player` (via the `gh` CLI). See `docs/agents/issue-tracker.md`.

### Triage labels

Default vocabulary: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` + `docs/adr/` at the repo root. See `docs/agents/domain.md`.
