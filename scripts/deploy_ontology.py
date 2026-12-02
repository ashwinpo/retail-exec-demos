#!/usr/bin/env python3
"""Deploy the GNC (demo) business ontology to any workspace: domain, Pages, asset links, tags,
certification, and a Genie check. See src/lib/ontology.py for what each step does.

usage: python3 -I scripts/deploy_ontology.py --catalog CAT --schema SCHEMA --warehouse-id ID [--profile NAME] [step ...]
steps: domains pages links tags certify verify   (default: all)
  --profile  CLI profile; omit to use default auth (e.g. inside a Databricks notebook)
"""
import argparse
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "src"))

from lib.common import Target, client  # noqa: E402
from lib import ontology  # noqa: E402


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("steps", nargs="*", metavar="step", help="domains pages links tags certify verify")
    ap.add_argument("--profile", default=None)
    ap.add_argument("--catalog", required=True)
    ap.add_argument("--schema", default="dbx_exec_demo")
    ap.add_argument("--warehouse-id", required=True)
    a = ap.parse_args()
    ontology.run(client(a.profile), Target(a.catalog, a.schema, a.warehouse_id, ROOT), a.steps or None)


if __name__ == "__main__":
    main()
