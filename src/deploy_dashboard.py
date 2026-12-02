# Databricks notebook source
# Creates or updates the New Year Readiness Lakeview dashboard in the workspace this notebook runs in,
# from the rendered copy of dashboards/new_year_readiness.lvdash.json. Publishes with embedded credentials.
# Widgets: catalog, schema, warehouse_id (required); display_name; apply ("true" to write, default dry run);
# allow_update_existing ("true" to update a dashboard that already has the display name).

# COMMAND ----------

import os
import sys

dbutils.widgets.text("catalog", "")
dbutils.widgets.text("schema", "dbx_exec_demo")
dbutils.widgets.text("warehouse_id", "")
dbutils.widgets.text("display_name", "New Year Readiness")
dbutils.widgets.dropdown("apply", "false", ["false", "true"])
dbutils.widgets.dropdown("allow_update_existing", "false", ["false", "true"])
catalog = dbutils.widgets.get("catalog").strip()
schema = dbutils.widgets.get("schema").strip()
warehouse_id = dbutils.widgets.get("warehouse_id").strip()
if not (catalog and warehouse_id):
    raise ValueError("catalog and warehouse_id widgets are required")

# COMMAND ----------

_nb = dbutils.notebook.entry_point.getDbutils().notebook().getContext().notebookPath().get()
ROOT = os.path.dirname(os.path.dirname(_nb))
ROOT = ROOT if ROOT.startswith("/Workspace") else "/Workspace" + ROOT
sys.path.insert(0, os.path.join(ROOT, "src"))

# COMMAND ----------

from lib.common import Target, client
from lib import dashboard

with open(dashboard.source_path(ROOT), encoding="utf-8") as f:
    rendered, _ = dashboard.render(f.read(), catalog, schema)
dashboard.deploy(
    client(),
    rendered,
    Target(catalog, schema, warehouse_id, ROOT),
    display_name=dbutils.widgets.get("display_name").strip(),
    apply=dbutils.widgets.get("apply") == "true",
    allow_update_existing=dbutils.widgets.get("allow_update_existing") == "true",
)
