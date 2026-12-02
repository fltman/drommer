#!/bin/zsh
# The accessibility pass (2026-12-01, after Glimmer's): the-apps/tools/axaudit --strict on every part of Drömmer with
# content in it, and the app must survive being read each time. The states: the Studio with an invented talk, the
# chat with a conversation, the inspector's four tabs, Generate Image, Generated Pictures, Talk Settings, Share with
# Audience, the library with a slide in it, Settings' four tabs, Agent Access, the command palette, the presenter-2
# import list, the preflight check, the presenter window with the stage in a window, the phone sheet, every menu, and
# the Continue the Talk question after quitting mid-talk. English titles of menus and buttons
# are checked for Title Case at the end (scripts/check-title-case.py, from what the running app names them).
#
# Nothing leaves the Mac: no key (the paid stub keeps placeholders in memory and answers every AI request locally;
# the chat runs on the scripted test model), and the phone and SMS services point at a local port nothing listens on.
# The microphone and Listen are never touched. In the guest copy, about three minutes per language:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-a11y.sh
#   UI_LANG=sv ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-a11y.sh
#
# The contrast run (2026-12-01): CONTRAST=darkAqua also measures every text in every state as drawn
# (scripts/axcontrast.swift: the app's own windows pictured, WCAG 2.1 ratios). Drömmer is always dark since 2026-12-02
# (Anders), so dark is the one appearance there is; the Mac's own setting is never touched. The stage is the talk's own
# design and is left out.
# The same run gives the test app a purple system accent of its own (-AppleAccentColor 5, the argument domain; the Mac's
# setting is never touched) and fails where that purple shows: Drömmer's accent holds whatever the user chose (Anders,
# 2026-12-01). The windows measured go onto a contact sheet, $OUT/contact-sheet.png.
#   CONTRAST=darkAqua ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-a11y.sh
set -uo pipefail
cd "$(dirname "$0")/.."
LANG_="${UI_LANG:-en}"
CONTRAST="${CONTRAST:-}"
[[ -z "$CONTRAST" || "$CONTRAST" == darkAqua ]] || { echo "CONTRAST is darkAqua (Drömmer is always dark since 2026-12-02)" >&2; exit 2; }
OUT="$PWD/build/e2e-a11y-$LANG_${CONTRAST:+-$CONTRAST}"
source scripts/e2e-common.zsh
[[ -x "$BIN/axtitles" ]] || { echo "Build the helper tools first: scripts/build-tools.sh (no $BIN/axtitles)" >&2; exit 1; }
[[ -z "$CONTRAST" || -x "$BIN/axcontrast" ]] || { echo "Build the helper tools first: scripts/build-tools.sh (no $BIN/axcontrast)" >&2; exit 1; }
AUDIT="$TOOLS/axaudit/axaudit"
[[ -x "$AUDIT" ]] || { echo "no axaudit at $AUDIT (the-apps/tools/axaudit/build.sh)" >&2; exit 1; }
cleanguest() { stopapp; sleep 1; scripts/guest-clean.sh >/dev/null 2>&1 || true; }
trap cleanguest EXIT INT TERM
unfunction TRAPZERR   # a finding is not an error here: every state is read, and the app stays up between them
# The app's words in the copy's language, from the string table the catalogue is made from.
tx() { awk -F'\t' -v k="$1" -v c=$([[ $LANG_ == sv ]] && echo 3 || echo 2) '$1 == k { print $c; exit }' scripts/strings.tsv; }
fails=0; n=0
TITLES="$OUT/titles.txt"; : > "$TITLES"
DARK_SEEN=0
ok() { echo "✔ $1"; }
bad() { echo "✘ $1"; fails=$((fails + 1)); }
# state <name> [seconds]: audits every window of the app as it is now, reads the titles, and checks the app survived.
state() {
  sleep "${2:-1}"
  n=$((n + 1))
  local file="$OUT/$(printf '%02d' $n)-$(echo "$1" | tr -c 'A-Za-z0-9' '-' | cut -c1-40).txt" code=0
  "$AUDIT" --pid "$PID" --strict --all > "$file" 2>&1 || code=$?
  kill -0 "$PID" 2>/dev/null || { bad "$1: the app is gone after being read"; exit 1; }
  "$BIN/axtitles" "$PID" >> "$TITLES" 2>/dev/null
  # Every text field has a title or a label (axaudit passes one without: Talk Settings' Title, Subtitle and Speaker had
  # none, 2026-12-02), so VoiceOver can say it and Voice Control can find it by name.
  local nameless; nameless=$("$BIN/axtitles" --fields "$PID" 2>/dev/null)
  if [[ -n "$nameless" ]]; then bad "$1: a text field without a title or label:"; echo "$nameless" | sed 's/^/    /'; fi
  if (( code == 0 )); then ok "$1 ($(tail -1 "$file"))"
  else bad "$1:"; grep -E "^(UNNAMED|WEAK|OPAQUE|VALUE|SILENT|SAMEID)" "$file" | sed 's/^/    /'; fi
  # Every window that is open now is dark (Anders, 2026-12-02: always dark, sheets and questions too).
  local light; light=$(dbg appearances | j '", ".join(w["title"] or "(untitled)" for w in d["windows"] if not w["dark"])')
  [[ -z "$light" ]] && DARK_SEEN=$((DARK_SEEN + 1)) || bad "$1: not dark: $light"
  # An if, not &&: as the last line, a run without CONTRAST would return 1 and every caller's || would say "didn't
  # open" after a pass (2026-12-02).
  if [[ -n "$CONTRAST" ]]; then contrast "$1"; fi
  return 0
}
# contrast <name>: every text of every window but the stage, measured as drawn in this appearance; the window measured
# goes onto the run's contact sheet ($OUT/contact-sheet.png).
SHEET=()
contrast() {
  local said
  front
  local code=0 pic
  said=$("$BIN/axcontrast" --pid "$PID" --out "$OUT" --prefix "contrast-$(printf '%02d' $n)-" --skip-window "${$(tx stage.windowTitle)%%\%@}" --foreign 953d96 2>&1) || code=$?
  pic=$(echo "$said" | sed -n 's/^PICTURE //p')
  [[ -n "$pic" ]] && SHEET+=("$1=$pic")
  if (( code == 0 )); then ok "contrast, $1: ${said##*$'\n'}"
  else bad "contrast, $1: ${said##*$'\n'}"; echo "$said" | grep -E '^(BELOW|FOREIGN)' | sed 's/^/    /'; fi
}
dbg() { post /api/v1/debug/$1 '{"document": "'$D'"}'; }
# slide_menu_back <after what>: once a sheet is gone, the talk's Slide › Save Slide to Library (a slide is chosen)
# reads as on within 2 s. Once (2026-12-01) it read off 0.6 s after a sheet closed and could not be made again in 45
# tries (on after about 40 ms each time), so the pass keeps the menu path and, should it happen again, says what the
# app had then: its key window, first responder and the command's target (the Debug-only menu-state).
slide_menu_back() {
  for i in {1..40}; do
    "$TOOLS/safemenu/safemenu" --pid "$PID" --check "$(tx menu.slide)" "$(tx cmd.slide.saveToLibrary)" >/dev/null 2>&1 && return 0
    sleep 0.05
  done
  bad "Slide › Save Slide to Library still off 2 s after $1, with a slide chosen: $(dbg menu-state | tr -d '\n ')"
}
closed_port() { python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()'; }
NOWHERE="http://127.0.0.1:$(closed_port)"

idle
magick -size 1600x900 gradient:'#0b1a3a'-'#5b8cff' "$OUT/sky.png"
magick -size 1600x900 gradient:'#3a1a0b'-'#ffb35b' "$OUT/dawn.png"
# The contrast run's app also has a purple system accent of its own (the argument domain: the Mac's setting is never
# touched), and axcontrast fails on that purple wherever it shows: Drömmer's accent must hold whatever the user chose.
LOOK=(); [[ -n "$CONTRAST" ]] && LOOK=(-AppleAccentColor 5 -AppleHighlightColor "0.968627 0.831373 1.000000 Purple")
launch -DrommerTestPaidStub YES -DrommerTestChatStub YES -RelayOrigin "$NOWHERE" -DrommerTestSMSBridge "$NOWHERE/fetch" "${LOOK[@]}"
findport || { echo "no agent API" >&2; exit 1; }
D=$(post /api/v1/documents '{"name": "Invented Accessibility Talk"}' | j 'd["document"]["id"]')
A=$(curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/sky.png" "$BASE/api/v1/documents/$D/media?name=sky.png" | j 'd["asset"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [
  {"op": "slide_add", "params": {"fields": {"title": "Invented Tea", "accent": "A talk made up for a test"}}},
  {"op": "slide_add", "params": {"fields": {"title": "The Sky", "media": {"kind": "image", "asset": "'$A'"}}}},
  {"op": "slide_add", "params": {"fields": {"title": "Which First?", "media": {"kind": "poll", "question": "Coffee or tea?", "options": ["Coffee", "Tea"]}}}}]}' >/dev/null
