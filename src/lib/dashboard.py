"""Render the New Year Readiness Lakeview dashboard for a target catalog.schema and deploy it.

The source file (dashboards/new_year_readiness.lvdash.json) is the mirror export and is never
modified. Rendering is a text replacement of the source catalog.schema prefix. The source pair is
detected from the three-part table names in the file, so no workspace value is written in code.

Deploy is create-or-update by display name. Updating an existing dashboard needs
allow_update_existing=True, and writing needs apply=True. Without apply, nothing is written.
"""
import json
import os
import re

from databricks.sdk.service.dashboards import Dashboard

from .common import check_identifier, log

SOURCE_REL = os.path.join("dashboards", "new_year_readiness.lvdash.json")
DISPLAY_NAME = "New Year Readiness"
THREE_PART = re.compile(r"\b([A-Za-z_]\w*)\.([A-Za-z_]\w*)\.[A-Za-z_]\w*")


def source_path(root, rel=SOURCE_REL):
    return os.path.join(root, rel)


def detect_source(text):
    pairs = {(m.group(1), m.group(2)) for m in THREE_PART.finditer(text)}
    if len(pairs) != 1:
        raise SystemExit(f"expected one source catalog.schema in dashboard, found {sorted(pairs)}")
    return pairs.pop()


def render(text, catalog, schema):
    """Return (rendered_text, replacement_count). Output is still valid JSON."""
    check_identifier("catalog", catalog)
    check_identifier("schema", schema)
    src_cat, src_sch = detect_source(text)
    old, new = f"{src_cat}.{src_sch}.", f"{catalog}.{schema}."
    count = text.count(old)
    out = text.replace(old, new)
    if old != new and old in out:
        raise SystemExit("source catalog.schema still present after render")
    json.loads(out)
    return out, count


def find_by_name(w, name):
    hits = [d for d in w.lakeview.list() if d.display_name == name]
    if len(hits) > 1:
        raise SystemExit(f"more than one dashboard named {name!r}: {[d.dashboard_id for d in hits]}")
    return hits[0] if hits else None


def deploy(w, rendered, t, display_name=DISPLAY_NAME, apply=False, allow_update_existing=False):
    """Create or update the dashboard by display name, set its warehouse and publish with embedded credentials."""
    host = w.config.host.rstrip("/")
    hit = find_by_name(w, display_name)
    action = "update" if hit else "create"
    log(f"workspace {host} | {t.catalog}.{t.schema} | warehouse {t.warehouse_id} | {display_name!r}")
    if hit:
        log(f"  existing dashboard: {hit.dashboard_id} ({hit.path})")
    if action == "update" and not allow_update_existing:
        msg = "BLOCKED: an existing dashboard would be updated. Pass --allow-update-existing to do that."
        if apply:
            raise SystemExit(msg)
        log(f"  {msg}")
        return None
    if not apply:
        log(f"  dry run: would {action} {display_name!r}; re-run with --apply to write")
        return None

    body = Dashboard(display_name=display_name, serialized_dashboard=rendered, warehouse_id=t.warehouse_id)
    if action == "update":
        w.lakeview.update(hit.dashboard_id, body)
        dashboard_id = hit.dashboard_id
        log(f"  updated: {dashboard_id}")
    else:
        dashboard_id = w.lakeview.create(body).dashboard_id
        log(f"  created: {dashboard_id}")
    w.lakeview.publish(dashboard_id, embed_credentials=True, warehouse_id=t.warehouse_id)
    log(f"  published: {host}/dashboardsv3/{dashboard_id}/published")
    return dashboard_id
