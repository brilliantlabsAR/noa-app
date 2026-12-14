# Build flavours

Noa has two build flavours: `dev` and `prod`.

## 1. What it is

- A flavour picks which Firebase project the app reports to and a few
  tester-only switches. Both flavours talk to the server set in `.env`.
- `dev` is the default. A plain `fvm flutter run` or `fvm flutter build` with
  no `--flavor` is a `dev` build (`default-flavor: dev` in `pubspec.yaml`,
  `isDefault = true` on the `dev` flavour in `android/app/build.gradle.kts`).
- Both flavours use **one** bundle ID / applicationId, one app name and one
  icon. A phone holds only one Noa install. Store listings are shared.
- At runtime the flavour is `NoaEnvConstants.flavor`
  (`lib/core/constants/noa_env_constants.dart`), read from Flutter's
  `appFlavor`. `NoaEnvConstants.apiTarget` is `prod` only when the flavour is
  `prod`; it names the flavour in Developer tools and crash reports.

## 2. Differences

| | `dev` | `prod` |
|---|---|---|
| Default flavour | Yes | No |
| Firebase project | dev project | prod project (a separate project, see `firebase.json`) |
| Android Firebase file | `android/app/src/dev/google-services.json` | `android/app/src/prod/google-services.json` |
| iOS Firebase file | `ios/config/dev/GoogleService-Info.plist` | `ios/config/prod/GoogleService-Info.plist` |
| Xcode scheme | `dev` | `prod` |
| Xcode build configurations | `Debug-dev`, `Profile-dev`, `Release-dev` | `Debug-prod`, `Profile-prod`, `Release-prod` |
| Gradle variants | `devDebug`, `devProfile`, `devRelease` | `prodDebug`, `prodProfile`, `prodRelease` |
| Developer Mode can be unlocked in release | Yes | No (debug builds only) |
| Release log capture on by default | Yes | No |
| Posts demo mode available | Yes | Debug builds only |
| go_router debug log diagnostics | Yes | Debug builds only |

The same in both flavours:

- Bundle ID / applicationId (`PRODUCT_BUNDLE_IDENTIFIER` in
  `ios/Runner.xcodeproj/project.pbxproj`, `applicationId` in
  `android/app/build.gradle.kts`).
- App name "Brilliant Noa" (`INFOPLIST_KEY_CFBundleDisplayName`,
  `android:label` in `android/app/src/main/AndroidManifest.xml`).
- App icon (`ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`,
  `@mipmap/ic_launcher`).
- `.env`: the server URLs and the Google OAuth client IDs.
- Android release signing: both use the `release` signing config.
- iOS entitlements follow the build type, not the flavour:
  `Runner/Runner.entitlements` for Debug, `Runner/RunnerRelease.entitlements`
  for Profile and Release.

Sources for the runtime switches: `developerModeAllowedFor`
(`lib/core/providers/developer_mode_provider.dart`),
`UserPrefs.releaseLogCaptureDefaultFor` (`lib/core/utils/user_prefs.dart`),
`postsDemoAvailable` (`lib/features/posts/providers/posts_demo_mode_provider.dart`),
`debugLogDiagnostics` (`lib/core/router/router_config.dart`).

### Switching flavour on one phone

Because both flavours share a bundle ID, installing a `prod` build over a
`dev` build (or the reverse) keeps the old data. `ApiEnvironmentReset`
(`lib/services/auth/api_environment_reset.dart`) notices the flavour change at
startup. It signs the user out, clears local account caches and deletes the
FCM token.

Crashlytics gets the custom keys `flavor` and `api_env` (`lib/main.dart`).

## 3. Where each is configured

| What | File |
|------|------|
| Flavour list (Android) | `android/app/build.gradle.kts`: `flavorDimensions += "env"`, `productFlavors { create("dev"); create("prod") }` |
| Release signing (Android) | `android/app/build.gradle.kts`: `signingConfigs.release`, read from `android/key.properties` (gitignored) |
| Flavour per build configuration (iOS) | `ios/Flutter/{Debug,Profile,Release}-{dev,prod}.xcconfig` set `FLAVOR`. Debug includes `Debug.xcconfig`; Profile and Release include `Release.xcconfig`. |
| Schemes (iOS) | `ios/Runner.xcodeproj/xcshareddata/xcschemes/dev.xcscheme` and `prod.xcscheme`. Run and Test use `Debug-<flavour>`, Profile uses `Profile-<flavour>`, Archive uses `Release-<flavour>`. |
| Default flavour and env asset | `pubspec.yaml`: `default-flavor: dev`; `.env` bundled into every build |
| Server selection | `NoaEnvConstants.load()`, `apiBaseUrl`, `miniappShareBaseUrl` in `lib/core/constants/noa_env_constants.dart` |
| Env template | `.env.template` (copy to `.env`, which is gitignored) |
| Firebase map | `firebase.json`: one Android entry per flavour and one iOS entry per build configuration, each with its `fileOutput` path |
| Firebase files | `android/app/src/<flavour>/google-services.json`, `ios/config/<flavour>/GoogleService-Info.plist` |
| iOS Firebase copy | Runner build phase "Copy GoogleService-Info.plist" in `project.pbxproj`. It takes the flavour from the end of `CONFIGURATION` and fails the build if the file is missing. |

