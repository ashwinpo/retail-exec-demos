# Databricks notebook source
# Deploys the GNC (demo) ontology into the workspace this notebook runs in: domain, Pages, asset links,
# tags, certification, and a Genie check. Same logic as scripts/deploy_ontology.py.
# Widgets: catalog, schema, warehouse_id (required); steps (space-separated, blank = all of
# domains pages links tags certify verify).

# COMMAND ----------

import os
import sys

dbutils.widgets.text("catalog", "")
dbutils.widgets.text("schema", "dbx_exec_demo")
dbutils.widgets.text("warehouse_id", "")
dbutils.widgets.text("steps", "")
catalog = dbutils.widgets.get("catalog").strip()
schema = dbutils.widgets.get("schema").strip()
warehouse_id = dbutils.widgets.get("warehouse_id").strip()
steps = dbutils.widgets.get("steps").split() or None
if not (catalog and warehouse_id):
    raise ValueError("catalog and warehouse_id widgets are required")

# COMMAND ----------

_nb = dbutils.notebook.entry_point.getDbutils().notebook().getContext().notebookPath().get()
ROOT = os.path.dirname(os.path.dirname(_nb))
ROOT = ROOT if ROOT.startswith("/Workspace") else "/Workspace" + ROOT
sys.path.insert(0, os.path.join(ROOT, "src"))

# COMMAND ----------

from lib.common import Target, client
from lib import ontology

ontology.run(client(), Target(catalog, schema, warehouse_id, ROOT), steps)
