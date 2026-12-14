#!/bin/bash
# Fix the auto-generated Package.swift iOS minimum platform version.
# Flutter generates it at its own default (13.0 before Flutter 3.47, 15.0 since)
# and raises it to the Runner deployment target (17.0) during `flutter build`.
# qlip_sdk requires 17.0, so run this after `flutter pub get` when building
# from Xcode directly.

PACKAGE_SWIFT="$(dirname "$0")/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Package.swift"

if [ ! -f "$PACKAGE_SWIFT" ]; then
  echo "Package.swift not found at: $PACKAGE_SWIFT"
  echo "Run 'flutter pub get' first."
  exit 1
fi

sed -i '' -E 's/\.iOS\("[0-9.]+"\)/.iOS("17.0")/' "$PACKAGE_SWIFT"
echo "✅ Patched Package.swift: iOS minimum → 17.0"

# Runner AecBridge.swift imports TheStageCore via SPM — it must be a package
# product, not only an internal binary target.
QLIP_PACKAGE_SWIFT="$(cd "$(dirname "$0")/.." && pwd)/packages/qlip_sdk/ios/qlip_sdk/Package.swift"
if [ -f "$QLIP_PACKAGE_SWIFT" ]; then
  # Match exported SPM product only — binaryTarget also uses name: "TheStageCore".
  if ! grep -q '\.library(name: "TheStageCore"' "$QLIP_PACKAGE_SWIFT"; then
    sed -i '' '/\.library(name: "qlip-sdk", targets: \["qlip_sdk"\]),/a\
        .library(name: "TheStageCore", targets: ["TheStageCore"]),
' "$QLIP_PACKAGE_SWIFT"
    echo "✅ Patched qlip_sdk Package.swift: exported TheStageCore product"
  else
    echo "✅ qlip_sdk Package.swift already exports TheStageCore"
  fi
else
  echo "⚠️  qlip_sdk Package.swift not found at: $QLIP_PACKAGE_SWIFT"
  echo "    Run scripts/setup_dev.sh to link TheStageAI.AppleSDK."
fi
