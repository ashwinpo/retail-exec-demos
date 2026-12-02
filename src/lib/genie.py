"""Create or update the New Year Genie spaces from genie/*.json.

A space whose title already exists is updated in place (PATCH); otherwise it is created (POST).
Config SQL uses {catalog} and {schema}. The text DATE'{asof}' becomes a live subquery for the
data as-of date, so answers never hard-code a date.
"""
import glob
import json
import os
import uuid

from .common import genie_ids_by_title, log

ASOF = "(SELECT max(business_date) FROM {catalog}.{schema}.fact_sales_daily)"


def gid():
    return uuid.uuid4().hex


def fill(text, catalog, schema):
    text = text.replace("DATE'{asof}'", ASOF)
    return text.replace("{catalog}", catalog).replace("{schema}", schema)


def by_id(items):
    # the API rejects lists that are not sorted by id
    return sorted(items, key=lambda x: x["id"])


def serialize(cfg, catalog, schema):
    tables = sorted(f"{catalog}.{schema}.{t}" for t in cfg["tables"])
    return {
        "version": 2,
        "config": {"sample_questions": by_id([{"id": gid(), "question": [q]} for q in cfg["samples"]])},
        "data_sources": {"tables": [{"identifier": t} for t in tables]},
        "instructions": {
            "text_instructions": [{"id": gid(), "content": [cfg["instructions"]]}],
            "example_question_sqls": by_id([
                {"id": gid(), "question": [q], "sql": [fill(sql, catalog, schema)]} for q, sql in cfg["examples"]
            ]),
        },
        "benchmarks": {
            "questions": by_id([
                {"id": gid(), "question": [q], "answer": [{"format": "SQL", "content": [fill(sql, catalog, schema)]}]}
                for q, sql in cfg["benchmarks"]
            ])
        },
    }


def deploy(w, t, only=None):
    """Create or update every genie/*.json space in the workspace behind `w`, writing into t.catalog.t.schema."""
    host = w.config.host.rstrip("/")
    existing = genie_ids_by_title(w)
    for path in sorted(glob.glob(os.path.join(t.root, "genie", "*.json"))):
        name = os.path.splitext(os.path.basename(path))[0]
        if only and only != name:
            continue
        with open(path, encoding="utf-8") as f:
            cfg = json.load(f)
        body = {
            "title": cfg["title"],
            "description": cfg["description"],
            "warehouse_id": t.warehouse_id,
            "serialized_space": json.dumps(serialize(cfg, t.catalog, t.schema)),
        }
        if cfg["title"] in existing:
            space_id = existing[cfg["title"]]
            w.api_client.do("PATCH", f"/api/2.0/genie/spaces/{space_id}", body=body)
            action = "updated"
        else:
            r = w.api_client.do("POST", "/api/2.0/genie/spaces", body=body)
            space_id = r.get("space_id") or r.get("id")
            action = "created"
        log(f"{action}: {cfg['title']} | space_id={space_id} | {host}/genie/rooms/{space_id}")
