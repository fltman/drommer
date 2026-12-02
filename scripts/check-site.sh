#!/bin/sh
# The series site with Drömmer's site/ as this working tree has it: the-apps' site/build.mjs --strict (zero warnings:
# no missing picture, no broken link, no missing content), built into a fresh temporary folder (--out, the-apps
# faa2b7d) and never into the-apps' own site/dist, so two builds at once (two gates, or a gate and a publish) never
# write into the same files. The folder is removed afterwards. Run by scripts/test-changed.sh when site/ changed;
# by hand under the build lock:
#   ~/Projekt/the-apps/tools/with-build-lock.sh drommer -- scripts/check-site.sh
# It reads the siblings' site/ folders as their working trees have them too (sources.json).
set -eu
builder="$HOME/Projekt/the-apps/site/build.mjs"
[ -f "$builder" ] || { echo "check-site: the-apps' site builder isn't there: $builder" >&2; exit 1; }
out=$(mktemp -d "${TMPDIR:-/tmp}/drommer-site.XXXXXX")
cleanup() { case "$out" in "${TMPDIR:-/tmp}"/drommer-site.*) rm -rf -- "$out" ;; esac; }
trap cleanup EXIT
trap 'exit 1' INT TERM
node "$builder" --strict --self drommer --out "$out/site" >/dev/null
echo "check-site: the series site builds with Drömmer's site/, zero warnings"
