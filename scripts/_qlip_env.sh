#!/usr/bin/env bash
#
# Shared helpers for Noa qlip_sdk / on-device AI setup scripts.
# Source from other scripts — do not run directly.
#
# shellcheck shell=bash

if [ -n "${_QLIP_ENV_LOADED:-}" ]; then
  return 0 2>/dev/null || exit 0
fi
_QLIP_ENV_LOADED=1

_qlip_script_dir() {
  cd "$(dirname "${BASH_SOURCE[1]}")" && pwd
}

qlip_noa_root() {
  if [ -n "${NOA_ROOT:-}" ]; then
    echo "$NOA_ROOT"
    return 0
  fi
  local dir
  dir="$(_qlip_script_dir)"
  echo "$(cd "$dir/.." && pwd)"
}

# Puts the fvm-pinned Flutter (.fvm/flutter_sdk, from `fvm use`) first on
# PATH so the bare `flutter` / `dart` calls below use the pinned version.
noa_use_pinned_flutter() {
  local sdk_bin
  sdk_bin="$(qlip_noa_root)/.fvm/flutter_sdk/bin"
  if [ -x "$sdk_bin/flutter" ]; then
    export PATH="$sdk_bin:$PATH"
  else
    echo "[WARN] .fvm/flutter_sdk not found: using flutter from PATH ($(command -v flutter || echo none))"
  fi
}

qlip_plugin_android() {
  echo "$(qlip_noa_root)/packages/qlip_sdk/android"
}

# Android NPU setup is done when TheStageCore.aar (SDK 0.6+: NPU runtime
# included, no Qualcomm QAIRT) is linked into the plugin by the SDK's
# scripts/setup.sh.
qlip_android_aar() {
  echo "$(qlip_plugin_android)/libs/TheStageCore.aar"
}

qlip_android_npu_ready() {
  [ -f "$(qlip_android_aar)" ]
}

qlip_run_ios_fixup() {
  local root ios_dir
  root="$(qlip_noa_root)"
  ios_dir="$root/ios"
  if [ ! -f "$ios_dir/fix_package_swift.sh" ]; then
    echo "[ERROR] Missing $ios_dir/fix_package_swift.sh"
    return 1
  fi
  echo "==> iOS qlip_sdk SPM fix (fix_package_swift.sh)..."
  (cd "$ios_dir" && ./fix_package_swift.sh)
}

# Crashlytics dSYM upload on Release/Profile builds (Xcode runs ios/scripts/upload_crashlytics_symbols.sh).
qlip_setup_flutterfire_cli() {
  if ! command -v dart >/dev/null 2>&1; then
    echo "[WARN] dart not on PATH — skipping flutterfire_cli"
    return 0
  fi
  echo "==> flutterfire_cli (Release Crashlytics symbol upload)..."
  if dart pub global activate flutterfire_cli; then
    echo "[OK] flutterfire_cli ready (~/.pub-cache/bin/flutterfire)"
  else
    echo "[WARN] flutterfire_cli activation failed — Release symbol upload may be skipped"
  fi
}
