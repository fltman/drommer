#!/bin/zsh
# The keyboard pass (2026-12-01): Tab reaches every control of every part of Drömmer that the Mac's keyboard setting
# gives it (with Full Keyboard Access on: every control; off, macOS's default: every text field and list, and the rest
# is listed), Return and Escape do each sheet's default and cancel, a sheet takes the focus when it opens and gives it back where
# it was when it closes. Run it again after any change to a window, a sheet or a control:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-keyboard.sh
#   UI_LANG=sv ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-keyboard.sh
#
# The Mac's own Full Keyboard Access setting is read, never changed: AppKit takes it from the global domain only (an
# -AppleKeyboardUIMode argument or the app's own domain doesn't reach it, tried 2026-12-01). Each key is the Debug build's `key-tab`/`key-return`/`key-escape`: an NSEvent the app
# sends itself, so nothing is typed system-wide. scripts/axkeywalk.swift walks a window's key loop and names every
# enabled control no Tab reached (toolbar items are listed apart: their commands are in the menus). Nothing leaves the
# Mac (the paid and chat stubs; the phone and SMS services on a closed local port); the microphone is never touched.
set -uo pipefail
cd "$(dirname "$0")/.."
LANG_="${UI_LANG:-en}"
OUT="$PWD/build/e2e-keyboard-$LANG_"
source scripts/e2e-common.zsh
[[ -x "$BIN/axkeywalk" ]] || { echo "Build the helper tools first: scripts/build-tools.sh (no $BIN/axkeywalk)" >&2; exit 1; }
cleanguest() { stopapp; sleep 1; scripts/guest-clean.sh >/dev/null 2>&1 || true; }
trap cleanguest EXIT INT TERM
unfunction TRAPZERR   # a finding is not an error here: every part is walked
tx() { awk -F'\t' -v k="$1" -v c=$([[ $LANG_ == sv ]] && echo 3 || echo 2) '$1 == k { print $c; exit }' scripts/strings.tsv; }
fails=0; n=0
ok() { echo "✔ $1"; }
bad() { echo "✘ $1"; fails=$((fails + 1)); }
dbg() { post /api/v1/debug/$1 '{"document": "'${D:-}'"}'; }
key() { idle; front; dbg key-$1 >/dev/null; sleep 0.5; }
sheet_up() { [[ "$(dbg key-state | j 'd["sheetOnMain"]')" == True ]]; }
focusnow() { "$BIN/axfocus" --pid "$PID" 2>/dev/null; }
# walk <name>: Tab round the focused window; every enabled control must be reached, and the loop must close.
walk() {
  idle; front; sleep 0.3
  n=$((n + 1))
  local file="$OUT/$(printf '%02d' $n)-$(echo "$1" | tr -c 'A-Za-z0-9' '-' | cut -c1-40).txt"
  if "$BIN/axkeywalk" --pid "$PID" --base "$BASE" "${WALK[@]}" > "$file" 2>&1; then ok "$1 ($(grep '^stops' "$file"))"
  else bad "$1 ($(grep '^stops' "$file" || tail -1 "$file")):"; grep -E '^(UNREACHED|axkeywalk)' "$file" | sed 's/^/    /'; fi
}
# sheet <name> <how to open…>: the focus before, the sheet opened, its first focus inside it, its loop walked.
BEFORE=""
sheet() {
  local name=$1; shift
  BEFORE=$(focusnow)
  "$@" >/dev/null; sleep 1.2
  sheet_up || { bad "$name didn't open"; return 1; }
  local first; first=$(focusnow)
  [[ "$(dbg key-state | j 'd["isSheet"]')" == True && "$first" != *"no element"* ]] \
    && ok "$name takes the focus: ${first#focus: }" || bad "$name doesn't take the focus: $first"
  walk "sheet: $name"
}
# reopen <name> <how to open…>: the same sheet again, only to try its other key.
reopen() {
  local name=$1; shift
  BEFORE=$(focusnow)
  "$@" >/dev/null; sleep 1.2
  sheet_up || { bad "$name didn't open again"; return 1; }
}
# closes <name> <key>: that key puts the sheet away, and the focus is back where it was before the sheet.
closes() {
  key $2; sleep 0.4
  if sheet_up; then
    bad "$(tx_key $2) doesn't close $1"
    # Closed by its button, so the rest of the pass isn't run on this sheet.
    for b in common.done common.close common.cancel; do press "$(tx $b)" >/dev/null 2>&1 && break; done; sleep 0.6
    sheet_up && { bad "$1 couldn't be closed; stopping"; exit 1; }
    return 1
  fi
  ok "$(tx_key $2) closes $1"
  local after; after=$(focusnow)
  [[ "$after" == "$BEFORE" ]] && ok "the focus is back after $1: ${after#focus: }" || bad "the focus after $1: ${after#focus: } (before it: ${BEFORE#focus: })"
}
tx_key() { case $1 in return) echo Return;; escape) echo Escape;; esac; }
closed_port() { python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()'; }
NOWHERE="http://127.0.0.1:$(closed_port)"
ARGS=(-DrommerTestPaidStub YES -DrommerTestChatStub YES -RelayOrigin "$NOWHERE" -DrommerTestSMSBridge "$NOWHERE/fetch")

idle
magick -size 1600x900 gradient:'#0b1a3a'-'#5b8cff' "$OUT/sky.png"
launch "${ARGS[@]}"
findport || { echo "no agent API" >&2; exit 1; }
D=$(post /api/v1/documents '{"name": "Invented Keyboard Talk"}' | j 'd["document"]["id"]')
A=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/sky.png" "$BASE/api/v1/documents/$D/media?name=sky.png" | j 'd["asset"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [
  {"op": "slide_add", "params": {"fields": {"title": "Invented Tea", "accent": "A talk made up for a test"}}},
  {"op": "slide_add", "params": {"fields": {"title": "The Sky", "media": {"kind": "image", "asset": "'$A'"}}}},
  {"op": "slide_add", "params": {"fields": {"title": "Which First?", "media": {"kind": "poll", "question": "Coffee or tea?", "options": ["Coffee", "Tea"]}}}}]}' >/dev/null
