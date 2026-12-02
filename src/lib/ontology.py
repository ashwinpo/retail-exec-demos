"""GNC (demo) business ontology: tag policies, the GNC domain and subdomains, published Pages
(from ontology/pages/*.md), Page related-asset links, domain tags on assets and Genie spaces,
system certification status, and a Genie check.

Idempotent: domains are matched by tag_key, Pages by (domain, display_name), asset links are
re-created (the API returns the existing link), tags and certification are re-applied. Re-run
after any build: CREATE OR REPLACE on gold tables and metric views drops tags and certification.

Pages are written with {{catalog}} and {{schema}} placeholders; they are filled from the Target
at deploy time. Genie spaces, the metastore and the workspace id are looked up by name / API.
"""
import glob
import os
import re
import time
import uuid

from databricks.sdk.errors import DatabricksError
from databricks.sdk.service.sql import StatementState

from .common import genie_ids_by_title, genie_titles, log, metastore_id, paged, workspace_id

STEPS = ["domains", "pages", "links", "tags", "certify", "verify"]

TOP_TAG = "GNC"
TOP_SUBTITLE = "GNC (demo)"
TOP_DESCRIPTION = (
    "Demo domain for the New Year readiness story: definitions, owners and certified "
    "sources for growth, merchandising, store operations and finance questions. "
    "Synthetic data shaped like GNC."
)
# subdomain name -> (subtitle, description). Tag key is f"{TOP_TAG}/{name}".
SUBDOMAINS = {
    "Growth": ("Growth", "New Year season, lift, readiness and pace measures."),
    "Merchandising": ("Merchandising", "Owned brands, need states and product margin definitions."),
    "Store Operations": ("Store Operations", "Store and franchise definitions, cover and missed sales."),
    "Finance": ("Finance", "Net sales, gross margin and store comparability definitions."),
}
# Pages whose business owner names a subdomain are placed there when it exists,
# otherwise under the top-level GNC domain.
TABLE_DOMAIN = {
    "mv_sales": "Finance",
    "mv_owned_brand": "Merchandising",
    "mv_new_year_readiness": "Growth",
    "ny_weekly_signal": "Growth",
    "ny_need_state_lift": "Growth",
    "mv_store_traffic": "Store Operations",
    "ny_store_readiness": "Store Operations",
    "fact_missed_sales": "Store Operations",
    "dim_store": "Store Operations",
}
CERTIFIED_VIEWS = ["mv_sales", "mv_store_traffic", "mv_new_year_readiness", "mv_owned_brand"]
CERTIFIED_TABLES = ["business_glossary"]
GENIE_CHECK = {
    "space": "New Year Readiness",
    "question": "What does New Year Lift mean and how is it calculated?",
}


# ---------- domains and tag policies ----------

def ensure_tag_policy(w, key, description):
    try:
        w.api_client.do("GET", f"/api/2.1/tag-policies/{key}")
        return True
    except DatabricksError:
        pass
    try:
        w.api_client.do("POST", "/api/2.1/tag-policies", body={"tag_key": key, "description": description})
        log(f"  tag policy created: {key}")
        return True
    except DatabricksError as e:
        log(f"  tag policy NOT created: {key}: {e}")
        return False


def list_domains(w):
    return paged(w.api_client, "/api/2.0/domains", "domains", page_size=100)


def ensure_domain(w, existing, tag_key, subtitle, description, parent_id=None):
    hit = next((d for d in existing if d.get("tag_key") == tag_key), None)
    if hit:
        if hit.get("subtitle") != subtitle or hit.get("description") != description:
            w.api_client.do("PATCH", f"/api/2.0/domains/{hit['domain_id']}",
                            body={"subtitle": subtitle, "description": description},
                            query={"update_mask": "subtitle,description"})
            log(f"  domain updated: {tag_key}")
        return hit
    body = {"tag_key": tag_key, "subtitle": subtitle, "description": description}
    if parent_id:
        body["parent_domain_id"] = parent_id
    d = w.api_client.do("POST", "/api/2.0/domains", body=body)
    log(f"  domain created: {tag_key} {d['domain_id']}")
    existing.append(d)
    return d


def step_domains(w):
    log("domains")
    ensure_tag_policy(w, TOP_TAG, TOP_DESCRIPTION)
    existing = list_domains(w)
    top = ensure_domain(w, existing, TOP_TAG, TOP_SUBTITLE, TOP_DESCRIPTION)
    for name, (subtitle, desc) in SUBDOMAINS.items():
        key = f"{TOP_TAG}/{name}"
        if not ensure_tag_policy(w, key, desc):
            log(f"  subdomain {key} skipped (no tag policy); pages fall back to {TOP_TAG}")
            continue
        ensure_domain(w, existing, key, subtitle, desc, parent_id=top["domain_id"])
    return top


