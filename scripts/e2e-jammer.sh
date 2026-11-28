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
# However it ends, Drömmer's guest is quit and cleaned (Jämmer's guest is Jämmer's to clean).
cleanguest() { stopapp; sleep 1; scripts/guest-clean.sh >/dev/null 2>&1 || true; }
trap cleanguest EXIT INT TERM
TRAPZERR() { cleanguest; }
idle

# DROMMER_FILM=1 DROMMER_FILM_LINE=<line.mp3>: the series film's section 7 (the-apps film/PLAN.md): the "Agents at Work"
# talk on its own look (dark, the ocean background, 1440×860), a film designed from the talk's art with the line as its
# sound (an ElevenLabs voice the coordinator made; never `say`), Transcribe with Jämmer from the window, the captions
# turned on, and the stage showing them over the film. Pictures: the job in the footer, the Studio, three stage frames.
if (( ${DROMMER_FILM:-0} )); then
  LINE=${DROMMER_FILM_LINE:?give the line: DROMMER_FILM_LINE=<mp3>}
  [[ -f "$LINE" ]] || { echo "no line at $LINE" >&2; exit 1; }
  python3 -I scripts/film-art/make-art.py "${OUT}-art" >/dev/null
  # Three pictures for the line's three sentences, each slowly closer, crossfaded, the line as the sound (12.9 s).
  # The chart moves up 108 px (its empty bottom strip mirrored below, so the background runs on): the stage's caption
  # sat on its bar labels.
  zp() { print -r -- "[$1]scale=1920:1080,zoompan=z='min(zoom+0.0005,1.05)':d=1:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s=1920x1080:fps=30[$2]"; }
  ffmpeg -loglevel error -y -framerate 30 -loop 1 -t 4.8 -i "${OUT}-art/chart.png" -framerate 30 -loop 1 -t 5.0 -i "${OUT}-art/handover.png" \
    -framerate 30 -loop 1 -t 4.3 -i "${OUT}-art/closing.png" -i "$LINE" \
    -filter_complex "[0:v]split[c0][c1];[c0]crop=1920:972:0:108[ct];[c1]crop=1920:108:0:972,vflip[cb];[ct][cb]vstack[chart];$(zp chart a);$(zp 1 b);$(zp 2 c);[a][b]xfade=transition=fade:duration=0.6:offset=4.2[ab];[ab][c]xfade=transition=fade:duration=0.6:offset=8.6[v]" \
    -map "[v]" -map 3:a -c:v libx264 -pix_fmt yuv420p -r 30 -c:a aac -b:a 160k -shortest "$OUT/film.mp4"
  echo "film: $(( $(stat -f %z "$OUT/film.mp4") / 1024 )) KB, $(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT/film.mp4") s"
  launch -DrommerTestAppearance darkAqua; findport || { echo "no agent API" >&2; exit 1; }
  front
  D=$(post /api/v1/documents '{"name": "Agents at Work"}' | j 'd["document"]["id"]')
  post /api/v1/documents/$D/steps '{"steps": [{"op": "talk_set", "params": {"title": "Agents at Work", "duration": 20, "spokenLanguage": "en", "language": "en"}},
    {"op": "appearance_set", "params": {"background": "ocean", "intensity": 70}}]}' >/dev/null
  A=$(curl -s -X POST $H -H 'Content-Type: video/mp4' --data-binary @"$OUT/film.mp4" "$BASE/api/v1/documents/$D/media?name=hours.mp4" | j 'd["asset"]["id"]')
  S=$(post /api/v1/documents/$D/steps '{"steps": [{"op": "slide_add", "params": {"fields": {"title": "Where the hours went", "media": {"kind": "video", "asset": "'$A'", "autoplay": true}, "fullscreenMedia": true, "showTitle": false, "notes": ["Let the film run; the captions come from Jämmer."]}}}]}' | j 'd["applied"][0]["id"]')
  "$BIN/axresize" "$PID" "Agents at Work" 1440 860; sleep 1
  cues() { curl -s "$BASE/api/v1/documents/$D" | j 'next((len(a.get("captions", {}).get("cues", [])) for a in d["document"]["talk"]["assets"] if a["id"] == "'$A'"), 0)'; }
  jrunning() { curl -s -m 1 "http://127.0.0.1:$JPORT/api/v1/status" | python3 -I -c 'import json,sys; print(len(json.load(sys.stdin).get("jobs") or []))' 2>/dev/null || echo 0; }
  # Transcribe with Jämmer, from the window: the job in the footer while Jämmer listens.
  press "Media"; sleep 0.5
  press "captionsTranscribe"
  for i in {1..100}; do [[ "$(jrunning)" != 0 ]] && break; sleep 0.1; done
  sleep 0.6; shot jammer-working.png "Agents at Work"
  for i in {1..120}; do [[ "$(cues)" != 0 ]] && break; sleep 0.5; done
  N=$(cues); [[ "$N" != 0 ]] && echo "captions from Jämmer: $N cues" || { echo "no captions came" >&2; exit 1; }
  # Kept beside the pictures: Jämmer's own cues, so one stage picture can be retaken without a new Jämmer slot.
  curl -s "$BASE/api/v1/documents/$D" | j 'json.dumps(next(a["captions"] for a in d["document"]["talk"]["assets"] if a["id"] == "'$A'"), ensure_ascii=False)' > "$OUT/jammer-captions.json"
  # The captions shown: the original track on the film slide (what the inspector's Captions menu does).
  post /api/v1/documents/$D/steps '{"steps": [{"op": "slide_update", "params": {"id": "'$S'", "fields": {"captionTrack": "original"}}}]}' >/dev/null
  sleep 7   # past the footer's "Requested by an agent"
  shot captions-studio.png "Agents at Work"
  # On the stage: the film plays by itself, the captions follow the speech.
  menu "Play" "Present"; sleep 1.5
  press "preflightPresent"; T0=$(date +%s.%N)
  "$BIN/axresize" "$PID" "Stage" 1440 838; "$BIN/axresize" "$PID" "Presenter" 1440 860
  at() { local w; w=$(python3 -I -c "import time; print(max(0, $1 - (time.time() - $T0)))"); sleep $w; }
  at 2.6; shot stage-captions-1.png "Stage"
  at 6.8; shot stage-captions-2.png "Stage"
  at 11.2; shot stage-captions-3.png "Stage"
  menu "Play" "Stop Presenting"; sleep 1
  quitapp
  cleanguest; echo "drömmer guest cleaned"
  echo "e2e-jammer: done (film)"
  exit 0
