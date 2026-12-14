# Changelog

All notable changes to the Noa app are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Versions follow the app version in `pubspec.yaml` (`MAJOR.MINOR.PATCH+BUILD`);
the store builds carry the same version and build number on iOS and Android.
Releases up to and including 1.0.1 were developed in a private repository;
their notes are on the App Store and Google Play listings.

## [1.0.2] (121) - 2026-12-13

### Added

- Firebase App Check: every API request carries an App Check token, or a
  short reason when the device has none (see `docs/SETUP.md`).
- Settings: today's usage broken down by area under the usage bar.
- On-device GLiNEREL memory tags for notes and conversations on iOS and
  Android, with Dev Tools Off / Immediate / Later and a latency panel.

### Changed

- Push registration uses the Firebase Installation ID (`fid`) instead of the
  FCM token.
- Halo firmware 0.8.35.
- Smart Turn retuned to the SDK's new defaults.
- Android relies on the TheStage SDK's own R8 rules; the unused reCAPTCHA
  permission is removed.

### Fixed

- Android registers a per-install device ID instead of the OS build ID.
- Map posts: bounds that cross the date line are wrapped so the server accepts
  them, and the Local area is padded so small camera moves do not refetch.
- Launch shows one background from the splash to the map, and the avatar
  fades in once Home has settled.

## [Open-source release] - 2026-12-09

First public release of the Noa app's source code.

### Changed

- Flutter 3.50.3 and Dart 3.14, pinned with fvm (`.fvmrc`).
- Android: Android Gradle Plugin 9.3.3, Gradle 9.5.0, Kotlin script build
  files and compileSdk 37 (minSdk 28). Gradle needs JDK 21.
- iOS: Swift Package Manager only; CocoaPods is no longer used.
- Library upgrades: go_router 18, maplibre 0.4, LiveKit 2.15, Firebase core 5 /
  messaging 17 / Crashlytics 6, permission_handler 13, local notifications 23,
  flutter_secure_storage 11, sign_in_with_apple 8, flutter_foreground_task 11,
  device_info_plus 13, package_info_plus 10, share_plus 13, record 7.2 and
  mcumgr_flutter 0.10 (Halo firmware updates).
- Widgets come from the `material_ui` and `cupertino_ui` packages.

### Fixed

- Mini Apps search finds programs by author and description again.
- A mini-app Play Media node plays its audio after the editor is reopened.
- A quick session stop and start no longer takes an extra Halo photo.
- Mute silences only Noa; the phone's volume and other apps are left alone.
- On Android, the Local map compass points to true north.
- PvP quiz timers stop when you sign out.
