#!/bin/sh
# Generates the Xcode project (not committed) and builds the app into build/dd.
#   scripts/build.sh            Debug (com.brattoo.drommer.debug)
#   scripts/build.sh Release
set -eu
cd "$(dirname "$0")/.."
config="${1:-Debug}"
xcodegen generate --quiet
xcodebuild -project Drommer.xcodeproj -scheme Drommer -configuration "$config" -derivedDataPath build/dd build 2>&1 \
  | grep -E "error:|warning:|BUILD (SUCCEEDED|FAILED)" | grep -v "appintentsmetadataprocessor" || true
test -d "build/dd/Build/Products/$config/Drommer.app"
echo "build/dd/Build/Products/$config/Drommer.app"
