#!/bin/zsh
# After a visit: removes what Drömmer's GUEST copy (com.brattoo.drommer.debug.guest, from scripts/guest-copy.sh) left on
# this Mac, and nothing else (SIBLINGS.md §1). Drömmer is sandboxed, so all of it is in the guest's own container:
# its settings, saved windows, autosaved talks, session journal and caches. Files are removed one by one and printed;
# folders only when empty. The container's own metadata (macOS's) is left for macOS.
#   scripts/guest-clean.sh           do it
#   scripts/guest-clean.sh --dry     only say what would go
set -u
id=com.brattoo.drommer.debug.guest
dry=0; [[ "${1:-}" == "--dry" ]] && dry=1
home="${DROMMER_GUEST_CLEAN_ROOT:-$HOME}"
if pgrep -f "build/guest/Drommer.app/Contents/MacOS/Drommer" >/dev/null; then echo "guest-clean: the guest copy is running; quit it first. Nothing was removed." >&2; exit 1; fi
data="$home/Library/Containers/$id/Data"
[[ -d "$data" ]] || { echo "not there: $data (nothing to clean)"; exit 0; }
n=0
find "$data" \( -type f -o -type l \) -print0 | while IFS= read -r -d '' f; do
  if (( dry )); then echo "would remove $f"; else rm -f -- "$f" && echo "removed $f"; fi
  n=$((n + 1))
done
# Only real folders, deepest first; the container's symlinks into the user's folders were removed above as links.
(( dry )) || find "$data" -depth -mindepth 1 -type d -empty -delete 2>/dev/null
echo "guest-clean: done ($data)"
