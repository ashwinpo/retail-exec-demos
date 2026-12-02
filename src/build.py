# Databricks notebook source
# Builds the exec demo: (optional synthetic silver) -> adapter views -> gold -> metric views.
# Every statement is checked so it can only write to {catalog}.{schema} (plus mirror-only synthetic schemas).
import os, re

dbutils.widgets.text("catalog", "")
dbutils.widgets.text("schema", "dbx_exec_demo")
dbutils.widgets.text("adapter", "")
dbutils.widgets.text("product_lookup", "")
dbutils.widgets.text("build_synthetic", "false")
dbutils.widgets.text("franchise_lookup", "none")
dbutils.widgets.text("franchisee_key", "none")
p = {k: dbutils.widgets.get(k) for k in ["catalog", "schema", "adapter", "product_lookup", "build_synthetic", "franchise_lookup", "franchisee_key"]}

root = os.path.dirname(os.path.dirname(dbutils.notebook.entry_point.getDbutils().notebook().getContext().notebookPath().get()))
root = "/Workspace" + root if not root.startswith("/Workspace") else root
synthetic = p["build_synthetic"] == "true"
# mirror-only files (synthetic silver and synthetic customer audiences) run only when build_synthetic=true
files = (["sql/mirror/00_synthetic_silver.sql", "sql/mirror/05_demo_adjustments.sql"] if synthetic else []) + [
    (f"private/{p['adapter']}.sql" if os.path.exists(f"{root}/private/{p['adapter']}.sql") else f"sql/adapters/{p['adapter']}.sql"), "sql/core/10_gold.sql", "sql/core/20_metric_views.sql", "sql/core/30_new_year.sql", "sql/core/35_exec_views.sql",
    "sql/core/40_signals.sql", "sql/core/45_activation.sql", "sql/core/50_semantics.sql", "sql/core/55_assumptions.sql"] + (
    ["sql/mirror/60_activation_customer.sql"] if synthetic else [])

allowed = {f"{p['catalog']}.{p['schema']}".lower()}
if synthetic:
    allowed |= {f"{p['catalog']}.{s}" for s in ["_gen", "silver", "bronze", "lookup"]}

def split(sql):
    out, buf, dollar = [], [], False
    for line in sql.splitlines():
        if line.strip().startswith("--") and not dollar: continue
        if line.count("$$") % 2: dollar = not dollar
        buf.append(line)
        if not dollar and line.rstrip().endswith(";"):
            out.append("\n".join(buf).strip().rstrip(";")); buf = []
    if "\n".join(buf).strip(): out.append("\n".join(buf).strip())
    return [s for s in out if s.strip()]

write_re = re.compile(r"^\s*(CREATE(?: OR REPLACE)?(?: TABLE| VIEW| SCHEMA(?: IF NOT EXISTS)?)|MERGE INTO|DELETE FROM|INSERT INTO)\s+([\w.`]+)", re.I)
for f in files:
    sql = open(f"{root}/{f}").read()
    for k, v in p.items(): sql = sql.replace("{{" + k + "}}", v)
    for s in split(sql):
        m = write_re.match(s)
        if m:
            target = m.group(2).replace("`", "").lower()
            ns = target if m.group(1).upper().startswith("CREATE SCHEMA") else ".".join(target.split(".")[:2])
            assert ns in allowed, f"Refusing to write outside {allowed}: {target}"
        print(f"{f}: {' '.join(s.split())[:100]}")
        spark.sql(s)
print("done")
