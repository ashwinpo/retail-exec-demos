"""Assortment & Science Workbench: FastAPI backend for the static prototype UI.

Reads the governed tables and views built by sql/core/60_workbench.sql through the SQL warehouse,
as the app's service principal (or the caller's identity for writes, when forwarded). Writes go to Delta
write-back tables in the same schema. Ask goes to a Genie space when one is configured.
"""
import json
import os
import re
import threading
import time
import uuid

from databricks.sdk import WorkspaceClient
from databricks.sdk.service.sql import StatementParameterListItem, StatementState
from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field

HERE = os.path.dirname(os.path.abspath(__file__))
STATIC = os.path.join(HERE, "static")

CATALOG = os.environ.get("WORKBENCH_CATALOG", "")
SCHEMA = os.environ.get("WORKBENCH_SCHEMA", "dbx_exec_demo")
WAREHOUSE_ID = os.environ.get("WORKBENCH_WAREHOUSE_ID", "")
GENIE_SPACE_ID = os.environ.get("WORKBENCH_GENIE_SPACE_ID", "")
CACHE_SECONDS = int(os.environ.get("WORKBENCH_CACHE_SECONDS", "60"))

for name, value in [("WORKBENCH_CATALOG", CATALOG), ("WORKBENCH_SCHEMA", SCHEMA), ("WORKBENCH_WAREHOUSE_ID", WAREHOUSE_ID)]:
    if not value:
        raise RuntimeError(f"{name} is not set")
    if not re.fullmatch(r"[A-Za-z0-9_]+", value):
        raise RuntimeError(f"{name} must be a plain identifier")

FQ = f"{CATALOG}.{SCHEMA}"
w = WorkspaceClient()
app = FastAPI(title="Assortment & Science Workbench")
_cache = {"at": 0.0, "data": None}
_lock = threading.Lock()


# ---------- SQL helper ----------
def run_sql(statement, params=None):
    """Run one statement on the warehouse and return rows as dicts (all values as strings or None)."""
    kwargs = {"statement": statement, "warehouse_id": WAREHOUSE_ID, "wait_timeout": "50s"}
    if params:
        kwargs["parameters"] = [StatementParameterListItem(name=k, value=str(v)) for k, v in params.items()]
    r = w.statement_execution.execute_statement(**kwargs)
    deadline = time.time() + 600
    while r.status.state in (StatementState.PENDING, StatementState.RUNNING):
        if time.time() > deadline:
            raise HTTPException(504, "The warehouse did not finish in time")
        time.sleep(1.5)
        r = w.statement_execution.get_statement(r.statement_id)
    if r.status.state != StatementState.SUCCEEDED:
        msg = r.status.error.message if r.status.error else str(r.status.state)
        raise HTTPException(502, f"SQL failed: {msg[:300]}")
    if not r.manifest or not r.result or not r.result.data_array:
        return []
    cols = [c.name for c in r.manifest.schema.columns]
    return [dict(zip(cols, row)) for row in r.result.data_array]


def f(v, d=0.0):
    """Number from a SQL string value."""
    try:
        return float(v) if v is not None else d
    except (TypeError, ValueError):
        return d


def slug(name):
    return re.sub(r"[^a-z0-9]+", "-", (name or "").lower()).strip("-")


def pct_list(rows, key):
    total = sum(f(r[key]) for r in rows) or 1
    return {r["band"]: round(100 * f(r[key]) / total) for r in rows}


