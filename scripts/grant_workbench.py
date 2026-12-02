#!/usr/bin/env python3
"""Grant the workbench app's service principal what it needs in the demo schema.

Read access to every table and view in the schema, and write access only to the four write-back tables.
Run after the bundle deploys the app. Idempotent (GRANT is repeatable).

usage: python3 scripts/grant_workbench.py --profile NAME --warehouse-id ID --catalog CAT [--schema dbx_exec_demo] [--app assortment-workbench]
"""
import argparse
import re

from databricks.sdk import WorkspaceClient
from databricks.sdk.service.sql import StatementState

WRITE_TABLES = ["review_pair", "steward_task", "proposed_action", "rule_version"]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--profile", default=None)
    ap.add_argument("--warehouse-id", required=True)
    ap.add_argument("--catalog", required=True)
    ap.add_argument("--schema", default="dbx_exec_demo")
    ap.add_argument("--app", default="assortment-workbench")
    a = ap.parse_args()
    for v in (a.catalog, a.schema):
        if not re.fullmatch(r"[A-Za-z0-9_]+", v):
            raise SystemExit(f"not a plain identifier: {v!r}")
    w = WorkspaceClient(profile=a.profile) if a.profile else WorkspaceClient()
    app = w.apps.get(a.app)
    sp = app.service_principal_client_id
    if not sp:
        raise SystemExit("app has no service principal yet; deploy the app first")
    principal = f"`{sp}`"
    fq = f"{a.catalog}.{a.schema}"
    stmts = [
        f"GRANT USE CATALOG ON CATALOG {a.catalog} TO {principal}",
        f"GRANT USE SCHEMA, SELECT ON SCHEMA {fq} TO {principal}",
    ] + [f"GRANT SELECT, MODIFY ON TABLE {fq}.{t} TO {principal}" for t in WRITE_TABLES]
    for s in stmts:
        r = w.statement_execution.execute_statement(statement=s, warehouse_id=a.warehouse_id, wait_timeout="50s")
        if r.status.state != StatementState.SUCCEEDED:
            raise SystemExit(f"failed: {s}: {r.status.error.message if r.status.error else r.status.state}")
        print("ok:", s)


if __name__ == "__main__":
    main()
