#!/bin/zsh
# A copy of the Debug build for a visiting test (another app's session trying a round trip against Drömmer): the
# same program under a bundle id of its own, com.brattoo.drommer.debug.guest (SIBLINGS.md §1).
#
#   scripts/guest-copy.sh                      → prints the copy's path (build/guest/Drommer.app)
#   scripts/guest-copy.sh <source.app> <name>  → a copy of another Debug build (build/guest/<name>/Drommer.app)
#
# Drömmer is sandboxed, so the id gives the copy its own container (~/Library/Containers/com.brattoo.drommer.debug.guest):
# settings, saved windows, autosaved talks and Keychain items stay apart from the real app and the Debug build.
# Start it quietly, without restored windows and without keys, under the GUI lock, and stop it by its pid:
#   env -u OPENROUTER_API_KEY <path>/Contents/MacOS/Drommer -ApplePersistenceIgnoreState YES
# It takes the first free port of 9004, 9401–9419; GET /api/v1/status says app.bundleID, port and pid.
# Make the copy again after every rebuild. Afterwards: scripts/guest-clean.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="${1:-$PWD/build/dd/Build/Products/Debug/Drommer.app}"
OUT="$PWD/build/guest/${2:+$2/}Drommer.app"
[[ -d "$SRC" ]] || { echo "Build the app first (scripts/build.sh)." >&2; exit 1; }
for i in {1..150}; do [[ -d "$PWD/build/.building" ]] || break; sleep 2; done   # never copy a half-written build
mkdir -p "${OUT:h}"
if [[ -d "$OUT" ]]; then mv "$OUT" "$PWD/build/guest/old-$$.app"; fi   # replaced, not deleted in place
cp -R "$SRC" "$OUT"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.brattoo.drommer.debug.guest" "$OUT/Contents/Info.plist"
ENT="$PWD/build/guest/guest.entitlements"
codesign -d --entitlements - --xml "$SRC" 2>/dev/null > "$ENT"
[[ -s "$ENT" ]] || { echo "Couldn't read the Debug build's entitlements." >&2; exit 1; }
# Ad hoc, with the Debug build's own entitlements and nothing added.
codesign --force --sign - --entitlements "$ENT" "$OUT" >/dev/null 2>&1
codesign --verify "$OUT" 2>/dev/null || { echo "The copy's signature doesn't verify." >&2; exit 1; }
[[ "$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$OUT/Contents/Info.plist")" == com.brattoo.drommer.debug.guest ]] || exit 1
echo "$OUT"
