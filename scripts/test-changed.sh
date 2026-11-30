#!/bin/sh
# The commit gate's tests (Anders's rule, the-apps SIBLINGS.md 60820e0): the fast checks, a build, and the package
# tests for what changed against HEAD (staged, unstaged and new files). The whole scripts/test.sh runs once when a
# block merges and before every release.
#   A file in Sources/<target>      that target's tests, and those of every target that depends on it directly
#                                   (a test target listing it, or a target listing it, whose tests then run)
#   A file in Tests/<test target>   that test target
#   Package.swift or Package.resolved   every package test
#   App/, project.yml, the package's sources   also the app's Debug build (scripts/build.sh)
#   A package executable (a probe)  the package's build, no tests
#   site/ (the manual, the FAQ, the guide)   also the series site, --strict, in a temporary folder (check-site.sh)
#   Anything else (scripts, docs)   the fast checks only
# No keys in the environment, no network beyond this Mac.
set -eu
if [ -z "${DROMMER_BUILD_LOCKED:-}" ] && [ -x "$HOME/Projekt/the-apps/tools/with-build-lock.sh" ]; then
  DROMMER_BUILD_LOCKED=1 exec "$HOME/Projekt/the-apps/tools/with-build-lock.sh" drommer-native-1a --wait 1800 -- "$0" "$@"
fi
cd "$(dirname "$0")/.."
sh scripts/checks.sh

changed=$({ git diff --name-only HEAD; git ls-files --others --exclude-standard; } | sort -u)
pkg=Packages/DrommerKit
plan=$(cd "$pkg" && swift package dump-package | python3 -I -c '
import json, sys
d = json.load(sys.stdin)
deps = {t["name"]: {x["byName"][0] for x in t["dependencies"] if "byName" in x} for t in d["targets"]}
tests = {n for n, t in ((t["name"], t) for t in d["targets"]) if t["type"] == "test"}
changed = [l for l in sys.argv[1].splitlines() if l]
pkg = "Packages/DrommerKit/"
everything = any(f in (pkg + "Package.swift", pkg + "Package.resolved") for f in changed)
run, sources = set(), set()
for f in changed:
    if f.startswith(pkg + "Sources/"):
        sources.add(f.split("/")[3])
    elif f.startswith(pkg + "Tests/") and f.split("/")[3] in tests:
        run.add(f.split("/")[3])
for t in sources:
    near = {t} | {n for n, ds in deps.items() if t in ds}          # the target and what lists it directly
    run |= {n for n in tests if near & (deps[n] | {n})}
if everything:
    run = set(tests)
app = everything or bool(sources) or any(f.startswith("App/") or f == "project.yml" for f in changed)
build = everything or bool(sources) or bool(run)
print(("app" if app else "-") + " " + ("build" if build else "-") + " " + ("|".join(sorted(run)) or "-"))
' "$changed")
set -- $plan
app=$1; build=$2; run=$3

if printf '%s\n' "$changed" | grep -q '^site/'; then
  echo "test-changed: site/ changed: the series site, --strict"
  sh scripts/check-site.sh
fi

if [ "$build" = build ]; then
  echo "test-changed: the package's build, its tests included"
  (cd "$pkg" && env -u OPENROUTER_API_KEY -u OPENAI_API_KEY -u ELEVENLABS_API_KEY swift build --build-tests)
fi
if [ "$run" != "-" ]; then
  echo "test-changed: the package tests for $run"
  (cd "$pkg" && env -u OPENROUTER_API_KEY -u OPENAI_API_KEY -u ELEVENLABS_API_KEY sh ../../scripts/swift-test.sh --skip-build --filter "^($run)\\.")
else
  echo "test-changed: no test target covers what changed: no package tests"
fi
if [ "$app" = app ]; then
  echo "test-changed: the app's Debug build"
  scripts/build.sh
else
  echo "test-changed: nothing in the app or the package changed: no app build"
fi