sleep 1.2

# The Studio and its parts.
state "the Studio with three slides"
press "$(tx inspector.part.chat)" >/dev/null
setfield chatField "Add a slide about invented tea." --no-confirm >/dev/null; sleep 0.3
press "$(tx chat.send)" >/dev/null
state "the chat with a request, a change and an answer" 3
press "$(tx inspector.part.slide)" >/dev/null
for tab in slide media notes language; do
  press "$(tx inspector.tab.$tab)" >/dev/null && state "the inspector's $(tx inspector.tab.$tab) tab" 0.8 || bad "the inspector's $tab tab didn't open"
done
press "$(tx inspector.tab.media)" >/dev/null; sleep 0.4
press "$(tx ai.generateImage)" >/dev/null && state "sheet: Generate Image" 1 || bad "Generate Image didn't open"
press "$(tx common.cancel)" >/dev/null; slide_menu_back "Generate Image was cancelled"
# Generated Pictures: both pictures (one on a slide, one on none) kept as Generate Image keeps its own (Debug only, no
# call), so the sheet shows a used and an unused one and Remove Unused… is on.
curl -s -X POST $H -H 'Content-Type: image/png' --data-binary @"$OUT/dawn.png" "$BASE/api/v1/documents/$D/media?name=dawn.png" >/dev/null
[[ "$(dbg mark-generated | j 'len(d["generated"])')" == 2 ]] || bad "the two pictures weren't kept as generated"
sleep 0.4
press "$(tx generated.button)" >/dev/null && state "sheet: Generated Pictures, one used and one not" 1.2 || bad "Generated Pictures didn't open"
press "$(tx common.done)" >/dev/null; slide_menu_back "Generated Pictures closed"

