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
