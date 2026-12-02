"""Helpers shared by the deploy scripts and notebooks. Nothing here is environment specific.

Callers pass the catalog, schema and warehouse through a Target, and a WorkspaceClient built
either from a CLI profile (laptop) or from default auth (notebook / Genie Code).
"""
import glob
import json
import os
import re
from dataclasses import dataclass

from databricks.sdk import WorkspaceClient


@dataclass(frozen=True)
class Target:
    catalog: str
    schema: str
    warehouse_id: str
    root: str  # repo root: holds genie/, ontology/, dashboards/

    def fqn(self, name):
        return f"{self.catalog}.{self.schema}.{name}"


def client(profile=None):
    """Profile when given; otherwise default auth (works inside a Databricks notebook)."""
    return WorkspaceClient(profile=profile) if profile else WorkspaceClient()


def log(msg):
    print(msg, flush=True)


def paged(api, path, key, page_size=None):
    """Follow next_page_token for a list endpoint and return the concatenated items."""
    out, token = [], None
    while True:
        query = {}
        if page_size:
            query["page_size"] = page_size
        if token:
            query["page_token"] = token
        r = api.do("GET", path, query=query or None)
        out += r.get(key, [])
        token = r.get("next_page_token")
        if not token:
            return out


def genie_spaces(w):
    return paged(w.api_client, "/api/2.0/genie/spaces", "spaces")


def genie_ids_by_title(w):
    """Map Genie space title -> space_id. Fails on duplicate titles so an update can never be ambiguous."""
    ids = {}
    for s in genie_spaces(w):
        if s["title"] in ids:
            raise SystemExit(f"duplicate Genie space title in workspace: {s['title']!r}")
        ids[s["title"]] = s["space_id"]
    return ids


def genie_titles(root):
    """Titles of the Genie spaces defined in genie/*.json."""
    out = []
    for path in sorted(glob.glob(os.path.join(root, "genie", "*.json"))):
        with open(path, encoding="utf-8") as f:
            out.append(json.load(f)["title"])
    return out


def workspace_id(w):
    return str(w.get_workspace_id())


def metastore_id(w):
    return w.metastores.current().metastore_id


def check_identifier(name, value):
    if not re.fullmatch(r"[A-Za-z0-9_]+", value or ""):
        raise SystemExit(f"{name} must be a plain identifier (letters, digits, underscore): {value!r}")
