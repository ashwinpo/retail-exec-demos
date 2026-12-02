# Databricks notebook source
# Runs one repo SQL file with {{catalog}} and {{schema}} substituted. Default sql/core/60_workbench.sql (need tags,
# embeddings, equivalent pairs). Also used for sql/core/65_workbench_app.sql, sql/core/66_pair_reasons.sql and sql/dev/*.
# Refuses any write outside {catalog}.{schema}. Incremental files only call AI functions for new or changed rows.
import os, re

dbutils.widgets.text("catalog", "")
dbutils.widgets.text("schema", "dbx_exec_demo")
dbutils.widgets.text("file", "sql/core/60_workbench.sql")
catalog = dbutils.widgets.get("catalog").strip()
schema = dbutils.widgets.get("schema").strip()
rel = dbutils.widgets.get("file").strip()
if not re.fullmatch(r"sql/(core|dev)/[0-9]{2}_[a-z0-9_]+\.sql", rel):
    raise ValueError(f"file must be sql/core/NN_name.sql or sql/dev/NN_name.sql: {rel!r}")
for name, value in [("catalog", catalog), ("schema", schema)]:
    if not re.fullmatch(r"[A-Za-z0-9_]+", value):
        raise ValueError(f"{name} must be a plain identifier: {value!r}")

_nb = dbutils.notebook.entry_point.getDbutils().notebook().getContext().notebookPath().get()
root = os.path.dirname(os.path.dirname(_nb))
root = root if root.startswith("/Workspace") else "/Workspace" + root

sql = open(f"{root}/{rel}").read().replace("{{catalog}}", catalog).replace("{{schema}}", schema)
assert "{{" not in sql, "unsubstituted placeholder"


def split(text):
    out, buf, dollar = [], [], False
    for line in text.splitlines():
        if line.strip().startswith("--") and not dollar:
            continue
        buf.append(line)
        if not dollar and line.rstrip().endswith(";"):
            out.append("\n".join(buf).strip().rstrip(";"))
            buf = []
    if "\n".join(buf).strip():
        out.append("\n".join(buf).strip())
    return [s for s in out if s.strip()]


allowed = f"{catalog}.{schema}".lower()
# Allowlist: every statement must be one of these writes, and its target must be in catalog.schema.
# Anything else (reads, GRANT, ALTER, COPY, CREATE SCHEMA, comments, merged statements) is refused before it runs.
WRITE = re.compile(
    r"^(?:CREATE(?:\s+OR\s+REPLACE)?\s+(?:TABLE|VIEW)(?:\s+IF\s+NOT\s+EXISTS)?"
    r"|INSERT\s+(?:INTO|OVERWRITE)(?:\s+TABLE)?|MERGE\s+INTO|DELETE\s+FROM|TRUNCATE\s+TABLE|UPDATE)\s+([\w.`]+)",
    re.I,
)


def check(stmt):
    if "/*" in stmt:
        raise ValueError(f"block comments are not allowed: {stmt[:80]}")
    bare = re.sub(r"'(?:[^'\\]|\\.|'')*'", "''", stmt)  # ignore semicolons inside string literals
    if re.search(r";\s*\S", bare):
        raise ValueError(f"one statement per chunk: {stmt[:80]}")
    m = WRITE.match(stmt.strip())
    if not m:
        raise ValueError(f"statement type not allowed: {stmt[:80]}")
    parts = m.group(1).replace("`", "").lower().split(".")
    if len(parts) != 3 or ".".join(parts[:2]) != allowed:
        raise ValueError(f"refusing to write outside {allowed}: {m.group(1)}")


stmts = split(sql)
for stmt in stmts:  # check everything before running anything
    check(stmt)
for stmt in stmts:
    print(" ".join(stmt.split())[:110])
    spark.sql(stmt)
print(f"done: {rel} ({len(stmts)} statements)")