sleep 1.2
WALK=(); if [[ "$(dbg key-state | j 'd["fullKeyboardAccess"]')" == True ]]; then echo "Full Keyboard Access is on: every control is owed"
else WALK=(--text-and-lists); echo "Full Keyboard Access is off on this Mac: text fields and lists are owed, the rest is listed"; fi
dbg select-first >/dev/null; sleep 0.4

# The Studio and its inspector.
for tab in slide media notes language; do
  press "$(tx inspector.tab.$tab)" >/dev/null && walk "the Studio, inspector › $(tx inspector.tab.$tab)" || bad "the inspector's $tab tab didn't open"
done
press "$(tx inspector.part.chat)" >/dev/null; sleep 0.6
walk "the Studio with the chat"
press "$(tx inspector.part.slide)" >/dev/null; sleep 0.4
press "$(tx inspector.tab.media)" >/dev/null; sleep 0.4

# The sheets: Return and Escape, the focus in and back.
sheet "Generate Image" press "$(tx ai.generateImage)" && {
  key return; sheet_up && ok "Return doesn't start Generate Image (a paid call)" || bad "Return closed or started Generate Image"
  closes "Generate Image" escape; }
sheet "Talk Settings" menu "$(tx menu.file)" "$(tx cmd.talk.settings)" && closes "Talk Settings" escape
# Return in its title field (where the focus is) commits that field, as in every field of Drömmer; the sheet stays
# for Done, and Escape then closes it.
reopen "Talk Settings" menu "$(tx menu.file)" "$(tx cmd.talk.settings)" && {
  key return; sheet_up && ok "Return in Talk Settings' title field commits the field and leaves the sheet open" || bad "Return in Talk Settings' title field closed the sheet"
  closes "Talk Settings" escape; }
sheet "Share with Audience" menu "$(tx menu.file)" "$(tx cmd.file.share)" && closes "Share with Audience" escape
[[ "$(dbg mark-generated | j 'len(d["generated"])')" == 1 ]] || bad "the picture wasn't kept as generated"
sleep 0.4
sheet "Generated Pictures" press "$(tx generated.button)" && closes "Generated Pictures" escape
reopen "Generated Pictures" press "$(tx generated.button)" && closes "Generated Pictures" return

# The other windows.
menu "Drömmer" "$(tx menu.app.settings)" >/dev/null; sleep 1.2
for tab in Services Voice Material Relay; do
  press "$(tx settings.tab$tab)" >/dev/null && walk "Settings › $(tx settings.tab$tab)" || bad "Settings › $tab didn't open"