# ---------- workbench payload ----------
def build_payload():
    asof = run_sql(f"SELECT CAST(asof AS STRING) AS asof FROM {FQ}.v_asof")[0]["asof"]
    counts = run_sql(f"""SELECT (SELECT count(*) FROM {FQ}.v_active_product) AS active,
        (SELECT count(DISTINCT product_id) FROM {FQ}.need_state_tags) AS tagged""")[0]
    tag_bands = run_sql(f"SELECT band, count(*) AS n FROM {FQ}.v_need_tag_counted GROUP BY band")
    tag_dist = {k.lower(): v for k, v in pct_list(tag_bands, "n").items()}
    fit_rows = run_sql(f"SELECT fit, count(*) AS n FROM {FQ}.equivalent_pairs GROUP BY fit")
    fit_total = sum(f(r["n"]) for r in fit_rows) or 1
    fit = {"same": 0, "close": 0, "none": 0}
    for r in fit_rows:
        key = "same" if r["fit"] == "Same use & format" else "close" if r["fit"] == "Close alternative" else "none"
        fit[key] = round(100 * f(r["n"]) / fit_total)
    dq_flag = run_sql(f"SELECT products_all, products_active, note FROM {FQ}.data_quality_flags")[0]
    runs = run_sql(f"""SELECT CAST(max(run_ts) AS STRING) AS tags_ts FROM {FQ}.need_state_tags""")[0]
    pair_runs = run_sql(f"SELECT CAST(max(run_ts) AS STRING) AS pairs_ts FROM {FQ}.equivalent_pairs")[0]

    trend_rows = run_sql(f"""SELECT dim_type, dim_id, CAST(month_start AS STRING) AS m, is_owned, net_sales
        FROM {FQ}.v_trend_month WHERE dim_type = 'category' AND dim_id = 'Creatine' ORDER BY m""")
    owned_month = run_sql(f"""SELECT CAST(date_trunc('month', d.business_date) AS STRING) AS m,
        sum(CASE WHEN p.is_owned THEN d.net_sales END) / sum(d.net_sales) * 100 AS share
        FROM {FQ}.product_day_sales d JOIN {FQ}.v_active_product p ON p.product_id = d.product_id
        CROSS JOIN {FQ}.v_asof a WHERE d.business_date > a.asof - 365 GROUP BY 1 ORDER BY 1""")

    cats = run_sql(f"SELECT * FROM {FQ}.v_category_kpi ORDER BY net52 DESC")
    uncov = {r["category_name"]: f(r["uncovered_index"]) for r in run_sql(f"SELECT * FROM {FQ}.v_category_uncovered")}
    categories = []
    for r in cats:
        categories.append({
            "id": slug(r["category_name"]), "name": r["category_name"], "weight": round(f(r["net52"])),
            "ownedShare": round(f(r["owned_share_pct"])), "marginIndex": round(f(r["margin_index"])),
            "momentum": round(f(r["momentum_pct"]), 1), "uncovered": round(uncov.get(r["category_name"], 0)),
        })
    cat_id = {c["name"]: c["id"] for c in categories}

    pair_rows = run_sql(f"""SELECT e.pair_id AS id, e.tp_name AS tp, e.owned_name AS owned, e.fit, e.reason,
        coalesce(s.status, 'Proposed') AS status, p.category_name AS category, e.judge_score AS score
        FROM {FQ}.equivalent_pairs e
        JOIN {FQ}.v_active_product p ON p.product_id = e.tp_product_id
        LEFT JOIN {FQ}.v_pair_status s ON s.pair_id = e.pair_id""")
    pairs = {}
    for r in pair_rows:
        cid = cat_id.get(r["category"])
        if not cid:
            continue
        pairs.setdefault(cid, []).append({
            "id": r["id"], "tp": r["tp"], "owned": r["owned"], "fit": r["fit"], "reason": r["reason"],
            "status": r["status"], "score": round(f(r["score"]), 2) if r["score"] is not None else None,
        })

    need_rows = run_sql(f"SELECT * FROM {FQ}.v_need_kpi ORDER BY momentum_pct DESC")
    need_states = [{
        "id": r["label_id"], "name": r["label"], "tagged": int(f(r["tagged"])),
        "ownedShare": round(f(r["owned_share_pct"])), "momentum": round(f(r["momentum_pct"]), 1),
        "mix": [int(f(r["mix_high"])), int(f(r["mix_medium"])), int(f(r["mix_low"]))],
    } for r in need_rows]

    story_need = next((n for n in need_states if n["tagged"] >= 20), None)
    glp_rows = run_sql(f"SELECT * FROM {FQ}.v_rule_current WHERE rule_id = 'glp1-companion' ORDER BY updated_ts DESC LIMIT 1")
    matches = run_sql(f"SELECT count(*) AS n FROM {FQ}.glp1_rule_match")[0]["n"]
    g = glp_rows[0] if glp_rows else {}
    glp1 = {
        "name": "GLP-1 companion",
        "status": f"{g.get('status', 'Draft')}, needs Merchandising sign-off",
        "owner": g.get("owner", "Merchandising"),
        "matches": int(f(matches)),
        "summary": g.get("definition", ""),
        "criteria": json.loads(g.get("criteria_json") or "[]"),
        "lastEdited": f"{g.get('version', 'v0.1')}, updated {str(g.get('updated_ts') or '')[:10]}",
    }

    products = [{
        "need": r["need"], "name": r["name"], "source": r["source"], "quote": r["quote"] or "",
        "conf": round(f(r["conf"]), 2), "product_id": r["product_id"],
    } for r in run_sql(f"""SELECT t.label_id AS need, p.product_name AS name, p.brand_owner AS source,
        p.item_description AS quote, t.confidence AS conf, t.product_id
        FROM {FQ}.need_state_tags t JOIN {FQ}.v_active_product p ON p.product_id = t.product_id""")]

    lots = [{
        "id": r["lot_id"], "product": r["product"], "category": r["category"], "dc": r["dc"],
        "days": int(f(r["days"])), "onHand": int(f(r["on_hand"])), "pace": round(f(r["pace"]), 3),
        "transferTo": r["transfer_to"], "product_id": r["product_id"], "dc_id": r["dc_id"],
    } for r in run_sql(f"SELECT * FROM {FQ}.v_lot_action WHERE days BETWEEN 0 AND 90")]

    insights = {r["story"]: r["headline"] for r in run_sql(f"SELECT story, headline FROM {FQ}.v_insight")}
    dq_products = [{"product_id": r["product_id"], "name": r["product_name"], "brand": r["brand_name"]} for r in run_sql(
        f"""SELECT CAST(product_id AS STRING) AS product_id, product_name, brand_name FROM {FQ}.v_active_product
        WHERE brand_name LIKE 'GNC%' AND is_gnc_private_label IS NULL ORDER BY product_name LIMIT 200""")]

    # deep-dive aggregates for the See steps
    form_rows = run_sql(f"SELECT * FROM {FQ}.v_category_form_margin WHERE category_name = 'Creatine' ORDER BY form, is_owned")
    forms = {}
    for r in form_rows:
        forms.setdefault(r["form"], {})["ours" if r["is_owned"] in ("true", True) else "others"] = r
    form_names = [k for k in forms if forms[k].get("ours") or forms[k].get("others")]
    channel_rows = run_sql(f"SELECT * FROM {FQ}.v_category_channel_growth WHERE category_name = 'Creatine'")
    channels = ["Store", "Web", "Marketplace"]
    ch = {c: {} for c in channels}
    for r in channel_rows:
        ch.setdefault(r["channel"], {})["ours" if r["is_owned"] in ("true", True) else "others"] = f(r["growth_pct"])
    top_creatine = run_sql(f"SELECT * FROM {FQ}.v_dim_top_product WHERE dim_type = 'category' AND dim_id = 'Creatine' AND rk <= 8 ORDER BY rk")
    winners = run_sql(f"SELECT * FROM {FQ}.v_tp_winner WHERE category_name = 'Creatine' AND rk <= 5 ORDER BY rk")
    need_id = story_need["id"] if story_need else None
    need_trend = run_sql(f"""SELECT CAST(month_start AS STRING) AS m, is_owned, net_sales FROM {FQ}.v_trend_month
        WHERE dim_type = 'need' AND dim_id = '{need_id}' ORDER BY m""") if need_id else []
    need_top = run_sql(f"SELECT * FROM {FQ}.v_dim_top_product WHERE dim_type = 'need' AND dim_id = '{need_id}' AND rk <= 6 ORDER BY rk") if need_id else []
    dq_need = run_sql(f"SELECT * FROM {FQ}.v_dq_effect WHERE dim_type = 'need' AND dim_id = '{need_id}'") if need_id else []

    def form_index(entry):
        o, t = entry.get("ours"), entry.get("others")
        return round(f(o["margin_rate"]) / f(t["margin_rate"]) * 100) if o and t and f(t["margin_rate"]) else 0

    def series(rows, owned):
        by = {}
        for r in rows:
            if (r["is_owned"] in ("true", True)) == owned:
                by[r["m"][:7]] = by.get(r["m"][:7], 0) + f(r["net_sales"])
        return [round(by[k]) for k in sorted(by)]

    def month_labels(rows):
        out = []
        for m in sorted({r["m"][:7] for r in rows}):
            y, mo = m.split("-")
            out.append(time.strftime("%b %y", time.strptime(f"{y}-{mo}-01", "%Y-%m-%d")))
        return out

    creat_months = month_labels(trend_rows)
    need_months = month_labels(need_trend)
    dq = dq_need[0] if dq_need else {}
    story_need_mix = next((n for n in need_states if n["id"] == need_id), {"mix": [0, 0, 0]})

    deep = {
        "brand": {
            "trend": {"months": creat_months, "ours": series(trend_rows, True), "others": series(trend_rows, False)},
            "topProducts": [{"name": r["product_name"], "owned": r["is_owned"] in ("true", True), "share": round(f(r["share_pct"]), 1)} for r in top_creatine],
            "forms": form_names,
            "formMargin": {
                "ours": [form_index(forms[k]) for k in form_names],
                "others": [100 for _ in form_names],
                "nOurs": [int(f(forms[k].get("ours", {}).get("products", 0))) for k in form_names],
                "nOthers": [int(f(forms[k].get("others", {}).get("products", 0))) for k in form_names],
            },
            "channels": {"groups": channels, "ours": [round(f(ch[c].get("ours"))) for c in channels], "others": [round(f(ch[c].get("others"))) for c in channels]},
            "winners": [{"name": r["product_name"], "growth": f(r["growth_pct"]), "alt": r["alt_name"]} for r in winners],
        },
        "need": {
            "id": need_id,
            "trend": {"months": need_months, "ours": series(need_trend, True), "others": series(need_trend, False)},
            "topProducts": [{"name": r["product_name"], "owned": r["is_owned"] in ("true", True), "share": round(f(r["share_pct"]), 1), "conf": round(f(r["confidence"]), 2)} for r in need_top],
            "tagMix": {"high": story_need_mix["mix"][0], "medium": story_need_mix["mix"][1], "low": story_need_mix["mix"][2], "tagged": story_need_mix.get("tagged", 0)},
            "dq": {"before": round(f(dq.get("owned_before_pct"))), "after": round(f(dq.get("owned_after_pct"))), "flagged": int(f(dq.get("unflagged_products"), 0))},
        },
    }

    meta = {
        "snapshot": f"Data as of {asof}",
        "inScope": int(f(counts["active"])),
        "taggedCount": int(f(counts["tagged"])),
        "privateLabelGap": int(f(dq_flag.get("products_active"))),
        "bands": {"high": 0.90, "medium": 0.70},
        "tagDist": {"high": tag_dist.get("high", 0), "medium": tag_dist.get("medium", 0), "low": tag_dist.get("low", 0)},
        "pairFit": fit,
        "ownedTrend": [round(f(r["share"]), 1) for r in owned_month],
        "ruleVersion": g.get("version", "v0.1"),
        "tagsRun": runs["tags_ts"], "pairsRun": pair_runs["pairs_ts"],
        "genie": bool(GENIE_SPACE_ID),
    }
    return {
        "meta": meta, "categories": categories, "pairs": pairs, "needStates": need_states,
        "glp1": glp1, "products": products, "lots": lots, "insights": insights, "deep": deep, "dqProducts": dq_products,
    }