fi

# About six minutes of invented speech (a 25 s `say` clip, looped) on a still picture: long enough that Jämmer is
# still working when Stop is pressed. An H.264 film with AAC sound.
say -v Alva -o "$OUT/speech.aiff" "Välkomna allihop. Det här är en påhittad film med tal, gjord för att prova textningen. Jämmer lyssnar på ljudet och Drömmer visar orden på scenen. Tack för att ni tittar."
magick -size 1280x720 gradient:'#0b1a3a'-'#5b8cff' "$OUT/still.png"
ffmpeg -loglevel error -stream_loop 14 -i "$OUT/speech.aiff" -c:a pcm_s16le "$OUT/long.wav"
ffmpeg -loglevel error -loop 1 -framerate 1 -i "$OUT/still.png" -i "$OUT/long.wav" -c:v libx264 -tune stillimage -pix_fmt yuv420p -c:a aac -b:a 96k -shortest "$OUT/film.mp4"
echo "film: $(( $(stat -f %z "$OUT/film.mp4") / 1024 )) KB, $(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT/film.mp4" | cut -d. -f1) s"

launch; findport || { echo "no agent API" >&2; exit 1; }
curl -s "$BASE/api/v1/status" | j '"drömmer:", d["app"]["bundleID"], d["pid"]'
D=$(post /api/v1/documents '{"name": "Invented Captions Talk"}' | j 'd["document"]["id"]')
post /api/v1/documents/$D/steps '{"steps": [{"op": "talk_set", "params": {"spokenLanguage": "sv"}}]}' >/dev/null
A=$(curl -s -X POST $H -H 'Content-Type: video/mp4' --data-binary @"$OUT/film.mp4" "$BASE/api/v1/documents/$D/media?name=film.mp4" | j 'd["asset"]["id"]')
S=$(post /api/v1/documents/$D/steps '{"steps": [{"op": "slide_add", "params": {"fields": {"title": "A film", "media": {"kind": "video", "asset": "'$A'", "autoplay": true}}}}]}' | j 'd["applied"][0]["id"]')
cues() { curl -s "$BASE/api/v1/documents/$D" | j 'next((len(a.get("captions", {}).get("cues", [])) for a in d["document"]["talk"]["assets"] if a["id"] == "'$A'"), 0)'; }
jrunning() { curl -s -m 1 "http://127.0.0.1:$JPORT/api/v1/status" | python3 -I -c 'import json,sys; print(len(json.load(sys.stdin).get("jobs") or []))' 2>/dev/null || echo 0; }

