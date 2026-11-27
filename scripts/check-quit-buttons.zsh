#!/bin/zsh
# "Delete Copy" and "Delete and Quit" are pressed at Quit only in the guest copy (scripts/e2e-quit-buttons.zsh). Run by scripts/test.sh.
set -u
source "${0:h}/e2e-quit-buttons.zsh"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
app() {  # app <path> <bundle id>: a stand-in app folder with only its Info.plist
  mkdir -p "$1/Contents"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string $2" "$1/Contents/Info.plist" >/dev/null
}
app "$tmp/build/guest/Drommer.app" com.brattoo.drommer.debug.guest
app "$tmp/build/guest-wrong/build/guest/Drommer.app" com.brattoo.drommer.debug
app "$tmp/build/dd/Build/Products/Debug/Drommer.app" com.brattoo.drommer.debug
app "$tmp/Applications/Drommer.app" com.brattoo.drommer.debug.guest
fail=0
has() { quit_buttons "$1" | grep -qxE "Delete Copy|Delete and Quit|Radera kopia|Radera och avsluta"; }
has "$tmp/build/guest/Drommer.app" || { echo "FAIL: the guest copy may delete its unsaved duplicate"; fail=1; }
has "$tmp/build/guest-wrong/build/guest/Drommer.app" && { echo "FAIL: Delete Copy for a guest path with the Debug build's id"; fail=1; }
has "$tmp/build/dd/Build/Products/Debug/Drommer.app" && { echo "FAIL: Delete Copy in the Debug build"; fail=1; }
has "$tmp/Applications/Drommer.app" && { echo "FAIL: Delete Copy outside build/guest"; fail=1; }
quit_buttons "$tmp/build/dd/Build/Products/Debug/Drommer.app" | grep -qx "Don't Save" || { echo "FAIL: the plain buttons are gone"; fail=1; }
quit_buttons "$tmp/build/guest/Drommer.app" | grep -qx "Delete and Quit" || { echo "FAIL: the guest copy can't quit past several unsaved talks"; fail=1; }
(( fail )) && exit 1
echo "check-quit-buttons: Delete Copy and Delete and Quit only in the guest copy"
