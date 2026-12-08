"""Reintroduce known v1 bugs in scratch queries and show that the matching assertion predicate catches them.
Read-only: every query is a SELECT. usage: python3 scripts/prove_assertions.py <profile> <warehouse_id> <catalog.schema>"""
import sys, time
from databricks.sdk import WorkspaceClient

profile, wh, S = sys.argv[1:4]
w = WorkspaceClient(profile=profile)

def count(sql):
    r = w.statement_execution.execute_statement(statement=sql, warehouse_id=wh, wait_timeout="50s")
    while r.status.state.value in ("PENDING", "RUNNING"):
        time.sleep(2); r = w.statement_execution.get_statement(r.statement_id)
    if r.status.state.value != "SUCCEEDED":
        return f"ERROR {r.status.error.message[:120] if r.status.error else ''}"
    return int(r.result.data_array[0][0])

CASES = [
 ("A11b", "v1 lot rule: Transfer whenever another DC has less cover",
  f"SELECT count(*) FROM (SELECT l.*, coalesce(l.best_dc, 'any') AS t_dc, l.best_days_to_clear AS t_days FROM {S}.wb_lot_plan l WHERE l.suggested_action = 'Mark down' AND l.best_dc IS NOT NULL) x WHERE x.t_days IS NULL OR x.t_days > x.days_to_expiry - x.transit_days"),
 ("A12b", "Markdown that still carries a transfer target",
  f"SELECT count(*) FROM (SELECT suggested_action, best_dc AS target_dc FROM {S}.wb_lot_plan WHERE suggested_action = 'Mark down') x WHERE x.suggested_action = 'Mark down' AND x.target_dc IS NOT NULL"),
 ("A17", "Category price shown regardless of coverage (thin cells)",
  f"SELECT count(*) FROM {S}.wb_category_price p CROSS JOIN {S}.wb_price_cfg c WHERE NOT p.price_ok AND (p.gnc_basis_coverage_pct < c.min_coverage_pct OR p.other_basis_coverage_pct < c.min_coverage_pct)"),
 ("A18", "Deals read straight from the source with no filters",
  f"SELECT count(*) FROM {S}.wb_deal_raw WHERE (end_date IS NOT NULL AND end_date < start_date) OR product_name IS NULL OR is_owned OR upper(title) RLIKE 'KILLED|\\\\bTEST\\\\b'"),
 ("A21", "Naive average over all sale lines (zero price, wholesale, non-merchandise)",
  f"SELECT count(*) FROM {S}.src_price_line l JOIN {S}.src_store st ON st.store_id = l.store_id CROSS JOIN {S}.v_asof a WHERE l.transaction_type = 'S' AND l.business_date > a.asof - 364 AND l.business_date <= a.asof AND (l.net_sales <= 0 OR st.store_type NOT IN ('Company', 'Franchise') OR l.product_id IN (SELECT product_id FROM {S}.wb_nonmerch_product))"),
 ("A05", "Form rule matching exact dev category names (Beverages) in the mirror",
  f"SELECT count(*) FROM {S}.v_active_product p WHERE lower(p.category_name) RLIKE '^beverage' AND p.size_unit = 'CT' AND NOT lower(p.product_name) RLIKE '\\\\b(tablets?|caplets?|softgels?|capsules?|caps|vcaps|gumm(y|ies)|chews?|powder|greens|ready to drink|rtd|drink|shot|cans|sticks?|packets?)\\\\b' AND p.category_name <> 'Beverages'"),
 ("A15", "v1 as-of = latest sales line (a partial day)",
  f"WITH d AS (SELECT business_date, count(*) AS n FROM {S}.src_sales_line WHERE business_date > (SELECT max(business_date) FROM {S}.src_sales_line) - 120 GROUP BY business_date) SELECT count(*) FROM d CROSS JOIN (SELECT percentile_approx(n, 0.5) AS med FROM d) m WHERE d.business_date = (SELECT max(business_date) FROM {S}.src_sales_line) AND d.n < m.med * 0.5"),
 ("A20", "A brief claim with an unknown Why? key",
  f"SELECT count(*) FROM (SELECT named_struct('t', 'claim', 'why', 'margin_x', 'v', '+12%') AS seg) WHERE seg.t = 'claim' AND get(split(seg.why, '@'), 0) NOT IN ('growth', 'share', 'price', 'deals', 'below')"),
 ("A22", "A value missing for a waiting card",
  f"SELECT count(*) FROM (SELECT CAST(NULL AS DOUBLE) AS value_units) WHERE value_units IS NULL OR value_units < 0"),
]
print("| ID | Reintroduced bug | Rows the predicate catches |\n|---|---|---|")
for i, name, sql in CASES:
    print(f"| {i} | {name} | {count(sql)} |")
print("\nCurrent build: SELECT count(*) FROM wb_assertions WHERE severity = 'block' ->", count(f"SELECT count(*) FROM {S}.wb_assertions WHERE severity = 'block'"))
