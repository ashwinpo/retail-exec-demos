"""Mark every column of every synthetic_* table in a schema as SYNTHETIC (mirror only).
usage: python3 scripts/comment_synthetic.py <profile> <warehouse_id> <catalog.schema>"""
import sys, time
from databricks.sdk import WorkspaceClient

profile, wh, schema = sys.argv[1:4]
w = WorkspaceClient(profile=profile)


def run(sql):
    r = w.statement_execution.execute_statement(statement=sql, warehouse_id=wh, wait_timeout="50s")
    while r.status.state.value in ("PENDING", "RUNNING"):
        time.sleep(2)
        r = w.statement_execution.get_statement(r.statement_id)
    if r.status.state.value != "SUCCEEDED":
        sys.exit(f"FAILED: {sql}\n{r.status.error.message if r.status.error else r.status}")
    return r.result.data_array or [] if r.result else []


cat, sch = schema.split(".")
cols = run(f"SELECT table_name, column_name FROM {cat}.information_schema.columns "
           f"WHERE table_schema = '{sch}' AND table_name LIKE 'synthetic\\_%' AND (comment IS NULL OR comment NOT LIKE 'SYNTHETIC%')")
for t, c in cols:
    run(f"ALTER TABLE {schema}.{t} ALTER COLUMN `{c}` COMMENT 'SYNTHETIC: generated for the mirror, not customer data'")
print(f"commented {len(cols)} columns")
