#!/usr/bin/env python3
"""Create or update the New Year Genie spaces from genie/*.json in any workspace.

Idempotent: a space whose title already exists is updated in place, otherwise created.
Spaces are matched by title, never by id.

usage: python3 scripts/deploy_genie.py --catalog CAT --schema SCHEMA --warehouse-id ID
           [--profile NAME] [--only config_name]
  --profile  CLI profile; omit to use default auth (e.g. inside a Databricks notebook)
"""
import argparse
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "src"))

from lib.common import Target, client  # noqa: E402
from lib import genie  # noqa: E402


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--profile", default=None)
    ap.add_argument("--catalog", required=True)
    ap.add_argument("--schema", default="dbx_exec_demo")
    ap.add_argument("--warehouse-id", required=True)
    ap.add_argument("--only", default=None, help="config name without .json")
    a = ap.parse_args()
    genie.deploy(client(a.profile), Target(a.catalog, a.schema, a.warehouse_id, ROOT), only=a.only)


if __name__ == "__main__":
    main()