# The sheets from the File menu.
menu "$(tx menu.file)" "$(tx cmd.talk.settings)" >/dev/null && state "sheet: Talk Settings" 1.2 || bad "Talk Settings didn't open"
press "$(tx common.done)" >/dev/null; slide_menu_back "Talk Settings closed"
menu "$(tx menu.file)" "$(tx cmd.file.share)" >/dev/null && state "sheet: Share with Audience" 1.2 || bad "Share didn't open"
press "$(tx common.close)" >/dev/null; slide_menu_back "Share closed"
# View › Slide Overview (2026-12-02): read, then the first slide moved one later with its arrow, and back with undo.
ORDER() { curl -s "$BASE/api/v1/documents/$D" | j '[s["content"]["title"] for s in d["document"]["talk"]["slides"]]'; }
BEFORE=$(ORDER)
menu "$(tx menu.view)" "$(tx cmd.view.overview)" >/dev/null && state "sheet: Slide Overview" 1.5 || bad "Slide Overview didn't open"
press "overviewLater1" >/dev/null; sleep 0.6
AFTER=$(ORDER)
[[ "$AFTER" != "$BEFORE" ]] && ok "Slide Overview's arrow moved the first slide later ($AFTER)" || bad "Slide Overview's arrow moved nothing ($AFTER)"
press "$(tx common.done)" >/dev/null; slide_menu_back "Slide Overview closed"
# The order put back for the states below (the poll's step), through the API.
IDS=($(curl -s "$BASE/api/v1/documents/$D" | j '" ".join(s["id"] for s in d["document"]["talk"]["slides"][:2])'))
post /api/v1/documents/$D/steps '{"steps": [{"op": "slide_move", "params": {"id": "'${IDS[2]}'", "before": "'${IDS[1]}'"}}]}' >/dev/null
[[ "$(ORDER)" == "$BEFORE" ]] || bad "the order didn't come back after Slide Overview: $(ORDER)"

