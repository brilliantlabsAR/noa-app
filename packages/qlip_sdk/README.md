# qlip_sdk (Noa vendored plugin)

Cross-platform Flutter plugin for TheStage on-device AI, vendored inside the Noa app.

Native platform folders are **symlinks** to sibling SDK repos (not duplicated in git):

| Folder | Source |
|--------|--------|
| `ios/` | `../TheStageAI.AppleSDK/plugin/qlip_sdk/ios` |
| `macos/` | `../TheStageAI.AppleSDK/plugin/qlip_sdk/macos` |
| `android/` | `../TheStageAI.AndroidSDK/plugin/qlip_sdk/android` |

## First-time setup

From **repo root** (not this folder):

```bash
./scripts/setup_dev.sh              # symlinks + pub get + fix_package_swift.sh
./scripts/setup_dev.sh --all        # + Qualcomm QAIRT (Android on-device VAS)
```

After any standalone `flutter pub get`, run `cd ios && ./fix_package_swift.sh`.

Full script map: [`scripts/README.md`](../../scripts/README.md).
