#!/bin/sh
# Generates the Xcode project (not committed) and builds the app into build/dd. Fails when the build fails.
#   scripts/build.sh            Debug (com.brattoo.drommer.debug)
#   scripts/build.sh Release
set -eu
cd "$(dirname "$0")/.."
config="${1:-Debug}"
xcodegen generate --quiet
log="build/xcodebuild-$config.log"
mkdir -p build
status=0
xcodebuild -project Drommer.xcodeproj -scheme Drommer -configuration "$config" -derivedDataPath build/dd build >"$log" 2>&1 || status=$?
grep -E "error:|warning:|BUILD (SUCCEEDED|FAILED)" "$log" | grep -v "appintentsmetadataprocessor" | sort -u || true
[ "$status" -eq 0 ] || { echo "build failed (full log: $log)" >&2; exit "$status"; }
echo "build/dd/Build/Products/$config/Drommer.app"
