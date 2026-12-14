#!/usr/bin/env bash
#
# Systematic first-time / refresh setup for Noa on-device AI (qlip_sdk).
#
# From repo root:
#   ./scripts/setup_dev.sh              # all developers: symlinks + pub get + iOS fix
#   ./scripts/setup_dev.sh --android-npu   # + TheStage Android SDK setup (Android VAS)
#   ./scripts/setup_dev.sh --all           # same as default + --android-npu
#   ./scripts/setup_dev.sh --ios-only      # skip Android SDK requirement for symlinks
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
NOA_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export NOA_ROOT

# shellcheck source=scripts/_qlip_env.sh
source "$SCRIPT_DIR/_qlip_env.sh"

RUN_IOS=true
RUN_ANDROID_NPU=false
IOS_ONLY=false

usage() {
  cat <<EOF
Usage: ./scripts/setup_dev.sh [OPTIONS]

  Default (no flags): pinned Flutter (fvm) → .env files → Firebase check →
  link qlip_sdk → flutter pub get → fix_package_swift.sh → flutterfire_cli

Options:
  --android-npu   Run the TheStage Android SDK setup (Snapdragon on-device VAS)
  --all           Symlinks + pub get + iOS fix + Android NPU
  --ios-only      Symlink ios/macos only (AppleSDK required; AndroidSDK optional)
  -h, --help      Show this help

Prerequisites:
  • fvm (https://fvm.app); the script installs and links the Flutter in .fvmrc
  • Clone TheStageAI.AppleSDK beside this repository (always)
  • Clone TheStageAI.AndroidSDK (Android VAS / --android-npu)
  • .env: created from .env.template when missing; fill in the values
    (docs/SETUP.md)
  • Firebase config per flavour (README "Your own build")
  • TheStage tokens (debug runs only) in secrets.android.json / secrets.dev.json

Typical flows:
  iOS + Halo VAS:
    ./scripts/setup_dev.sh
    fvm flutter run --release

  Android Snapdragon + Halo VAS:
    ./scripts/setup_dev.sh --all
    fvm flutter run --release

  After flutter pub get (any time):
    cd ios && ./fix_package_swift.sh

  Full clean rebuild:
    ./scripts/clean_rebuild.sh [--android-npu]

Docs: README.md § Scripts, docs/ON_DEVICE_MODELS.md §20
EOF
}

for arg in "$@"; do
  case "$arg" in
    --android-npu)
      RUN_ANDROID_NPU=true
      ;;
    --all)
      RUN_ANDROID_NPU=true
      ;;
    --ios-only)
      IOS_ONLY=true
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "[ERROR] Unknown argument: $arg"
      usage
      exit 1
      ;;
  esac
done

echo "══════════════════════════════════════════════════════════════"
echo " Noa developer setup"
echo "══════════════════════════════════════════════════════════════"
echo ""

echo "==> Flutter pinned in .fvmrc (fvm)..."
if ! command -v fvm >/dev/null 2>&1; then
  echo "[ERROR] fvm not found. Install it (https://fvm.app), then re-run."
  exit 1
fi
FLUTTER_PIN="$(sed -n 's/.*"flutter"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$NOA_ROOT/.fvmrc")"
if [ -z "$FLUTTER_PIN" ]; then
  echo "[ERROR] No Flutter version in .fvmrc"
  exit 1
fi
(cd "$NOA_ROOT" && fvm use "$FLUTTER_PIN" --skip-pub-get)
noa_use_pinned_flutter

echo "==> Build config (.env)..."
if [ ! -f "$NOA_ROOT/.env" ]; then
  cp "$NOA_ROOT/.env.template" "$NOA_ROOT/.env"
  echo "[NEW] .env from .env.template: set your server and Google sign-in client ids"
else
  echo "[OK] .env present"
fi

echo "==> Firebase config per flavour..."
for f in android/app/src/dev/google-services.json \
         android/app/src/prod/google-services.json \
         ios/config/dev/GoogleService-Info.plist \
         ios/config/prod/GoogleService-Info.plist; do
  if [ ! -f "$NOA_ROOT/$f" ]; then
    echo "[WARN] Missing $f: builds need it (README \"Your own build\")"
  fi
done

if [ "$IOS_ONLY" = true ]; then
  echo "==> qlip_sdk symlinks (iOS/macOS only)..."
  "$SCRIPT_DIR/link_qlip_sdk_platforms.sh" --ios-only
else
  echo "==> qlip_sdk symlinks (ios + macos + android)..."
  "$SCRIPT_DIR/link_qlip_sdk_platforms.sh"
fi

if [ "$RUN_ANDROID_NPU" = true ]; then
  if qlip_android_npu_ready; then
    echo "[OK] Android SDK already set up ($(qlip_android_aar))"
  else
    echo "==> Android NPU (TheStage Android SDK setup)..."
    "$SCRIPT_DIR/setup_qlip_android.sh"
    if ! qlip_android_npu_ready; then
      echo "[ERROR] setup finished but TheStageCore.aar is still not linked"
      exit 1
    fi
  fi
fi

echo "==> flutter pub get..."
(cd "$NOA_ROOT" && flutter pub get)

if [ "$RUN_IOS" = true ]; then
  qlip_run_ios_fixup
  qlip_setup_flutterfire_cli
fi

echo ""
echo "══════════════════════════════════════════════════════════════"
echo " [OK] Setup complete"
echo "══════════════════════════════════════════════════════════════"
echo ""
echo "  Token: THESTAGE_API_TOKEN in secrets.android.json (--dart-define-from-file)"
echo "  Run:   fvm flutter run --release"
echo ""
if [ "$RUN_ANDROID_NPU" = false ]; then
  echo "  Android on-device VAS: re-run with --android-npu"
fi
echo "  After every flutter pub get: cd ios && ./fix_package_swift.sh"
echo ""
