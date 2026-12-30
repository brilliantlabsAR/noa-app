# Noa setup scripts

Run all commands from the **repository root**.

The scripts call `flutter` and `dart` from your `PATH`. Put the fvm SDK first
so they use the pinned version from `.fvmrc`:

```bash
fvm use
export PATH="$PWD/.fvm/flutter_sdk/bin:$PATH"
```

## Start here

| Goal | Command |
|------|---------|
| **First-time setup (most devs)** | `./scripts/setup_dev.sh` |
| **+ Android Snapdragon / NPU** | `./scripts/setup_dev.sh --all` |
| **After `fvm flutter pub get`** | `cd ios && ./fix_package_swift.sh` |
| **Broken codegen or stale build** | `./scripts/clean_rebuild.sh` |
| **Re-run Android SDK setup** | `./scripts/clean_rebuild.sh --android-npu` |

## Script map

```
setup_dev.sh                 ← main entry (use this)
├── link_qlip_sdk_platforms.sh   symlinks packages/qlip_sdk → sibling SDK repos
│   └── link_qlip_third_party.sh   espeak-ng for Android CMake (internal)
├── setup_qlip_android.sh        TheStageCore.aar + espeak-ng (Android VAS only)
├── flutter pub get
├── ios/fix_package_swift.sh     iOS 17 minimum for qlip_sdk SPM (required)
└── flutterfire_cli              activates it for Crashlytics symbol upload

clean_rebuild.sh             ← nuke + regenerate (not first-time setup)

_qlip_env.sh                   ← shared helpers (do not run directly)

check.sh                     ← "is it done?": analyze + tests (--quick = analyze only)
scan_build_credentials.py    ← before every upload: no token or key in the build

map/build_country_grid.py    ← rebuilds assets/map/noa_countries.bin
```

## What each script does

### `setup_dev.sh` (recommended)

1. Symlink `packages/qlip_sdk/{ios,macos,android}` to TheStage SDK repos  
2. Optional: run the Android SDK setup (`--android-npu` / `--all`) — links `TheStageCore.aar`, bootstraps espeak-ng  
3. `flutter pub get`  
4. **`ios/fix_package_swift.sh`** — raises the generated Flutter SPM package's iOS minimum to **17** (qlip_sdk requirement)  
5. Activates `flutterfire_cli` (Crashlytics symbol upload in release builds)

### `link_qlip_sdk_platforms.sh`

- **Requires:** `TheStageAI.AppleSDK` sibling repo  
- **Requires for Android:** `TheStageAI.AndroidSDK` (or use `--ios-only`)  
- **Does not:** run the Android SDK setup, `pub get`, or iOS fix

### `setup_qlip_android.sh` (Snapdragon only)

- Delegates to `TheStageAI.AndroidSDK/scripts/setup.sh`  
- Links `TheStageCore.aar` (TheStage Hexagon NPU runtime) into the plugin `libs/`  
- Bootstraps espeak-ng and links it for Noa  
- No env var needed. ONNX Runtime (CPU models) comes from Maven in `android/app/build.gradle.kts`  
- **Not needed** for iOS-only builds or Android builds without on-device speech

### `link_qlip_third_party.sh` (internal)

- Symlinks `third_party/espeak-ng-spm` for Android CMake  
- Called by `setup_qlip_android.sh` and platform link — **do not run alone** unless debugging espeak errors

### `clean_rebuild.sh`

- Full reset: `flutter clean`, leftover CocoaPods files, symlinks, pub get, build_runner, **fix_package_swift**  
- Optional `--android-npu` also re-runs the Android SDK setup

## Prerequisites

```text
Github/
├── <this repository>/
├── TheStageAI.AppleSDK/      ← required
└── TheStageAI.AndroidSDK/    ← Android VAS only
```

TheStage token (debug builds only): `secrets.android.json` → `{"THESTAGE_API_TOKEN": "..."}`, iOS `secrets.dev.json` → `{"THESTAGE_DEV_API_TOKEN": "..."}`, passed with `--dart-define-from-file`. Release and profile builds use device keys (no token).

**Android NPU:** no extra install or env var. The NPU runtime ships inside `TheStageCore.aar`. Supported: Snapdragon 8 Gen 2, 8 Gen 3, 8 Elite, 8 Elite Gen 5; other phones keep on-device listening and use cloud speech through LiveKit.

## Platform cheat sheet

| Platform | Scripts needed |
|----------|----------------|
| **iOS + Halo VAS** | `setup_dev.sh` (or link + pub get + fix_package_swift) |
| **Android without on-device speech** | `link_qlip_sdk_platforms.sh` + pub get |
| **Android Snapdragon VAS** | `setup_dev.sh --all` |
| **iOS-only clone** | `setup_dev.sh --ios-only` |

See also: `README.md` § Scripts, `docs/ON_DEVICE_AI.md` § 6 (Build setup)
