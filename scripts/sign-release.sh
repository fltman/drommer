#!/bin/zsh
# A Release build signed with a Developer ID, ready for notarization (PLAN §7, Release step 3; modeled on Jämmer's
# sign-release.sh). It signs with Anders's identity, so it runs only on his yes in the session's own window. Nothing
# is uploaded here (that is scripts/notarize-release.sh, asked of him each time).
#
#   DROMMER_SIGN_ID="Developer ID Application: …" scripts/sign-release.sh
#
# Steps: a Release build (signed by Xcode with the identity, the hardened runtime and a secure timestamp); the app
# signed again with its own entitlements, without get-task-allow (Apple won't notarize a program that has it); then
# checked: codesign --verify --deep --strict, every program in the bundle signed by the team with the hardened
# runtime, no get-task-allow anywhere, the test hooks absent (scripts/check-release-binary.sh), and what Gatekeeper
# would say ("rejected … Unnotarized" until notarized). Sparkle's nested programs are signed first, from the inside out,
# as Jämmer's script does.
set -eu
# One heavy build at a time across the series' sessions (the build lock), taken here so no caller can forget it.
if [ -z "${DROMMER_BUILD_LOCKED:-}" ] && [ -x "$HOME/Projekt/the-apps/tools/with-build-lock.sh" ]; then
  DROMMER_BUILD_LOCKED=1 exec "$HOME/Projekt/the-apps/tools/with-build-lock.sh" drommer-native-1a --wait 3600 -- "$0" "$@"
fi
cd "$(dirname "$0")/.."
[[ -w . && -d .git ]] || { echo "sign-release: the project folder isn't there or isn't writable (a disk not mounted?)" >&2; exit 1; }
id="${DROMMER_SIGN_ID:?name the Developer ID identity: DROMMER_SIGN_ID=\"Developer ID Application: …\"}"
team="$(print -r -- "$id" | sed -n 's/.*(\([A-Z0-9]*\))$/\1/p')"
[[ -n "$team" ]] || { echo "sign-release: the identity's name doesn't end with its team id in brackets" >&2; exit 1; }
out=build/release-signed
log="$out/build.log"
mkdir -p "$out"
xcodegen generate --quiet
echo "sign-release: building Release, signed by $id"
xcodebuild -project Drommer.xcodeproj -scheme Drommer -configuration Release -derivedDataPath "$out/dd" \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$id" DEVELOPMENT_TEAM="$team" CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  OTHER_CODE_SIGN_FLAGS="--timestamp --options runtime" build > "$log" 2>&1 || { tail -20 "$log"; echo "sign-release: the build failed ($log)" >&2; exit 1; }
app="$out/dd/Build/Products/Release/Drommer.app"
sign() { codesign --force --sign "$id" --options runtime --timestamp "$@"; }
# Sparkle, from the inside out, as its documentation asks for Developer ID distribution and as Jämmer signs it ("Sandboxing
# and code signing": the Downloader keeps its own entitlements).
fw="$app/Contents/Frameworks/Sparkle.framework/Versions/B"
[[ -d "$fw" ]] || { echo "sign-release: no Sparkle in the build (scripts/fetch-sparkle.sh first)" >&2; exit 1; }
sign "$fw/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$fw/XPCServices/Downloader.xpc"
sign "$fw/Autoupdate"
sign "$fw/Updater.app"
sign "$app/Contents/Frameworks/Sparkle.framework"
# Anything else nested (none today), from the inside out.
while IFS= read -r f; do sign "$f"; done < <(find "$app/Contents/Frameworks" "$app/Contents/PlugIns" -maxdepth 1 \( -name "*.framework" -o -name "*.dylib" -o -name "*.appex" -o -name "*.xpc" \) ! -name "Sparkle.framework" 2>/dev/null | sort -r)
# The app over everything, with the entitlements Xcode gave it, minus get-task-allow.
ent="$out/entitlements.plist"
codesign -d --entitlements :- "$app" > "$ent" 2>/dev/null
/usr/libexec/PlistBuddy -c "Delete :com.apple.security.get-task-allow" "$ent" 2>/dev/null || true
sign --entitlements "$ent" "$app"
echo "sign-release: checking"
codesign --verify --deep --strict --verbose=2 "$app" 2>&1 | tail -3
codesign -dvv "$app" 2>&1 | grep -E "^Authority=|^TeamIdentifier=|^Timestamp=|flags=" | head -6
bad=0
while IFS= read -r f; do
  info="$(codesign -dvv "$f" 2>&1)"
  if ! print -r -- "$info" | grep -q "TeamIdentifier=$team" || ! print -r -- "$info" | grep -q "runtime"; then echo "  not signed for release: ${f#$app/}"; bad=1; fi
  if codesign -d --entitlements - --xml "$f" 2>/dev/null | grep -q "get-task-allow"; then echo "  get-task-allow in ${f#$app/}: Apple won't notarize it"; bad=1; fi
done < <(find "$app" -type f -perm -u+x -exec sh -c 'file -b "$1" | grep -q Mach-O && echo "$1"' _ {} \;)
[[ $bad == 0 ]] && echo "sign-release: every program in the bundle is signed by $team with the hardened runtime, none with get-task-allow"
zsh scripts/check-release-binary.sh "$app" || bad=1
echo "sign-release: Gatekeeper says (before notarization):"
spctl --assess --type execute --verbose=2 "$app" 2>&1 | tail -2
echo "sign-release: $app"
exit $bad
