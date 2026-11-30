#!/bin/sh
# Performance with a big invented talk, part 1 (no windows): builds 250 slides with an image each and 80 subslides
# through the agent API, writes them as a package to build/perf/, and times saving, reading and presenting every
# step (PerfTests, in release). Then builds the helpers the GUI part uses into build/perf/bin.
#   scripts/perf.sh          → build/perf/report.txt and build/perf/Big Invented Talk.drommer (≈130 MB)
# Part 2 (windows, under the GUI lock): scripts/e2e-perf.sh.
set -eu
if [ -z "${DROMMER_BUILD_LOCKED:-}" ] && [ -x "$HOME/Projekt/the-apps/tools/with-build-lock.sh" ]; then
  DROMMER_BUILD_LOCKED=1 exec "$HOME/Projekt/the-apps/tools/with-build-lock.sh" drommer-native-1a --wait 1800 -- "$0" "$@"
fi
cd "$(dirname "$0")/.."
ROOT="$PWD"
mkdir -p build/perf/bin
for h in axwait axscroll footprint; do swiftc -O -o "build/perf/bin/$h" "scripts/$h.swift"; done
cd Packages/DrommerKit
env -u OPENROUTER_API_KEY -u OPENAI_API_KEY -u ELEVENLABS_API_KEY DROMMER_PERF=1 sh "$ROOT/scripts/swift-test.sh" -c release --filter PerfTests
echo "report: $ROOT/build/perf/report.txt"
