#!/bin/bash
# Copy the single-file workbench UI into the app's static folder. The prototype is the source of truth for the UI.
set -e
cd "$(dirname "$0")/.."
mkdir -p apps/workbench/static
cp apps/workbench-prototype/index.html apps/workbench/static/index.html
echo "static UI synced from apps/workbench-prototype/index.html"
