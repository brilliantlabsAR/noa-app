#!/bin/bash
# Uploads dSYM symbols to Firebase Crashlytics (Release/Profile only).
# Debug builds skip — avoids blocking local dev when flutterfire_cli is missing
# or out of date with the current Dart SDK.

set -eo pipefail

# Configurations are flavoured (Debug-dev, Debug-prod, ...).
if [[ "${CONFIGURATION:-Debug}" == Debug* ]]; then
  echo "Skipping Crashlytics symbol upload for Debug builds."
  exit 0
fi

PUB_CACHE="${PUB_CACHE:-${HOME}/.pub-cache}"
FLUTTER_ROOT="${FLUTTER_ROOT:-}"
PATH="${PATH}:${FLUTTER_ROOT}/bin:${PUB_CACHE}/bin:${HOME}/.pub-cache/bin"

if ! command -v flutterfire >/dev/null 2>&1; then
  echo "warning: flutterfire CLI not found — skipping Crashlytics symbol upload."
  exit 0
fi

if [[ -z "${PODS_ROOT:-}" || ! -d "${PODS_ROOT}/FirebaseCrashlytics" ]]; then
  DERIVED_DATA_PATH="$(echo "${BUILD_ROOT}" | sed -E 's|(.*DerivedData/[^/]+).*|\1|')"
  PATH_TO_CRASHLYTICS_UPLOAD_SCRIPT="${DERIVED_DATA_PATH}/SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/run"
else
  PATH_TO_CRASHLYTICS_UPLOAD_SCRIPT="${PODS_ROOT}/FirebaseCrashlytics/run"
fi

if flutterfire upload-crashlytics-symbols \
  --upload-symbols-script-path="${PATH_TO_CRASHLYTICS_UPLOAD_SCRIPT}" \
  --platform=ios \
  --apple-project-path="${SRCROOT}" \
  --env-platform-name="${PLATFORM_NAME}" \
  --env-configuration="${CONFIGURATION}" \
  --env-project-dir="${PROJECT_DIR}" \
  --env-built-products-dir="${BUILT_PRODUCTS_DIR}" \
  --env-dwarf-dsym-folder-path="${DWARF_DSYM_FOLDER_PATH}" \
  --env-dwarf-dsym-file-name="${DWARF_DSYM_FILE_NAME}" \
  --env-infoplist-path="${INFOPLIST_PATH}" \
  --build-configuration="${CONFIGURATION}"; then
  exit 0
fi

echo "warning: Crashlytics symbol upload failed (non-fatal for local builds)."
exit 0
