#!/bin/sh
# `swift test` with a watchdog (series COMFORT 79, from Jämmer's suite that hung two hours on work waiting on itself,
# holding the build lock for every app in the series). A suite's .timeLimit can't end a test that is blocked on a
# semaphore or a lock, so after DROMMER_TEST_LIMIT seconds (default 20 minutes) the run and everything it started are
# stopped, and the tests that started and never ended are named. Run from the package folder; the arguments go to
# swift test, and the caller sets the environment (no keys):
#   env -u OPENROUTER_API_KEY -u OPENAI_API_KEY -u ELEVENLABS_API_KEY sh ../../scripts/swift-test.sh --filter …
# The tests run behind a pseudo-terminal (script) so their lines reach the log as they are printed (into a plain file
# they are buffered, and the end would be lost when the run is stopped); the log is printed when the run is over.
set -u
# Under the series' build lock, taken here unless the caller holds it (test.sh, test-changed.sh and perf.sh do).
if [ -z "${DROMMER_BUILD_LOCKED:-}" ] && [ -x "$HOME/Projekt/the-apps/tools/with-build-lock.sh" ]; then
  DROMMER_BUILD_LOCKED=1 exec "$HOME/Projekt/the-apps/tools/with-build-lock.sh" drommer-native-1a --wait 1800 -- "$0" "$@"
fi
limit="${DROMMER_TEST_LIMIT:-1200}"
log=$(mktemp "${TMPDIR:-/tmp}/drommer-test.XXXXXX")
stopped="$log.stopped"
NO_COLOR=1 TERM=dumb script -q "$log" swift test "$@" < /dev/null > /dev/null 2>&1 &
test_pid=$!
tree() { for c in $(pgrep -P "$1"); do tree "$c"; done; echo "$1"; }
( sleep "$limit"
  if kill -0 "$test_pid" 2>/dev/null; then
    : > "$stopped"
    pids=$(tree "$test_pid")
    kill -TERM $pids; sleep 5; kill -KILL $pids
  fi ) 2>/dev/null &
dog=$!
status=0
# Waited for, and the watchdog put away, without the shell's "Terminated" lines.
exec 3>&2 2>/dev/null
wait "$test_pid" || status=$?
pkill -P "$dog" || true; kill "$dog" || true; wait "$dog" || true
exec 2>&3 3>&-
# Without the pseudo-terminal's carriage returns and the "^D" it echoes for the end of its (empty) input.
tr -d '\r' < "$log" | sed 's/^\^D//'
if [ -f "$stopped" ]; then
  echo "✘ swift-test: the tests ran over ${limit} s and were stopped. Started and never ended:" >&2
  # Swift Testing names a test by its display name in quotes, or by its function ("aResetForgets…()").
  tr -d '\r' < "$log" | awk '
    /◇ Test .* started\.$/ { s = $0; sub(/^.*◇ Test /, "", s); sub(/ started\.$/, "", s); if (s != "run") open[s] = 1 }
    /[✔✘] Test .* (passed|failed) after / { s = $0; sub(/^.*[✔✘] Test /, "", s); sub(/ (passed|failed) after .*$/, "", s); delete open[s] }
    END { n = 0; for (s in open) { print "  " s; n++ } if (n == 0) print "  (none: it stopped outside a test, in the build or between suites)" }' >&2
  status=1
fi
rm -f "$log" "$stopped"
exit $status
