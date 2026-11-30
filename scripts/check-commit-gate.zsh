#!/bin/zsh
# Self-test of scripts/commit.sh (run by scripts/test.sh), in a throwaway repository under build/ (ignored here), so
# it touches no real file and can run inside the gate itself: a dry run with nothing changed passes; a tracked file
# changed and restored during the run, and a new file made during it, are both refused. Never commits.
set -u
cd "$(dirname "$0")/.." || exit 1
repo="$PWD/build/commit-gate-selftest"
rm -rf "$repo"; mkdir -p "$repo/scripts"
cp scripts/commit.sh "$repo/scripts/commit.sh"
cd "$repo" || exit 1
git init -q . && git config user.email gate@invalid && git config user.name gate
echo "an invented file" > a.txt
git add a.txt scripts/commit.sh && git commit -qm init
fail=0
export COMMIT_GATE_DRY=1

COMMIT_GATE_TEST_CMD="sleep 1" zsh scripts/commit.sh >/dev/null 2>&1 || { echo "FAIL: the gate refused an unchanged tree"; fail=1; }
# Changed and restored byte for byte during the run: only its mtime shows it, as for an edit that was undone.
COMMIT_GATE_TEST_CMD="cp a.txt a.bak; echo x >> a.txt; sleep 1; mv a.bak a.txt" zsh scripts/commit.sh >/dev/null 2>&1 \
  && { echo "FAIL: a file changed and restored during the run was let through"; fail=1; }
git diff --quiet -- a.txt || { echo "FAIL: the scratch file wasn't restored"; fail=1; }
COMMIT_GATE_TEST_CMD="echo new > b.txt" zsh scripts/commit.sh >/dev/null 2>&1 \
  && { echo "FAIL: a new file made during the run was let through"; fail=1; }
# A tracked file changed but not staged: the tests would see what git wouldn't commit (442ab24).
echo "unstaged" >> a.txt
COMMIT_GATE_TEST_CMD="true" zsh scripts/commit.sh >/dev/null 2>&1 \
  && { echo "FAIL: a tracked file with unstaged changes was let through"; fail=1; }
git checkout -q -- a.txt
# The same change staged passes; an untracked file beside it doesn't count.
echo "staged" >> a.txt; git add a.txt; echo "untracked" > c.txt
COMMIT_GATE_TEST_CMD="true" zsh scripts/commit.sh >/dev/null 2>&1 || { echo "FAIL: a staged change with an untracked file beside it was refused"; fail=1; }
cd / && rm -rf "$repo"

(( fail )) && exit 1
echo "check-commit-gate: a change during the test run is refused, also one undone again, and unstaged changes to tracked files; an unchanged or fully staged tree passes"
