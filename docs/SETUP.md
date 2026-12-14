# Setting up your own build

This guide takes you from a fresh clone to the app running under your own accounts. The app does not work with Brilliant Labs' servers or Firebase projects: you bring your own server, Firebase project and app identity. The README's "Your own build" table lists every file involved; this page says what to do with each.

## 1. Tools

- Xcode (iOS) and/or Android Studio (Android, with its bundled JDK 21).
- [fvm](https://fvm.app): the Flutter version is pinned in `.fvmrc`. Use `fvm flutter ...` and `fvm dart ...` for every command.

## 2. Get the code

```bash
git clone <this repository>
cd <this repository>
./scripts/setup_dev.sh
```

`setup_dev.sh` installs the pinned Flutter, creates `.env` from `.env.template`, warns about missing Firebase files, then links the on-device AI SDK. Without access to Noa's own SDK build, the link step reports the TheStage checkouts as missing; that is expected (see step 8).

## 3. Your app identity

Pick your own identifiers and replace Noa's:

| What | Noa's value | Where |
| --- | --- | --- |
| Bundle ID / applicationId | `xyz.brilliant.noa` | `android/app/build.gradle.kts` (`applicationId`); `ios/Runner.xcodeproj` (`PRODUCT_BUNDLE_IDENTIFIER` for Runner, `NoaSessionActivity`, `AssetDownloader`, `RunnerTests`) |
| Apple team | Noa's team ID | `ios/Runner.xcodeproj` (`DEVELOPMENT_TEAM`), or pick your team in Xcode under Signing & Capabilities |
| App group | `group.xyz.brilliant.noa` | the `.entitlements` files under `ios/`, `ios/Runner/Info.plist`, `ios/AssetDownloader/Info.plist`, `ios/NoaSessionActivity/NoaSessionActivityLiveActivity.swift`, `lib/services/live_activity_service.dart` |

**iOS:** in your Apple Developer account, create the App ID and turn on the capabilities the app's entitlements use: Push Notifications, Sign in with Apple, Associated Domains, App Groups, and Background Tasks. App Attest is only used by Noa's own SDK key flow.

**Android:** debug builds sign with the debug key. For release builds, create your own upload keystore and an `android/key.properties` file (gitignored) with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`.

The two build flavours, `dev` and `prod`, share one identity and one `.env`; they differ in the Firebase project they use and a few tester switches ([`FLAVOURS.md`](FLAVOURS.md)).

## 4. Firebase (push notifications and crash reports)

The build needs Firebase files: the Android Gradle plugin and an iOS build phase fail without them, and the app starts Firebase at launch.

1. Create a Firebase project (one per flavour, or one for both).
2. Add an Android app with your applicationId and an iOS app with your bundle ID.
3. Download the config files and place them per flavour:
   - `android/app/src/dev/google-services.json` and `android/app/src/prod/google-services.json`
   - `ios/config/dev/GoogleService-Info.plist` and `ios/config/prod/GoogleService-Info.plist`
4. Create `firebase.json` with `flutterfire configure`; the iOS build uses it to upload Crashlytics symbols.
5. For iOS push, upload an APNs key to the Firebase project.
6. App Check: the app sends an App Check token with every API request (`X-Firebase-AppCheck`, or `X-Firebase-AppCheck-Error` with a reason when it has none). In your Firebase project, register Play Integrity for the Android app (with your signing key's SHA-256) and App Attest for the iOS app. Debug builds, and Android `dev` builds, use the debug provider: register each install's debug token (printed in the device log) in that flavour's project. Requests still go out without a token; your server decides what to refuse.
7. Push registration: the app registers each phone by its Firebase Installation ID, sent as `fid` to `POST /api/devices/fcm/register/`, not by an FCM token. Your server must accept `fid` there and send pushes to it.

## 5. Sign-in

- **Email codes** need only your server (step 6).
- **Google:** in Google Cloud, create a web (server) OAuth client, an iOS client for your bundle ID, and an Android client with your package name and signing-key SHA-1. Put the web client ID in `.env` as `GOOGLE_SERVER_CLIENT_ID` and the iOS client ID as `GOOGLE_IOS_CLIENT_ID`. Replace Noa's reversed iOS client ID under `CFBundleURLSchemes` in `ios/Runner/Info.plist` with yours. Your server must accept tokens issued for your web client ID.
- **Apple:** with Sign in with Apple on your App ID, your server must accept tokens issued for your bundle ID.

## 6. Your server

Set your server in `.env`:

```
API_BASE_URL=https://api.example.com
MINIAPP_SHARE_BASE_URL=https://apps.example.com
```

Never put a token, key or password in `.env`: it is bundled into the app and anyone can read it.

Your server needs to provide:

- the REST API the app calls: sign-in, profile, map, posts, mini-apps, plans and more ([`API_CLIENT.md`](API_CLIENT.md) lists the endpoints);
- the realtime socket ([`PUSH_REALTIME.md`](PUSH_REALTIME.md));
- LiveKit voice sessions: a token endpoint and a LiveKit server with a voice agent that answers the user ([`VOICE_MODES.md`](VOICE_MODES.md)).

Brilliant Labs' servers are for the official Noa app only; there is no public access to them.

## 7. Mini-app share links (optional)

Shared mini-app links open the app through app links. Replace Noa's hosts in `android/app/src/main/AndroidManifest.xml` (intent filters) and in `ios/Runner/Runner.entitlements` / `RunnerRelease.entitlements` (`applinks:`) with your domain. Then host `apple-app-site-association` and `assetlinks.json` there for your team ID and signing key.

## 8. On-device AI

Noa runs its on-device models through TheStage AI's SDK. To do the same, use TheStage AI's public SDKs and a key from them; [`THESTAGE_SDK.md`](THESTAGE_SDK.md) explains what has to change. You can also use your own models or an API.

**Android:** the Gradle build includes Noa's model-pack modules (`android/ai_packs`), which are not in this repository. Remove those modules (the pack includes in `android/settings.gradle.kts` and `assetPacks` in `android/app/build.gradle.kts`), or add your own packs.

## 9. Map tiles

The map uses the public [OpenFreeMap](https://openfreemap.org) tile server. To use your own OpenMapTiles server, change the two URLs in `assets/map/noa_open_style.json`.

## 10. Run

```bash
fvm flutter run --flavor dev
fvm flutter analyze
fvm flutter test
```

Do not regenerate `ios/` or `android/` with `flutter create`: both hold the app's own native code.
