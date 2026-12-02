#!/bin/bash
# Build the scoped workbench bundle into a temp folder outside the repo.
# Copies the app, the pipeline SQL, the notebooks and the one Genie config it needs. Then deploy from there:
#   cd "$TMPDIR/gnc-exec-demo-workbench-bundle" && databricks bundle deploy -t mirror --var genie_space_id=<id>
set -e
cd "$(dirname "$0")/.."
OUT="${TMPDIR:-/tmp}/gnc-exec-demo-workbench-bundle"
rm -rf "$OUT" && mkdir -p "$OUT/apps" "$OUT/sql/core" "$OUT/genie"
cp bundles/workbench/databricks.yml "$OUT/"
scripts/build_app.sh >/dev/null
cp -R apps/workbench "$OUT/apps/"
cp sql/core/60_workbench.sql "$OUT/sql/core/"
cp -R src "$OUT/"
cp genie/workbench.json "$OUT/genie/"
find "$OUT" -name __pycache__ -prune -exec rm -rf {} + 2>/dev/null || true
# Databricks Apps read environment from app.yaml, not from the bundle, so write the target values here.
: "${WORKBENCH_CATALOG:=gnc_exec_mirror}"; : "${WORKBENCH_SCHEMA:=dbx_exec_demo}"; : "${WORKBENCH_WAREHOUSE_ID:=0445a0193dfde1c4}"; : "${WORKBENCH_GENIE_SPACE_ID:=01f1edaaea06120cb91270bf12ce3527}"
cat > "$OUT/apps/workbench/app.yaml" <<YAML
command:
  - uvicorn
  - app:app
  - --host
  - 0.0.0.0
  - --port
  - "8000"
env:
  - name: WORKBENCH_CATALOG
    value: "$WORKBENCH_CATALOG"
  - name: WORKBENCH_SCHEMA
    value: "$WORKBENCH_SCHEMA"
  - name: WORKBENCH_WAREHOUSE_ID
    value: "$WORKBENCH_WAREHOUSE_ID"
  - name: WORKBENCH_GENIE_SPACE_ID
    value: "$WORKBENCH_GENIE_SPACE_ID"
YAML
echo "built $OUT"
