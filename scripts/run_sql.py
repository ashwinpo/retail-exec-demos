"""Run a .sql file against a warehouse, statement by statement.
usage: python3 scripts/run_sql.py <profile> <warehouse_id> <file.sql> key=value ...
Placeholders like {{catalog}} are substituted from key=value args."""
import sys, re, time
from databricks.sdk import WorkspaceClient
from databricks.sdk.service.sql import StatementState

profile, wh, path, *kv = sys.argv[1:]
subs = dict(a.split("=", 1) for a in kv)
sql = open(path).read()
for k, v in subs.items():
    sql = sql.replace("{{" + k + "}}", v)
left = re.findall(r"\{\{(\w+)\}\}", sql)
if left: sys.exit(f"unsubstituted: {set(left)}")
# split on semicolons at end of line, outside $$ blocks
stmts, buf, in_dollar = [], [], False
for line in sql.splitlines():
    if line.strip().startswith("--") and not in_dollar: continue
    if line.count("$$") % 2 == 1: in_dollar = not in_dollar
    buf.append(line)
    if not in_dollar and line.rstrip().endswith(";"):
        s = "\n".join(buf).strip().rstrip(";").strip()
        if s: stmts.append(s)
        buf = []
if "\n".join(buf).strip(): stmts.append("\n".join(buf).strip())
import os
start = int(os.environ.get('START', '1'))
# ONLY=<regex>: run only the statements whose text matches (for re-applying a few changed statements)
only = re.compile(os.environ['ONLY'], re.S) if os.environ.get('ONLY') else None
w = WorkspaceClient(profile=profile)
for i, s in enumerate(stmts, 1):
    if i < start: continue
    if only and not only.search(s): continue
    head = " ".join(s.split())[:90]
    t = time.time()
    r = w.statement_execution.execute_statement(statement=s, warehouse_id=wh, wait_timeout="50s")
    while r.status.state in (StatementState.PENDING, StatementState.RUNNING):
        time.sleep(3); r = w.statement_execution.get_statement(r.statement_id)
    if r.status.state != StatementState.SUCCEEDED:
        print(f"[{i}/{len(stmts)}] FAILED: {head}\n  {r.status.error.message if r.status.error else r.status}"); sys.exit(1)
    out = ""
    if r.result and r.result.data_array and s.lstrip().upper().startswith(("SELECT", "WITH", "SHOW", "DESCRIBE")):
        cols = [c.name for c in r.manifest.schema.columns]
        out = "\n  " + " | ".join(cols) + "\n  " + "\n  ".join(" | ".join(str(x) for x in row) for row in r.result.data_array[:40])
    print(f"[{i}/{len(stmts)}] ok {time.time()-t:.0f}s: {head}{out}")
