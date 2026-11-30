#!/bin/zsh
# Commit only what the tests saw (Jämmer's gate item, the-apps COMFORT.md 4f051b7; nothing unstaged, 442ab24):
#   scripts/commit.sh -F message.txt        (or any `git commit` arguments; stage what you commit first)
# At the start a marker file is made and the tree's content is hashed (every tracked file and every new file git
# doesn't ignore, plus the index). Then scripts/test-changed.sh runs: the fast checks, a build and the tests for what
# changed (Anders's rule, the-apps SIBLINGS.md 60820e0; the whole scripts/test.sh runs when a block merges and before
# every release). The commit is refused if any of those files has a newer
# mtime than the marker, or if the hash differs at the end: a change made during the run is caught, also one made and
# undone again (its mtime stays new).
# COMMIT_GATE_TEST_CMD replaces scripts/test-changed.sh, for the gate's own self-test (scripts/check-commit-gate.zsh).
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
[[ -w . && -d .git ]] || { echo "commit: the project folder isn't there or isn't writable (a disk not mounted?)" >&2; exit 1; }

# The tests see the working tree and git commits the index: they must be the same, so a tracked file with unstaged
# changes refuses the commit (442ab24: a fix made after staging was tested but not committed). New files git doesn't
# track yet (AGENTS.md) don't count; they aren't committed unless staged, and then they are in the index.
if ! git diff --quiet; then
  echo "commit: refused: tracked files have changes that aren't staged, so the tests would see what isn't committed: $(git diff --name-only | tr '\n' ' ')" >&2
  echo "commit: stage them (git add) or set them aside first" >&2
  exit 1
fi

files() { git ls-files -z --cached --others --exclude-standard; }
tree_hash() {
  { files | xargs -0 shasum 2>/dev/null; git diff --cached --binary; } | shasum | cut -c1-40
}
marker=$(mktemp -t commit-gate)
trap 'rm -f "$marker"' EXIT
sleep 1   # the marker's mtime strictly before any change the run could make
start=$(tree_hash)

if [[ -n "${COMMIT_GATE_TEST_CMD:-}" ]]; then
  zsh -c "$COMMIT_GATE_TEST_CMD" || { echo "commit: the tests failed; nothing committed" >&2; exit 1; }
else
  scripts/test-changed.sh || { echo "commit: scripts/test-changed.sh failed; nothing committed" >&2; exit 1; }
fi

changed=()
while IFS= read -r -d '' f; do
  [[ -e "$f" && "$f" -nt "$marker" ]] && changed+=("$f")
done < <(files)
end=$(tree_hash)
if (( ${#changed} )); then
  echo "commit: refused: changed during the test run: ${changed[*]}" >&2; exit 1
fi
if [[ "$end" != "$start" ]]; then
  echo "commit: refused: the tree is not the one the tests saw (hash $start → $end)" >&2; exit 1
fi
[[ -n "${COMMIT_GATE_TEST_CMD:-}" && -n "${COMMIT_GATE_DRY:-}" ]] && { echo "commit: the gate passed (dry run, nothing committed)"; exit 0; }
git commit "$@"
