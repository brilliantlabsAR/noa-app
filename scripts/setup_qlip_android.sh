#!/usr/bin/env bash
#
# Bootstrap TheStage Android SDK native deps for Noa.
# Delegates to TheStageAI.AndroidSDK/scripts/setup.sh (AAR symlink, espeak-ng).
# SDK 0.6+ needs no Qualcomm QAIRT: the NPU runtime is inside TheStageCore.aar.
#
# Usage (from the repository root):
#   ./scripts/link_qlip_sdk_platforms.sh   # if packages/qlip_sdk symlinks missing
#   ./scripts/setup_qlip_android.sh
#   flutter pub get
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
NOA_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
ANDROID_SDK="$NOA_ROOT/../TheStageAI.AndroidSDK"

if [ ! -d "$ANDROID_SDK" ]; then
  echo "[ERROR] TheStageAI.AndroidSDK not found at $ANDROID_SDK"
  echo "Clone it beside this repository:"
  echo "  git clone git@github.com:TheStageAI/TheStageAI.AndroidSDK.git"
  exit 1
fi

echo "Running Android SDK setup from $ANDROID_SDK ..."
echo "(Ignore TOKEN / QLIP_API_TOKEN below — that is for Android SDK example apps only.)"
echo ""
(cd "$ANDROID_SDK" && ./scripts/setup.sh)

echo ""
echo "==> Link espeak-ng for Noa CMake (packages/qlip_sdk symlink path) ..."
"$SCRIPT_DIR/link_qlip_third_party.sh"
echo ""
echo "══════════════════════════════════════════════════════════════"
echo " Noa — next steps"
echo "══════════════════════════════════════════════════════════════"
echo ""
echo "  Noa reads the API token from --dart-define, not .env:"
echo ""
echo "    secrets.android.json  →  {\"THESTAGE_API_TOKEN\": \"your-token-here\"}"
echo ""
echo "  flutter run ... --dart-define-from-file=secrets.android.json   (debug only)"
echo "  (gitignored; never pass it to iOS builds. Release/profile builds use"
echo "  device keys and drop the token even if the file is passed.)"
echo ""
echo "  Then:"
echo "    flutter pub get"
echo "    flutter run --release    # physical Snapdragon + Halo for on-device VAS"
echo ""
echo "  Docs: docs/ON_DEVICE_MODELS.md"
echo "══════════════════════════════════════════════════════════════"
