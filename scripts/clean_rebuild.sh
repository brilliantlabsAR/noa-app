#!/usr/bin/env bash
#
# Full clean + regenerate for Noa (codegen, Flutter, iOS SwiftPM fix-up, qlip_sdk symlinks).
# Run from repo root:
#   ./scripts/clean_rebuild.sh
#   ./scripts/clean_rebuild.sh --android-npu   # re-run the TheStage Android SDK setup
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
NOA_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export NOA_ROOT
cd "$NOA_ROOT"

# shellcheck source=scripts/_qlip_env.sh
source "$SCRIPT_DIR/_qlip_env.sh"
noa_use_pinned_flutter

RUN_ANDROID_NPU=false
for arg in "$@"; do
  case "$arg" in
    --android-npu)
      RUN_ANDROID_NPU=true
      ;;
    -h|--help)
      echo "Usage: ./scripts/clean_rebuild.sh [--android-npu]"
      echo ""
      echo "  --android-npu  Re-run setup_qlip_android.sh"
      echo ""
  echo "  Always runs: flutter clean, symlinks, pub get, build_runner,"
  echo "  fix_package_swift.sh, flutterfire_cli"
      exit 0
      ;;
    *)
      echo "[ERROR] Unknown argument: $arg"
      exit 1
      ;;
  esac
done

echo "==> Flutter clean..."
flutter clean

echo "==> Remove iOS CocoaPods artifacts..."
rm -rf ios/Pods ios/Podfile.lock ios/.symlinks \
  ios/Flutter/Flutter.framework ios/Flutter/Flutter.podspec

echo "==> qlip_sdk platform symlinks..."
"$SCRIPT_DIR/link_qlip_sdk_platforms.sh" || "$SCRIPT_DIR/link_qlip_sdk_platforms.sh" --ios-only

if [ "$RUN_ANDROID_NPU" = true ]; then
  echo "==> Android NPU (TheStage Android SDK setup)..."
  "$SCRIPT_DIR/setup_qlip_android.sh"
fi

echo "==> flutter pub get..."
if ! flutter pub get; then
  echo ""
  echo "[ERROR] flutter pub get failed (often a transient Git/network error cloning"
  echo "        brilliant_sdk from GitHub). Fix network/VPN, then run:"
  echo "          flutter pub get"
  echo "          dart run build_runner build --delete-conflicting-outputs"
  echo "          cd ios && ./fix_package_swift.sh"
  exit 1
fi

echo "==> Codegen (build_runner)..."
dart run build_runner build --delete-conflicting-outputs

qlip_run_ios_fixup
qlip_setup_flutterfire_cli

echo ""
echo "[OK] Clean rebuild complete."
echo "     Run: fvm flutter run --release"
echo "     Token: THESTAGE_API_TOKEN in secrets.android.json (--dart-define-from-file)"
echo "     Tip: first-time setup → ./scripts/setup_dev.sh [--android-npu]"
