#!/bin/bash
# Make a clean, history-free copy for publishing: no private/, build/ or bundle state.
set -e
SRC="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${1:?usage: export_public.sh <dest-dir>}"
rm -rf "$DEST" && mkdir -p "$DEST"
git -C "$SRC" ls-files -z | (cd "$SRC" && xargs -0 tar cf -) | (cd "$DEST" && tar xf -)
rm -rf "$DEST/private" "$DEST/build" "$DEST/.databricks"
cd "$DEST"
if grep -rIl -i -E "gnc-hq|tsqldbsw|7405605608671565|FRANCHISE_INFO|CENTER_NBR|centerdb|xenia|maindb" --exclude=export_public.sh . ; then echo "BLOCKED: customer internals found above"; exit 1; fi
git init -q && git add -A && git -c user.email="${GIT_EMAIL:-you@example.com}" -c user.name="${GIT_NAME:-Demo}" commit -qm "Initial public version" && echo "exported to $DEST ($(git ls-files | wc -l | tr -d ' ') files)"
