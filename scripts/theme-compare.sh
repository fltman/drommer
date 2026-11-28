#!/bin/zsh
# Before and after the series' look, side by side, one picture per window (before left, after right), from
# build/e2e-theme (scripts/e2e-theme.sh), with Glimmer's and Jämmer's main windows from their own published site
# pictures for comparison (no new pictures of the other apps). Writes to the folder given (default
# $TMPDIR/drommer-theme) with a LÄS-MIG.md.
set -euo pipefail
cd "$(dirname "$0")/.."
DEST=${1:-${TMPDIR:-/tmp}/drommer-theme}
# Glimmer's published screens, from its folder beside this one (GLIMMER_DIR to point elsewhere).
GLIMMER_DIR=${GLIMMER_DIR:-${0:A:h}/../../glimmer-native}
SUFFIX=${2:-}   # "2" for the second round (the siblings' shape): <window>-fore-efter2.png beside the first round's
mkdir -p "$DEST"
B=build/e2e-theme/before A=build/e2e-theme/after L=build/e2e-theme/light
made=()
for w in studio library palette splash preflight presenter; do
  if [[ -f $B/$w.png && -f $A/$w.png ]]; then
    magick $B/$w.png $A/$w.png -resize x900 -background '#808080' -splice 24x0 +append -resize 2400x\> "$DEST/$w-fore-efter$SUFFIX.png"
    made+=$w
  fi
done
for f in studio-chat studio-narrow; do [[ -f $A/$f.png ]] && magick $A/$f.png -resize 1600x\> "$DEST/$f$SUFFIX.png" && made+=$f; done
for f in settings-light talk-settings-light; do [[ -f $L/$f.png ]] && magick $L/$f.png -resize 1400x\> "$DEST/$f.png" && made+=$f; done
[[ -f $GLIMMER_DIR/site/screens/main-window.webp ]] && magick $GLIMMER_DIR/site/screens/main-window.webp -resize 1600x\> "$DEST/jamfor-glimmer.png" && made+=glimmer
[[ -f ~/Projekt/jammer-native/site/screens/hero.webp ]] && magick ~/Projekt/jammer-native/site/screens/hero.webp -resize 1600x\> "$DEST/jamfor-jammer.png" && made+=jammer
cat > "$DEST/LÄS-MIG.md" <<'MD'
# Drömmer före och efter seriens utseende

Varje bild `*-fore-efter.png` visar samma påhittade föredrag i samma fönster: **till vänster före**, **till höger
efter** (commit 4330c2e och dca7f93). Bara Drömmers egna fönster.

- `studio` – föredragsfönstret (slidelistan, duken, inspektören)
- `library` – slidebiblioteket
- `palette` – ⌘K, kommandopaletten
- `splash` – rutan med raden till agenter
- `preflight` – frågan före presentationen (ett ark: följer systemets ljust/mörkt)
- `presenter` – talarfönstret

`settings-light.png` och `talk-settings-light.png`: Inställningar och ett ark i ljust läge (en provkopia med
`-DrommerTestAppearance aqua`; Macens egen inställning rördes inte). De mörka fönstren förblir mörka.

`jamfor-glimmer.png` och `jamfor-jammer.png` är syskonens huvudfönster ur deras egna publicerade sajtbilder, för
jämförelse; inga nya bilder togs av dem.

Det som ändrats: mörka ytor och tecken som i Glimmer och Jämmer (the-apps THEME.md), Nattblå #5B8CFF för text,
ikoner, ramar och markering, en mörkare blå #3D6BE0 för fyllda knappar med vit text (vit på Nattblå når bara
3,2 : 1), chips för Inspektör/Chatt, statusrader med symbol och färg. Scenen och utskicket behåller föredragets
egen design.
MD
echo "made: ${made[*]}"; echo "folder: $DEST"
