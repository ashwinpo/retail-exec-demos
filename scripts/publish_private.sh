#!/bin/bash
# Copy the tracked files into a clone of the private GitHub repo, scrub workspace hosts, scan, and commit there.
# The clone has its own history; this repo's history is never pushed.
#   scripts/publish_private.sh ~/Documents/retail-exec-demos
# Then review the commit in the clone and push it yourself.
set -euo pipefail
SRC="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${1:?usage: publish_private.sh <clone-dir>}"
[ -d "$DEST/.git" ] || { echo "not a git clone: $DEST"; exit 1; }

# Excluded from the published copy: private notes, build output, bundle state, and the design prototypes
# (the prototypes were drafted against customer dev counts).
EXCLUDE='^(private/|build/|\.databricks/|apps/workbench-prototype/|prototypes/)'

find "$DEST" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
git -C "$SRC" ls-files -z | tr '\0' '\n' | grep -Ev "$EXCLUDE" | (cd "$SRC" && tar cf - -T -) | (cd "$DEST" && tar xf -)

cd "$DEST"
# Workspace hosts and app URLs become placeholders.
grep -rIl -E "adb-[0-9]+\.[0-9]+\.azuredatabricks\.net|[a-z0-9-]+-[0-9]+\.[0-9]+\.azure\.databricksapps\.com" . --exclude-dir=.git | while read -r f; do
  sed -i.bak -E \
    -e 's#https://adb-[0-9]+\.[0-9]+\.azuredatabricks\.net#https://<workspace-host>#g' \
    -e 's#https://[a-z0-9-]+-[0-9]+\.[0-9]+\.azure\.databricksapps\.com#https://<app-url>#g' "$f" && rm -f "$f.bak"
done

# Block on customer internals, real dev figures, personal emails and leftover hosts.
BLOCK='gnc-hq|tsqldbsw|7405605608671565|FRANCHISE_INFO|CENTER_NBR|centerdb|xenia|maindb|13,041|29,316|271\.1M|[A-Za-z0-9._%+-]+@databricks\.com|azuredatabricks\.net|databricksapps\.com|npm-proxy'
if grep -rIn -E "$BLOCK" . --exclude-dir=.git --exclude=publish_private.sh --exclude=export_public.sh; then
  echo "BLOCKED: remove the matches above, then run again"; exit 1
fi

git add -A
if git diff --cached --quiet; then echo "no changes"; exit 0; fi
git commit -qm "Sync from working repo ($(git -C "$SRC" rev-parse --short HEAD))"
echo "committed in $DEST: $(git log --oneline -1)"
echo "review with: git -C $DEST show --stat HEAD   then push yourself"
