#!/bin/sh
# Builds the GUI runs' helper tools into build/perf/bin, under the series' build lock, before any GUI run (a GUI run
# compiles nothing: never the build lock under the GUI lock). The e2e scripts refuse to start without them.
#   scripts/build-tools.sh
set -eu
if [ -z "${DROMMER_BUILD_LOCKED:-}" ] && [ -x "$HOME/Projekt/the-apps/tools/with-build-lock.sh" ]; then
  DROMMER_BUILD_LOCKED=1 exec "$HOME/Projekt/the-apps/tools/with-build-lock.sh" drommer-native-1a --wait 1800 -- "$0" "$@"
fi
cd "$(dirname "$0")/.."
mkdir -p build/perf/bin
for t in axpress axbuttons axset axfocus axfront axvalue axresize axmove axfocused frontmost windowid axwait axscroll footprint screenlocked qrread film-card axtitles axkeywalk axcontrast contactsheet; do
  swiftc -O -o "build/perf/bin/$t" "scripts/$t.swift"
done
echo "tools: build/perf/bin"
