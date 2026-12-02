#!/usr/bin/env python3
"""Create or update the New Year Readiness Lakeview dashboard in any workspace, from the rendered copy.

Dry run by default. Nothing is written without --apply. An existing dashboard with the same display
name is only updated with --allow-update-existing. The mirror dashboard is protected this way: a
default run against the mirror never writes to it.

usage: python3 scripts/deploy_dashboard.py --catalog CAT --schema SCHEMA --warehouse-id ID
           [--profile NAME] [--display-name NAME] [--apply] [--allow-update-existing]
"""
import argparse
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "src"))

from lib.common import Target, client  # noqa: E402
from lib import dashboard  # noqa: E402


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--profile", default=None)
    ap.add_argument("--catalog", required=True)
    ap.add_argument("--schema", default="dbx_exec_demo")
    ap.add_argument("--warehouse-id", required=True)
    ap.add_argument("--display-name", default=dashboard.DISPLAY_NAME)
    ap.add_argument("--source", default=dashboard.SOURCE_REL, help="dashboard export relative to the repo root")
    ap.add_argument("--apply", action="store_true", help="write to the workspace (default is dry run)")
    ap.add_argument("--allow-update-existing", action="store_true",
                    help="allow updating a dashboard that already has this display name")
    a = ap.parse_args()

    with open(dashboard.source_path(ROOT, a.source), encoding="utf-8") as f:
        rendered, _ = dashboard.render(f.read(), a.catalog, a.schema)
    t = Target(a.catalog, a.schema, a.warehouse_id, ROOT)
    dashboard.deploy(client(a.profile), rendered, t, display_name=a.display_name,
                     apply=a.apply, allow_update_existing=a.allow_update_existing)


if __name__ == "__main__":
    main()