# The library, with a slide saved to it.
menu "$(tx menu.slide)" "$(tx cmd.slide.saveToLibrary)" >/dev/null || bad "Slide › Save Slide to Library didn't run"
[[ "$(curl -s "$BASE/api/v1/library" | j 'len(d["slides"])')" == 1 ]] && ok "Slide › Save Slide to Library saved the chosen slide" || bad "the library has no slide after Slide › Save Slide to Library"
menu "$(tx menu.window)" "$(tx cmd.library.show)" >/dev/null && state "the library with a slide" 1.2 || bad "the library didn't open"
menu "$(tx menu.file)" "$(tx menu.file.close)" >/dev/null; sleep 0.6

# Settings, each tab.
menu "Drömmer" "$(tx menu.app.settings)" >/dev/null; sleep 1.2
for tab in Services Voice Material Relay; do
  press "$(tx settings.tab$tab)" >/dev/null && state "Settings › $(tx settings.tab$tab)" 1 || bad "Settings › $tab didn't open"
done
# Settings › Relay's Test Connection against the closed port the relay address points at (2026-12-02): it says plainly
# that nothing answered, and the state is read again with that line in it.
press "relayTest" >/dev/null && { sleep 2; state "Settings › Relay, tested: nothing answers" 0.5; said=$("$BIN/axvalue" "$PID" relayStatus); [[ "$said" == *"$(tx relay.unreachable | cut -c1-24)"* ]] && ok "Test Connection says nothing answered at the closed port: $said" || bad "Test Connection didn't say that nothing answered"; } || bad "Settings › Relay has no Test Connection"
menu "$(tx menu.file)" "$(tx menu.file.close)" >/dev/null; sleep 0.6

# Agent Access and the command palette.
menu "$(tx menu.help)" "$(tx cmd.help.agentAccess)" >/dev/null && state "Agent Access" 1.2 || bad "Agent Access didn't open"
press "$(tx splash.close)" >/dev/null; sleep 0.6
menu "$(tx menu.view)" "$(tx cmd.app.palette)" >/dev/null && state "the command palette" 1 || bad "the command palette didn't open"
# The chosen slide (the chat's, no picture) is told what it lacks, not to select a slide (found by this pass).
grep -q "“$(tx cmd.media.editInGlimmer)”  value=\"$(tx palette.unavailable), $(tx reason.needImage)\"" "$OUT/$(printf '%02d' $n)-"*.txt \
  && ok "the palette's Edit in Glimmer says the slide needs a picture" || bad "the palette's Edit in Glimmer: $(grep "“$(tx cmd.media.editInGlimmer)”" "$OUT/$(printf '%02d' $n)-"*.txt)"
menu "$(tx menu.view)" "$(tx cmd.app.palette)" >/dev/null; sleep 0.6   # the same item puts it away

# The presenter-2 import list, on an invented folder the Debug build writes to its own temporary folder (the open
# panel before it is the system's, in another process: never pressed in).
[[ "$(dbg import-list | j 'len(d.get("talks", []))')" == 2 ]] && state "the import list (two invented presenter-2 talks)" 1.2 || bad "the import list didn't open: $(dbg import-list)"
menu "$(tx menu.file)" "$(tx menu.file.close)" >/dev/null
for i in {1..40}; do "$TOOLS/safemenu/safemenu" --pid "$PID" --check "$(tx menu.play)" "$(tx cmd.present.start)" >/dev/null 2>&1 && break; sleep 0.05; done
"$TOOLS/safemenu/safemenu" --pid "$PID" --check "$(tx menu.play)" "$(tx cmd.present.start)" >/dev/null 2>&1 \
  && ok "Play › Present is on again once the import list is closed" \
  || bad "Play › Present still off 2 s after the import list closed: $(dbg menu-state | tr -d '\n ')"

