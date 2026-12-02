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
# The built app reports the build settings' version (2026-12-02: Info.plist never read them, and every build said 1.0
# (1), found in the signed 0.9.0): CFBundleShortVersionString is MARKETING_VERSION, CFBundleVersion CURRENT_PROJECT_VERSION.
app="build/dd/Build/Products/$config/Drommer.app"
want_v=$(sed -n 's/^ *MARKETING_VERSION: "\(.*\)"/\1/p' project.yml | head -1)
want_b=$(sed -n 's/^ *CURRENT_PROJECT_VERSION: "\(.*\)"/\1/p' project.yml | head -1)
got_v=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist" 2>/dev/null)
got_b=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Contents/Info.plist" 2>/dev/null)
[ -n "$want_v" ] && [ "$got_v" = "$want_v" ] && [ "$got_b" = "$want_b" ] || { echo "the built app says $got_v ($got_b), project.yml $want_v ($want_b)" >&2; exit 1; }
echo "$app"
