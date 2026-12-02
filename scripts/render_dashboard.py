#!/usr/bin/env python3
"""Write a deployable copy of the New Year Readiness dashboard for a target catalog.schema.

The tracked source (dashboards/new_year_readiness.lvdash.json) is not changed. The copy goes to
build/ (git-ignored) unless --out is given.

usage: python3 scripts/render_dashboard.py --catalog CAT --schema SCHEMA [--out PATH]
"""
import argparse
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "src"))

from lib import dashboard  # noqa: E402


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--catalog", required=True)
    ap.add_argument("--schema", default="dbx_exec_demo")
    ap.add_argument("--out", default=None)
    ap.add_argument("--source", default=dashboard.SOURCE_REL, help="dashboard export relative to the repo root")
    a = ap.parse_args()
    src = dashboard.source_path(ROOT, a.source)
    with open(src, encoding="utf-8") as f:
        text = f.read()
    rendered, count = dashboard.render(text, a.catalog, a.schema)
    out = a.out or os.path.join(ROOT, "build", "dashboards", f"{a.catalog}.{a.schema}.lvdash.json")
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    with open(out, "w", encoding="utf-8", newline="") as f:
        f.write(rendered)
    print(f"rendered {count} references -> {a.catalog}.{a.schema} | {out}")


if __name__ == "__main__":
    main()