# Every menu, walked: each item named.
code=0; "$AUDIT" --pid "$PID" --menus --strict > "$OUT/menus.txt" 2>&1 || code=$?
(( code == 0 )) && ok "the menus, walked ($(tail -1 "$OUT/menus.txt"))" || { bad "the menus:"; grep -E "^(UNNAMED|WEAK|OPAQUE|VALUE|SILENT|SAMEID)" "$OUT/menus.txt" | sed 's/^/    /'; }
# The manual's shortcuts page (English) against the menus as the app has them (scripts/check-shortcuts.py).
if [[ $LANG_ == en ]]; then
  dbg menu-shortcuts > "$OUT/shortcuts.json"
  if report=$(python3 -I scripts/check-shortcuts.py site/manual/14-keyboard-shortcuts.md "$OUT/shortcuts.json"); then ok "$report"
  else echo "$report" | sed 's/^/    /'; bad "the manual's shortcuts page differs from the menus (above)"; fi
fi

# Presenting: the preflight check, the presenter window with the stage in a window, the phone sheet.
menu "$(tx menu.play)" "$(tx cmd.present.start)" >/dev/null && state "sheet: the preflight check" 1.5 || bad "the preflight check didn't open"
press preflightPresent >/dev/null; sleep 2.5
state "the presenter window and the stage, on the first slide"
# VoiceOver follows the talk, whatever moves it: the presenter's Next button, then an agent (Allow Agent Control on).
said() { post /api/v1/debug/announced '{}' | j 'd["text"]'; }
step_words() { python3 -I -c 'import sys; print(sys.argv[1].replace("%1$lld", sys.argv[2]).replace("%2$lld", sys.argv[3]).replace("%3$@", sys.argv[4]))' "$(tx presenter.sayStep)" "$@"; }
press "$(tx presenter.nextButton)" >/dev/null; sleep 0.6
[[ "$(said)" == "$(step_words 2 4 "The Sky")" ]] && ok "VoiceOver hears the step after Next: $(said)" || bad "VoiceOver heard “$(said)” after Next"
dbg agent-control-on >/dev/null
curl -s -X POST $H -H 'Content-Type: application/json' -d '{"command": "next"}' "$BASE/api/v1/presentation/commands" >/dev/null; sleep 0.6
[[ "$(said)" == "$(step_words 3 4 "Which First?") "?* ]] && ok "VoiceOver hears the step an agent moved to: $(said)" || bad "VoiceOver heard “$(said)” after an agent's next"
state "the presenter window and the stage, on the poll" 1.5
menu "$(tx menu.play)" "$(tx cmd.present.phone)" >/dev/null && state "sheet: Connect Phone (its service out of reach)" 2.5 || bad "the phone sheet didn't open"
press "$(tx common.done)" >/dev/null; sleep 0.6

# Continue the Talk: quitting mid-talk keeps the journal, and the next start asks. Start Over clears it again.
quitapp >/dev/null
kill -0 "$PID" 2>/dev/null && { bad "the app didn't quit mid-talk"; exit 1; }
launch -DrommerTestPaidStub YES -DrommerTestChatStub YES -RelayOrigin "$NOWHERE" -DrommerTestSMSBridge "$NOWHERE/fetch" "${LOOK[@]}"
sleep 3
state "the Continue the Talk question" 0.5
press "$(tx continue.startOver)" >/dev/null || bad "Start Over couldn't be pressed"
findport || { echo "no agent API after the restart" >&2; exit 1; }
[[ "$(curl -s "$BASE/api/v1/presentation" | j 'd["presenting"]')" == False ]] && ok "Start Over left nothing on the stage" || bad "presenting after Start Over"

if [[ $LANG_ == en ]]; then
  if report=$(python3 -I scripts/check-title-case.py "$TITLES"); then ok "$report"; else echo "$report" | sed 's/^/    /'; bad "buttons or menu items not in Title Case (above)"; fi
fi
quitapp >/dev/null
cleanguest; echo "drömmer guest cleaned"
echo "Language: $LANG_. Each state's full read: $OUT."
(( ${#SHEET} )) && "$BIN/contactsheet" --out "$OUT/contact-sheet.png" --columns 4 "${SHEET[@]}" >/dev/null && echo "contact sheet: $OUT/contact-sheet.png"
(( DARK_SEEN > 10 )) && ok "every window was dark in all $DARK_SEEN states read" || bad "only $DARK_SEEN states were seen dark"
if (( fails == 0 )); then echo "e2e-a11y: all passed"; else echo "e2e-a11y: $fails check(s) failed"; exit 1; fi
