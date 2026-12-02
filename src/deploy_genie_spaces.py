# Databricks notebook source
# Creates or updates the New Year Genie spaces (genie/*.json) in the workspace this notebook runs in.
# Runs with default auth, so it works from a Git folder under /Workspace (Genie Code can run it).
# Widgets: catalog, schema, warehouse_id (required), only (optional config name without .json).

# COMMAND ----------

import os
import sys

dbutils.widgets.text("catalog", "")
dbutils.widgets.text("schema", "dbx_exec_demo")
dbutils.widgets.text("warehouse_id", "")
dbutils.widgets.text("only", "")
catalog = dbutils.widgets.get("catalog").strip()
schema = dbutils.widgets.get("schema").strip()
warehouse_id = dbutils.widgets.get("warehouse_id").strip()
only = dbutils.widgets.get("only").strip() or None
if not (catalog and warehouse_id):
    raise ValueError("catalog and warehouse_id widgets are required")

# COMMAND ----------

# Repo root = this notebook's folder's parent (notebook lives in src/).
_nb = dbutils.notebook.entry_point.getDbutils().notebook().getContext().notebookPath().get()
ROOT = os.path.dirname(os.path.dirname(_nb))
ROOT = ROOT if ROOT.startswith("/Workspace") else "/Workspace" + ROOT
sys.path.insert(0, os.path.join(ROOT, "src"))

# COMMAND ----------

from lib.common import Target, client
from lib import genie

genie.deploy(client(), Target(catalog, schema, warehouse_id, ROOT), only=only)
