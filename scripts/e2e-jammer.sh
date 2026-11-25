#!/bin/zsh
# Film captions from Jämmer's whole-file route (9e16384) against Jämmer's GUEST, started and cleaned by Jämmer's own
# session (never by this script); Drömmer's guest copy talks only to guests. Invented speech (macOS `say`) on a still
# picture, nothing of anyone's. Inspector › Media › Transcribe with Jämmer: the footer shows the job with Stop, the
# captions arrive; then Transcribe Again, stopped from the footer: Jämmer's job ends. Pictures of the two apps' own
# windows only. Under the GUI lock, Anders idle 90 s:
#   ~/Projekt/the-apps/tools/with-gui-lock.sh drommer -- scripts/e2e-jammer.sh <jämmer guest pid> <jämmer guest port>
set -euo pipefail
cd "$(dirname "$0")/.."
JPID=${1:?give the Jämmer guest pid}; JPORT=${2:?give the Jämmer guest port}
ps -o command= -p $JPID | grep -q "Jammer.app\|Jämmer.app" || { echo "pid $JPID isn't Jämmer" >&2; exit 1; }
curl -s -m 2 "http://127.0.0.1:$JPORT/api/v1/status" | python3 -I -c 'import json,sys; d=json.load(sys.stdin); a=d["app"]; print("jämmer:", a["bundleID"], d.get("pid")); assert a["bundleID"].endswith(".debug.guest")'
APP=$(scripts/guest-copy.sh)
OUT="$PWD/build/e2e-jammer"
source scripts/e2e-common.zsh
idle
jshot() { local keep=$PID; PID=$JPID; shot "$1" "$2"; PID=$keep; }
jstatus() { curl -s -m 2 "http://127.0.0.1:$JPORT/api/v1/status" | python3 -I -c 'import json,sys; d=json.load(sys.stdin); print("jämmer jobs:", json.dumps(d.get("jobs", d.get("runningJobs"))))' || true; }

# 25 s of invented speech on a still picture: an H.264 film with AAC sound.
say -v Alva -o "$OUT/speech.aiff" "Välkomna allihop. Det här är en påhittad film med tal, gjord för att prova textningen. Jämmer lyssnar på ljudet och Drömmer visar orden på scenen. Tack för att ni tittar."
magick -size 1280x720 gradient:'#0b1a3a'-'#5b8cff' "$OUT/still.png"
ffmpeg -loglevel error -loop 1 -i "$OUT/still.png" -i "$OUT/speech.aiff" -c:v libx264 -tune stillimage -pix_fmt yuv420p -c:a aac -b:a 128k -shortest "$OUT/film.mp4"
echo "film: $(( $(stat -f %z "$OUT/film.mp4") / 1024 )) KB"

launch; findport || { echo "no agent API" >&2; exit 1; }
curl -s "$BASE/api/v1/status" | j '"drömmer:", d["app"]["bundleID"], d["pid"]'
D=$(post /api/v1/documents '{"name": "Invented Captions Talk"}' | j 'd["document"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [{"op": "talk_set", "params": {"spokenLanguage": "sv"}}]}' >/dev/null || true
A=$(curl -s -X POST $H -H 'Content-Type: video/mp4' --data-binary @"$OUT/film.mp4" "$BASE/api/v1/documents/$D/media?name=film.mp4" | j 'd["asset"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [{"op": "slide_add", "params": {"fields": {"title": "A film", "media": {"kind": "video", "asset": "'$A'", "autoplay": true}}}}]}' >/dev/null
cues() { curl -s "$BASE/api/v1/documents/$D" | j 'next((len(a.get("captions", {}).get("cues", [])) for a in d["document"]["talk"]["assets"] if a["id"] == "'$A'"), 0)'; }
jstatus

press "Media"; sleep 0.5
press "captionsTranscribe"; sleep 1.5
shot drommer-working.png "Invented Captions Talk"
jshot jammer-working.png ""
for i in {1..60}; do [[ "$(cues)" != "0" ]] && break; sleep 0.5; done
N=$(cues); [[ "$N" != "0" ]] && echo "captions came back: $N cues" || { echo "no captions came back" >&2; shot drommer-failed.png "Invented Captions Talk"; quitapp; exit 1; }
curl -s "$BASE/api/v1/documents/$D" | j '"track:", d["document"]["talk"]["slides"][0]["content"].get("captionTrack"), "| first cue:", next(a["captions"]["cues"][0]["text"] for a in d["document"]["talk"]["assets"] if a["id"] == "'$A'")'
shot drommer-captions.png "Invented Captions Talk"
jstatus

# Again, stopped from the footer while Jämmer works: the job ends there and the captions stay as they were.
press "captionsTranscribe"; sleep 1.2
press "jobStop"; sleep 1.5
shot drommer-stopped.png "Invented Captions Talk"
[[ "$(cues)" == "$N" ]] && echo "stopped: the captions are unchanged ($N cues)"
jstatus

quitapp
scripts/guest-clean.sh >/dev/null && echo "drömmer guest cleaned"
echo "e2e-jammer: done"
