#!/usr/bin/env bash
#
# Recreate qlip_sdk platform symlinks (ios/macos/android) inside packages/qlip_sdk.
# Run from repo root after cloning TheStageAI.AppleSDK (+ AndroidSDK for Android VAS).
#
# Usage:
#   ./scripts/link_qlip_sdk_platforms.sh            # ios + macos + android (both SDK repos)
#   ./scripts/link_qlip_sdk_platforms.sh --ios-only # ios + macos only (AppleSDK required)
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
NOA_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PLUGIN="$NOA_ROOT/packages/qlip_sdk"

IOS_ONLY=false
for arg in "$@"; do
  case "$arg" in
    --ios-only)
      IOS_ONLY=true
      ;;
    -h|--help)
      echo "Usage: ./scripts/link_qlip_sdk_platforms.sh [--ios-only]"
      exit 0
      ;;
    *)
      echo "[ERROR] Unknown argument: $arg"
      exit 1
      ;;
  esac
done

APPLE="$NOA_ROOT/../TheStageAI.AppleSDK/plugin/qlip_sdk"
ANDROID="$NOA_ROOT/../TheStageAI.AndroidSDK/plugin/qlip_sdk"

if [ ! -d "$APPLE" ]; then
  echo "[ERROR] Missing: $APPLE"
  echo "Clone TheStageAI.AppleSDK beside this repository."
  exit 1
fi

if [ "$IOS_ONLY" = false ] && [ ! -d "$ANDROID" ]; then
  echo "[ERROR] Missing: $ANDROID"
  echo "Clone TheStageAI.AndroidSDK beside this repository,"
  echo "or pass --ios-only if you only build for iOS."
  exit 1
fi

mkdir -p "$PLUGIN/lib"
ln -sf ../../../TheStageAI.AppleSDK/plugin/qlip_sdk/ios "$PLUGIN/ios"
ln -sf ../../../TheStageAI.AppleSDK/plugin/qlip_sdk/macos "$PLUGIN/macos"

if [ -d "$ANDROID" ]; then
  ln -sf ../../../TheStageAI.AndroidSDK/plugin/qlip_sdk/android "$PLUGIN/android"
  "$SCRIPT_DIR/link_qlip_third_party.sh" || true
elif [ "$IOS_ONLY" = false ]; then
  echo "[WARN] Android SDK not found — android symlink skipped"
fi

echo "[OK] Symlinks created under packages/qlip_sdk/"
ls -la "$PLUGIN" | grep -E 'ios|macos|android' || ls -la "$PLUGIN"