def cached_payload(force=False):
    with _lock:
        if not force and _cache["data"] is not None and time.time() - _cache["at"] < CACHE_SECONDS:
            return _cache["data"]
        data = build_payload()
        _cache.update({"at": time.time(), "data": data})
        return data


def reviewer(request: Request):
    return request.headers.get("x-forwarded-email") or "app-user"


# ---------- routes ----------
@app.get("/api/health")
def health():
    return {"ok": True}


@app.get("/api/workbench")
def workbench():
    return JSONResponse(cached_payload())


class PairDecision(BaseModel):
    pair_id: str = Field(pattern=r"^[0-9a-f]{32}$")
    decision: str = Field(pattern=r"^(Confirmed|Rejected|Proposed)$")
    reason: str = Field(default="", max_length=500)


class StewardDecision(BaseModel):
    product_id: str = Field(max_length=40)
    need_label: str = Field(max_length=120)
    decision: str = Field(pattern=r"^(Approved|Rejected|DataFixRequested|ScopeRequested|Assigned|Dismissed)$")
    reason: str = Field(default="", max_length=500)


class ActionProposal(BaseModel):
    lot_id: str = Field(max_length=40)
    product_id: str = Field(max_length=40)
    dc_id: str = Field(max_length=20)
    action: str = Field(pattern=r"^(Transfer|Promote|Mark down|OK)$")
    target_dc: str | None = Field(default=None, max_length=20)
    reason: str = Field(default="", max_length=500)


