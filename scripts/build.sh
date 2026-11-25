#!/bin/sh
# Generates the Xcode project (not committed) and builds the app into build/dd. Fails when the build fails.
#   scripts/build.sh            Debug (com.brattoo.drommer.debug)
#   scripts/build.sh Release
set -eu
# One heavy build or test suite at a time across the series' sessions: the series' build lock (the-apps
# tools/with-build-lock.sh), taken here so no caller can forget it. Take it before the GUI lock, never inside it.
if [ -z "${DROMMER_BUILD_LOCKED:-}" ] && [ -x "$HOME/Projekt/the-apps/tools/with-build-lock.sh" ]; then
  DROMMER_BUILD_LOCKED=1 exec "$HOME/Projekt/the-apps/tools/with-build-lock.sh" drommer-native-1a --wait 1800 -- "$0" "$@"
fi
cd "$(dirname "$0")/.."
config="${1:-Debug}"
xcodegen generate --quiet
log="build/xcodebuild-$config.log"
mkdir -p build
# While the app is being built, no test copies it (2026-11-25: a phase 5 run launched the app while a build was
# writing it, and its menu came up wrong). build/.building is the marker; tests wait for it to go.
until mkdir build/.building 2>/dev/null; do sleep 2; done
trap 'rmdir build/.building 2>/dev/null' EXIT INT TERM
status=0
xcodebuild -project Drommer.xcodeproj -scheme Drommer -configuration "$config" -derivedDataPath build/dd build >"$log" 2>&1 || status=$?
grep -E "error:|warning:|BUILD (SUCCEEDED|FAILED)" "$log" | grep -v "appintentsmetadataprocessor" | sort -u || true
[ "$status" -eq 0 ] || { echo "build failed (full log: $log)" >&2; exit "$status"; }
echo "build/dd/Build/Products/$config/Drommer.app"