# 1. An agent asks (captions_transcribe): a job, shown in the window with Stop; the captions come back for captions_set.
idle
JOB=$(post /api/v1/documents/$D/captions-transcription '{"slide": "'$S'"}' | j 'd["job"]["id"]')
echo "agent job: $JOB"
for i in {1..40}; do [[ "$(jrunning)" != 0 ]] && break; sleep 0.1; done
shot drommer-agent-job.png "Invented Captions Talk"
curl -s "$BASE/api/v1/status" | j '"drömmer jobs:", [x["kind"] for x in d["jobs"]]'
for i in {1..120}; do
  ST=$(curl -s "$BASE/api/v1/jobs/$JOB" | tee "$OUT/job.json" | j 'd["job"]["status"]')
  [[ "$ST" == running || "$ST" == queued ]] || break; sleep 0.5
done
python3 -I -c 'import json; j=json.load(open("'$OUT/job.json'"))["job"]; c=(j.get("result") or {}).get("captions") or {}; print("agent job:", j["status"], "|", len(c.get("cues", [])), "cues from", c.get("engine"), "| error:", j.get("error"))'
python3 -I -c 'import json; c=json.load(open("'$OUT/job.json'"))["job"]["result"]["captions"]; print(json.dumps({"steps": [{"op": "captions_set", "params": {"asset": c["asset"], "language": c["language"], "cues": c["cues"]}}]}))' > "$OUT/set.json"
curl -s -X POST $H -H 'Content-Type: application/json' -d @"$OUT/set.json" "$BASE/api/v1/documents/$D/steps" | j '"captions_set:", [a["op"] for a in d["applied"]]'
N=$(cues); [[ "$N" != 0 ]] && echo "the talk has the agent's captions: $N cues" || { echo "no captions in the talk" >&2; quitapp; exit 1; }

# 2. The window's Transcribe Again, stopped from the footer while Jämmer lists the job as running.
press "Media"; sleep 0.5
press "captionsTranscribe"
for i in {1..100}; do [[ "$(jrunning)" != 0 ]] && break; sleep 0.1; done
echo "jämmer running jobs before Stop: $(jrunning)"
shot drommer-working.png "Invented Captions Talk"
press "jobStop"; sleep 1.5
echo "jämmer running jobs after Stop: $(jrunning)"
shot drommer-stopped.png "Invented Captions Talk"
[[ "$(cues)" == "$N" ]] && echo "stopped: the captions are unchanged ($N cues)"

quitapp
cleanguest; echo "drömmer guest cleaned"
echo "e2e-jammer: done"