class RuleDraft(BaseModel):
    rule_id: str = Field(default="glp1-companion", max_length=60)
    definition: str = Field(max_length=1000)
    criteria: list[str] = Field(max_length=10)
    reason: str = Field(default="", max_length=500)


class AskBody(BaseModel):
    question: str = Field(min_length=1, max_length=500)
    context: dict = Field(default_factory=dict)


@app.post("/api/decisions/pair")
def decide_pair(body: PairDecision, request: Request):
    decision_id = uuid.uuid4().hex
    payload = json.dumps(body.model_dump())
    run_sql(f"""INSERT INTO {FQ}.review_pair (decision_id, pair_id, decision, reason, reviewer, decided_ts, payload)
        VALUES (:decision_id, :pair_id, :decision, :reason, :reviewer, current_timestamp(), :payload)""",
        {"decision_id": decision_id, "pair_id": body.pair_id, "decision": body.decision, "reason": body.reason,
         "reviewer": reviewer(request), "payload": payload})
    cached_payload(force=True)
    return {"ok": True, "decision_id": decision_id}


@app.post("/api/decisions/steward")
def decide_steward(body: StewardDecision, request: Request):
    decision_id = uuid.uuid4().hex
    run_sql(f"""INSERT INTO {FQ}.steward_task (decision_id, product_id, need_label, decision, reason, reviewer, decided_ts, payload)
        VALUES (:decision_id, :product_id, :need_label, :decision, :reason, :reviewer, current_timestamp(), :payload)""",
        {"decision_id": decision_id, "product_id": body.product_id, "need_label": body.need_label, "decision": body.decision,
         "reason": body.reason, "reviewer": reviewer(request), "payload": json.dumps(body.model_dump())})
    cached_payload(force=True)
    return {"ok": True, "decision_id": decision_id}


