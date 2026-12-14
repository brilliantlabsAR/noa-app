#!/usr/bin/env bash
#
# Symlink espeak-ng sources into this repository's third_party/ so qlip_sdk
# CMake can find them. The Android plugin is symlinked under packages/qlip_sdk,
# so CMake resolves ../../../../../../third_party relative to Noa root — not
# TheStageAI.AndroidSDK/third_party where setup.sh clones espeak-ng.
#
# Run automatically from setup_qlip_android.sh and link_qlip_sdk_platforms.sh.
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
NOA_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
ANDROID_SDK="$NOA_ROOT/../TheStageAI.AndroidSDK"
ESPEAK_SRC="$ANDROID_SDK/third_party/espeak-ng-spm"
ESPEAK_LINK="$NOA_ROOT/third_party/espeak-ng-spm"

if [ ! -d "$ANDROID_SDK" ]; then
  echo "[WARN] TheStageAI.AndroidSDK not found — skipping third_party symlink"
  exit 0
fi

if [ ! -d "$ESPEAK_SRC/Sources/libespeak-ng" ]; then
  echo "[WARN] espeak-ng not bootstrapped in Android SDK."
  echo "       Run: ./scripts/setup_qlip_android.sh"
  exit 0
fi

mkdir -p "$NOA_ROOT/third_party"
ln -sfn "../../TheStageAI.AndroidSDK/third_party/espeak-ng-spm" "$ESPEAK_LINK"

if [ ! -f "$ESPEAK_LINK/Sources/libespeak-ng/_repo/src/libespeak-ng/speech.c" ]; then
  echo "[ERROR] espeak-ng symlink broken at $ESPEAK_LINK"
  exit 1
fi

echo "[OK] third_party/espeak-ng-spm → TheStageAI.AndroidSDK/third_party/espeak-ng-spm"