### How the server URL is chosen

`NoaEnvConstants.load()` loads `.env`. `apiBaseUrl` reads `API_BASE_URL`;
if that key is missing, it falls back to the older keys `DEV_API_BASE_URL` or
`PROD_API_BASE_URL`, picked by `apiTarget`. The share origin works the same
way with `MINIAPP_SHARE_BASE_URL`, `MINIAPP_SHARE_DEV_BASE_URL` and
`MINIAPP_SHARE_PROD_BASE_URL`.

### Secrets for debug runs

`.env` ships inside every build and anyone can read it. It holds only public
build config. The TheStage on-device model token is passed at build time
instead, and only debug builds read it (`kDebugMode` in
`NoaEnvConstants.theStageApiToken` and `theStageDevApiToken`):

- Android: `--dart-define-from-file=secrets.android.json` with key
  `THESTAGE_API_TOKEN`.
- iOS: `--dart-define-from-file=secrets.dev.json` with key
  `THESTAGE_DEV_API_TOKEN`.

`secrets*.json` is gitignored. Release and profile builds use device keys and
need no token.

## 4. Commands

The Flutter version is pinned in `.fvmrc`. Use `fvm flutter`.

```bash
# Run (dev is the default; --flavor dev is the same as no flag)
fvm flutter run --flavor dev
fvm flutter run --flavor dev --dart-define-from-file=secrets.dev.json      # iOS debug
fvm flutter run --flavor dev --dart-define-from-file=secrets.android.json  # Android debug
fvm flutter run --flavor prod

# Android release
fvm flutter build apk --release --flavor prod
fvm flutter build appbundle --release --flavor prod
# -> build/app/outputs/bundle/prodRelease/app-prod-release.aab

# iOS release
fvm flutter build ipa --release --flavor prod
```

iOS archive from Xcode: open `ios/Runner.xcworkspace`, pick the `prod` (or
`dev`) scheme, then Product > Archive. The scheme picks `Release-prod` (or
`Release-dev`), so the flavour comes from the scheme, not from the last
`flutter run`.

Run `fvm flutter clean` when the last build was the other flavour.

## 5. Store build check

Run it from the project root on the finished `.ipa`, `.aab` or `.apk` before
uploading.

### `scripts/scan_build_credentials.py`

```bash
python3 -I scripts/scan_build_credentials.py path/to/build.ipa [more ...] [--all]
```

It scans every file in the build (Dart AOT snapshot, `flutter_assets`,
plists, resources, native libraries). It also accepts a built `Runner.app`
folder. It fails when it finds:

1. Any value from the local `secrets*.json` files.
2. Credential patterns (`PATTERNS`): tokens, private keys, cloud, Git host,
   payment and AI provider keys, OAuth client secrets, bearer tokens, JWTs,
   map tile keys.
3. Google API keys that are not the project's own public Firebase keys.
4. A bundled `.env` key that is not on `PUBLIC_ENV_KEYS`.
5. Files that must never ship (`FORBIDDEN_NAMES`): `secrets*.json`,
   `key.properties`, keystores and signing keys.

It never prints a value. Play AI pack folders are skipped unless `--all` is
passed. Exit 0 = clean, 1 = found (do not upload), 2 = bad arguments.

## 6. How to test

Unit tests:

| Path | Covers |
|------|--------|
| `test/core/constants/noa_env_flavour_urls_test.dart` | URLs come from `API_BASE_URL` / `MINIAPP_SHARE_BASE_URL`; the older `DEV_` keys still work. |
| `test/core/providers/developer_mode_gate_test.dart` | `developerModeAllowedFor` per build type and flavour. |
| `test/core/utils/release_log_capture_default_test.dart` | `releaseLogCaptureDefaultFor` per flavour. |

```bash
fvm flutter test test/core/constants/noa_env_flavour_urls_test.dart
```

Manual checks:

1. Run each flavour. In Developer tools, the "Build" section shows "Flavor"
   and "Server" (`_buildBuildSection` in
   `lib/features/library/ui/pages/developer_tools_page.dart`).
2. Install a `prod` build over a `dev` build. The app should start signed out.

## 7. Related docs

- `README.md`: setup and the "Flavours" line.
- `scripts/README.md`: what each script does.
- `docs/ON_DEVICE_MODELS.md`: TheStage tokens and device keys.
- `docs/BILLING.md`: subscriptions.