@app.post("/api/decisions/action")
def propose_action(body: ActionProposal, request: Request):
    decision_id = uuid.uuid4().hex
    run_sql(f"""INSERT INTO {FQ}.proposed_action (decision_id, lot_id, product_id, dc_id, action, target_dc, reason, reviewer, decided_ts, payload)
        VALUES (:decision_id, :lot_id, :product_id, :dc_id, :action, :target_dc, :reason, :reviewer, current_timestamp(), :payload)""",
        {"decision_id": decision_id, "lot_id": body.lot_id, "product_id": body.product_id, "dc_id": body.dc_id,
         "action": body.action, "target_dc": body.target_dc or "", "reason": body.reason, "reviewer": reviewer(request),
         "payload": json.dumps(body.model_dump())})
    return {"ok": True, "decision_id": decision_id}


@app.post("/api/decisions/rule")
def save_rule(body: RuleDraft, request: Request):
    decision_id = uuid.uuid4().hex
    n = run_sql(f"SELECT count(*) + 1 AS n FROM {FQ}.v_rule_current WHERE rule_id = :rule_id", {"rule_id": body.rule_id})[0]["n"]
    version = f"v0.{n}"
    run_sql(f"""INSERT INTO {FQ}.rule_version (decision_id, rule_id, version, definition, criteria_json, status, reason, reviewer, decided_ts, payload)
        VALUES (:decision_id, :rule_id, :version, :definition, :criteria, 'Draft', :reason, :reviewer, current_timestamp(), :payload)""",
        {"decision_id": decision_id, "rule_id": body.rule_id, "version": version, "definition": body.definition,
         "criteria": json.dumps(body.criteria), "reason": body.reason, "reviewer": reviewer(request),
         "payload": json.dumps(body.model_dump())})
    cached_payload(force=True)
    return {"ok": True, "decision_id": decision_id, "version": version, "status": "Draft"}


@app.get("/api/activity")
def activity():
    rows = run_sql(f"SELECT CAST(ts AS STRING) AS ts, kind, who, decision, target, reason FROM {FQ}.v_activity ORDER BY ts DESC LIMIT 100")
    return {"rows": rows}


@app.post("/api/ask")
def ask(body: AskBody):
    if not GENIE_SPACE_ID:
        raise HTTPException(503, "Genie space is not configured")
    ctx = body.context or {}
    prefix = ""
    if ctx.get("story"):
        checks = ctx.get("checks") or []
        prefix = f"Context: step {ctx.get('story')}, {ctx.get('claim', '')}. Checks ticked: {sum(1 for c in checks if c)} of {len(checks)}. Question: "
    try:
        msg = w.genie.start_conversation_and_wait(GENIE_SPACE_ID, prefix + body.question)
    except Exception as exc:  # the UI falls back to saved answers
        raise HTTPException(502, f"Genie did not answer: {str(exc)[:200]}")
    text, sql = [], None
    for a in (msg.attachments or []):
        if a.text and a.text.content:
            text.append(a.text.content)
        if a.query and a.query.query:
            sql = a.query.query
    return {"text": "\n".join(text) or "Genie returned no text for this question.", "sql": sql}


@app.get("/")
def index():
    return FileResponse(os.path.join(STATIC, "index.html"))


app.mount("/", StaticFiles(directory=STATIC, html=True), name="static")
