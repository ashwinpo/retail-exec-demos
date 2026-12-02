#!/bin/bash
# Local fast path: rebuild the whole mirror stack through the SQL warehouse.
# Mirrors the order in src/build.py. Mirror-only files: 00 (synthetic silver), 05 (demo adjustments), 60 (synthetic audiences).
set -e
cd "$(dirname "$0")/.."
R=(python3 scripts/run_sql.py gnc-exec-mirror 0445a0193dfde1c4)
A=(catalog=gnc_exec_mirror schema=dbx_exec_demo)
[ "$1" == "--with-synthetic" ] && "${R[@]}" sql/mirror/00_synthetic_silver.sql catalog=gnc_exec_mirror && "${R[@]}" sql/mirror/05_demo_adjustments.sql catalog=gnc_exec_mirror
"${R[@]}" sql/adapters/mirror.sql "${A[@]}"
"${R[@]}" sql/core/10_gold.sql "${A[@]}"
"${R[@]}" sql/core/20_metric_views.sql "${A[@]}"
"${R[@]}" sql/core/30_new_year.sql "${A[@]}"
"${R[@]}" sql/core/35_exec_views.sql "${A[@]}"
"${R[@]}" sql/core/40_signals.sql "${A[@]}"
"${R[@]}" sql/core/45_activation.sql "${A[@]}"
"${R[@]}" sql/core/50_semantics.sql "${A[@]}"
"${R[@]}" sql/core/55_assumptions.sql "${A[@]}"
[ "$1" == "--with-synthetic" ] && "${R[@]}" sql/mirror/60_activation_customer.sql "${A[@]}" || true