def resolve_domains(w):
    """Map tag key -> domain for every GNC domain that exists."""
    keys = {}
    for d in list_domains(w):
        tk = d.get("tag_key", "")
        if tk == TOP_TAG or tk.startswith(TOP_TAG + "/"):
            keys[tk] = d
    return keys


def domain_tag_for(name, available):
    """Tag key for a subdomain name, falling back to the top-level domain."""
    key = f"{TOP_TAG}/{name}"
    return key if key in available else TOP_TAG


# ---------- Pages ----------

def parse_page(path, t):
    with open(path, encoding="utf-8") as f:
        text = f.read()
    text = text.replace("{{catalog}}", t.catalog).replace("{{schema}}", t.schema)
    m = re.match(r"^---\n(.*?)\n---\n(.*)$", text, re.S)
    if not m:
        raise SystemExit(f"no front matter: {path}")
    meta = {}
    for line in m.group(1).splitlines():
        if ":" in line:
            k, v = line.split(":", 1)
            meta[k.strip()] = v.strip()
    return {
        "slug": os.path.splitext(os.path.basename(path))[0],
        "display_name": meta["display_name"],
        "business_owner": meta["business_owner"],
        "description": meta["description"],
        "synonyms": [s.strip() for s in meta.get("synonyms", "").split("|") if s.strip()],
        "tables": [s.strip() for s in meta.get("related_tables", "").split(",") if s.strip()],
        "genie": [s.strip() for s in meta.get("related_genie", "").split(",") if s.strip()],
        "body": m.group(2).strip() + "\n",
    }


def page_paths(t):
    return sorted(glob.glob(os.path.join(t.root, "ontology", "pages", "*.md")))


def list_pages(w):
    return paged(w.api_client, "/api/2.0/knowledge/pages", "pages", page_size=100)


def gnc_domain_names(domains):
    return {f"domains/{d['domain_id']}": tk for tk, d in domains.items()}


def step_pages(w, t, top_domain):
    """Create or update every Page. Returns {display_name: page_name}."""
    log("pages")
    me = w.current_user.me().id
    domains = resolve_domains(w)
    gnc_ids = gnc_domain_names(domains)
    names = {}
    existing = [p for p in list_pages(w) if p.get("domain") in gnc_ids]
    for path in page_paths(t):
        p = parse_page(path, t)
        tag = domain_tag_for(p["business_owner"], set(domains))
        target = f"domains/{domains[tag]['domain_id']}" if tag in domains else f"domains/{top_domain['domain_id']}"
        fields = {
            "domain": target,
            "display_name": p["display_name"],
            "description": p["description"],
            "body": p["body"],
            "synonyms": p["synonyms"],
            "state": "PUBLISHED",
        }
        hit = next((x for x in existing if x.get("display_name") == p["display_name"]), None)
        if hit:
            mask = "description,body,synonyms,state"
            if hit.get("domain") != target:
                mask += ",domain"
            page = w.api_client.do("PATCH", f"/api/2.0/knowledge/{hit['name']}",
                                   body={**fields, "name": hit["name"]}, query={"update_mask": mask})
            log(f"  updated: {p['display_name']} -> {tag}")
        else:
            page = w.api_client.do("POST", "/api/2.0/knowledge/pages",
                                   body={**fields, "owner_ids": [str(me)]},
                                   query={"request_id": str(uuid.uuid4())})
            log(f"  created: {p['display_name']} -> {tag} {page['name']}")
            existing.append(page)
        names[p["display_name"]] = page["name"]
    return names


def step_links(w, t):
    """Attach related assets to each Page. Links are idempotent on the server."""
    log("asset links")
    metastore = metastore_id(w)
    ws = workspace_id(w)
    genie = genie_ids_by_title(w)
    domains = resolve_domains(w)
    gnc_ids = gnc_domain_names(domains)
    pages = {p["display_name"]: p["name"] for p in list_pages(w) if p.get("domain") in gnc_ids}
    for path in page_paths(t):
        meta = parse_page(path, t)
        page_name = pages.get(meta["display_name"])
        if not page_name:
            log(f"  no page for {meta['display_name']}; run the pages step first")
            continue
        links = [("ASSET_TYPE_UC_TABLE", metastore, t.fqn(tbl)) for tbl in meta["tables"]]
        for g in meta["genie"]:
            if g in genie:
                links.append(("ASSET_TYPE_WORKSPACE_GENIE_AGENT", ws, genie[g]))
            else:
                log(f"  genie space {g!r} not in workspace; link skipped (run deploy_genie first)")
        ok, failed = 0, []
        for asset_type, scope, asset_id in links:
            try:
                w.api_client.do("POST", f"/api/2.0/knowledge/{page_name}/asset-link-categories/RELATED_ASSETS/asset-links",
                                body={"asset_type": asset_type, "asset_scope_id": scope, "asset_id": asset_id})
                ok += 1
            except DatabricksError as e:
                # Table links need USE CATALOG granted directly to the caller (group grants are not
                # resolved by the link service). Recorded, not fatal.
                failed.append(f"{asset_id}: {str(e).split('.')[0]}")
        log(f"  {meta['display_name']}: {ok} linked" + (f", blocked {failed}" if failed else ""))