done
menu "$(tx menu.file)" "$(tx menu.file.close)" >/dev/null; sleep 0.6
menu "$(tx menu.slide)" "$(tx cmd.slide.saveToLibrary)" >/dev/null
menu "$(tx menu.window)" "$(tx cmd.library.show)" >/dev/null && { sleep 1.2; walk "the library with a slide"; }
menu "$(tx menu.file)" "$(tx menu.file.close)" >/dev/null; sleep 0.6
menu "$(tx menu.help)" "$(tx cmd.help.agentAccess)" >/dev/null && { sleep 1.2; walk "Agent Access"; }
key escape; [[ "$(dbg key-state | j 'd["key"]')" != "$(tx splash.windowTitle)" ]] && ok "Escape closes Agent Access" || { bad "Escape doesn't close Agent Access"; press "$(tx splash.close)" >/dev/null; }
menu "$(tx menu.view)" "$(tx cmd.app.palette)" >/dev/null && { sleep 1; walk "the command palette"; }
key escape; [[ "$(dbg key-state | j 'd["key"]')" == *"Invented Keyboard Talk"* ]] && ok "Escape puts the command palette away" || bad "Escape leaves the command palette: $(dbg key-state)"
[[ "$(dbg import-list | j 'len(d.get("talks", []))')" == 2 ]] && { sleep 1.2; walk "the import list"; } || bad "the import list didn't open"
menu "$(tx menu.file)" "$(tx menu.file.close)" >/dev/null; sleep 0.6

# Presenting: the preflight check's Return presents; the presenter window; the phone sheet's Escape.
sheet "the preflight check" menu "$(tx menu.play)" "$(tx cmd.present.start)" && {
  key return; sleep 2
  [[ "$(curl -s "$BASE/api/v1/presentation" | j 'd["presenting"]')" == True ]] && ok "Return in the preflight check presents" || bad "Return in the preflight check didn't present"; }
walk "the presenter window"
menu "$(tx menu.play)" "$(tx cmd.present.phone)" >/dev/null; sleep 2
if [[ "$(dbg key-state | j 'd["isSheet"]')" == True ]]; then
  walk "sheet: Connect Phone"
  key escape; [[ "$(dbg key-state | j 'd["isSheet"]')" == False ]] && ok "Escape closes Connect Phone" || { bad "Escape doesn't close Connect Phone"; press "$(tx common.done)" >/dev/null; }
else bad "Connect Phone didn't open"; fi

# Esc during the easter egg stops the egg, not the talk (2026-12-02, presenter-2's "Avbryt påskägget (Esc)").
for i in 1 2 3 4 5; do [[ "$(dbg key-state | j 'd["responder"]')" == *TextField* || "$(dbg key-state | j 'd["responder"]')" == *TextView* ]] || break; key tab; done
key 1; sleep 1
glitch() { curl -s "$BASE/api/v1/presentation" | j 'd.get("audience", {}).get("glitch"), d["presenting"]'; }
if [[ "$(glitch)" == "True True" ]]; then
  key escape; sleep 0.8
  [[ "$(glitch)" == "False True" ]] && ok "Esc stops the easter egg and the talk goes on" || bad "Esc during the easter egg: $(glitch) (glitch, presenting)"
else bad "1 didn't start the easter egg: $(glitch) (glitch, presenting); key state $(dbg key-state | tr -d '\n ')"; fi

# Continue the Talk after quitting mid-talk: walked, and Return continues.
quitapp >/dev/null
kill -0 "$PID" 2>/dev/null && { bad "the app didn't quit mid-talk"; exit 1; }
launch "${ARGS[@]}"; sleep 3
BASE=""; for p in 9004 {9401..9419}; do [[ "$(curl -s -m 0.3 "http://127.0.0.1:$p/api/v1/status")" == *"\"pid\" : $PID"* ]] && { BASE="http://127.0.0.1:$p"; break; }; done
[[ -n "$BASE" ]] || { bad "no agent API after the restart"; exit 1; }
walk "the Continue the Talk question"
D=""; key return; sleep 2
[[ "$(curl -s "$BASE/api/v1/presentation" | j 'd["presenting"]')" == True ]] && ok "Return continues the talk" || bad "Return didn't continue the talk"
menu "$(tx menu.play)" "$(tx cmd.present.stop)" >/dev/null; sleep 1

quitapp >/dev/null
cleanguest; echo "drömmer guest cleaned"
echo "Language: $LANG_. Each walk: $OUT."
if (( fails == 0 )); then echo "e2e-keyboard: all passed"; else echo "e2e-keyboard: $fails check(s) failed"; exit 1; fi