# ---------- tags ----------

def set_uc_tag(w, entity_type, name, tag_key):
    body = {"entity_name": name, "entity_type": entity_type, "tag_key": tag_key, "tag_value": ""}
    try:
        w.api_client.do("POST", "/api/2.1/unity-catalog/entity-tag-assignments", body=body)
    except DatabricksError as e:
        if "already" not in str(e).lower():
            raise


def step_tags(w, t, domains_available):
    log("domain tags on assets")
    for table, sub in TABLE_DOMAIN.items():
        key = domain_tag_for(sub, domains_available)
        set_uc_tag(w, "tables", t.fqn(table), key)
        log(f"  {table} -> {key}")
    genie = genie_ids_by_title(w)
    for name in genie_titles(t.root):
        if name not in genie:
            log(f"  genie {name!r} not in workspace; not tagged (run deploy_genie first)")
            continue
        key = TOP_TAG
        try:
            w.api_client.do("POST", "/api/2.0/entity-tag-assignments",
                            body={"entity_type": "geniespaces", "entity_id": genie[name], "tag_key": key, "tag_value": ""})
            log(f"  genie {name} -> {key}")
        except DatabricksError as e:
            if "already" not in str(e).lower():
                log(f"  genie {name} NOT tagged: {e}")


# ---------- certification and SQL ----------

def run_sql(w, warehouse_id, stmt):
    r = w.statement_execution.execute_statement(statement=stmt, warehouse_id=warehouse_id, wait_timeout="50s")
    while r.status.state in (StatementState.PENDING, StatementState.RUNNING):
        time.sleep(2)
        r = w.statement_execution.get_statement(r.statement_id)
    if r.status.state != StatementState.SUCCEEDED:
        raise RuntimeError(f"{stmt[:80]}: {r.status.error.message if r.status.error else r.status}")
    return r


def step_certify(w, t):
    log("certification (system.certification_status)")
    for v in CERTIFIED_VIEWS:
        run_sql(w, t.warehouse_id, f"SET TAG ON VIEW {t.fqn(v)} `system.certification_status` = `certified`")
        log(f"  certified view {v}")
    for tbl in CERTIFIED_TABLES:
        run_sql(w, t.warehouse_id, f"SET TAG ON TABLE {t.fqn(tbl)} `system.certification_status` = `certified`")
        log(f"  certified table {tbl}")


# ---------- verify ----------

def step_verify(w, t):
    log("verify")
    domains = resolve_domains(w)
    gnc_ids = gnc_domain_names(domains)
    log(f"  GNC domains: {', '.join(sorted(domains))}")
    for p in list_pages(w):
        if p.get("domain") in gnc_ids:
            log(f"  page {p['display_name']}  {p['name']}  {p['state']}  {gnc_ids[p['domain']]}")
    genie = genie_ids_by_title(w)
    if GENIE_CHECK["space"] not in genie:
        log(f"  genie check skipped: space {GENIE_CHECK['space']!r} not in workspace")
        return
    msg = w.genie.start_conversation_and_wait(space_id=genie[GENIE_CHECK["space"]], content=GENIE_CHECK["question"])
    text = "\n".join(a.text.content for a in (msg.attachments or []) if a.text and a.text.content)
    if not text:
        text = msg.content or ""
    log(f"  genie question: {GENIE_CHECK['question']}")
    log(f"  genie answer: {text.strip()}")


# ---------- entry point ----------

def run(w, t, steps=None):
    steps = list(steps or STEPS)
    unknown = [s for s in steps if s not in STEPS]
    if unknown:
        raise SystemExit(f"unknown step(s): {unknown}; choose from {STEPS}")
    log(f"workspace {w.config.host} | {t.catalog}.{t.schema} | warehouse {t.warehouse_id}")
    if "domains" in steps:
        top = step_domains(w)
    else:
        top = next((d for d in list_domains(w) if d.get("tag_key") == TOP_TAG), None)
        if top is None:
            raise SystemExit(f"no {TOP_TAG!r} domain in this workspace; run the domains step first")
    if "pages" in steps:
        step_pages(w, t, top)
    if "links" in steps:
        step_links(w, t)
    if "tags" in steps:
        step_tags(w, t, set(resolve_domains(w)))
    if "certify" in steps:
        step_certify(w, t)
    if "verify" in steps:
        step_verify(w, t)
