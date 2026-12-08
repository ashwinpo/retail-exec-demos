-- Data-quality assertions for the Assortment Workbench. Each row of wb_assertions is a failure.
-- severity 'block' stops the snapshot build (68_workbench_snapshot.sql opens with a gate on block rows);
-- 'warn' is shown in the build output and the app's Evidence panel but does not stop the build.
-- Run after 65_workbench_app.sql, 70_workbench_price.sql (and 67 in customer dev), before 68_workbench_snapshot.sql.
-- IDs match docs/V2_GROUNDWORK.md section 1.4. Writes only views. Parameterised with {{catalog}}.{{schema}}.

INSERT INTO {{catalog}}.{{schema}}.workbench_config (key, value, note)
SELECT s.key, s.value, s.note FROM (SELECT * FROM VALUES
  ('form_other_max_pct', '15', 'Most share of active products allowed to fall into form Other before the build warns')
) AS s(key, value, note)
LEFT ANTI JOIN {{catalog}}.{{schema}}.workbench_config t ON t.key = s.key;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_assertions AS
WITH t AS (SELECT * FROM {{catalog}}.{{schema}}.wb_threshold),
cfg AS (
  SELECT
    max(CASE WHEN key = 'form_other_max_pct' THEN CAST(value AS DOUBLE) END) AS form_other_max_pct
  FROM {{catalog}}.{{schema}}.workbench_config
),
chart AS (
  SELECT c.* FROM {{catalog}}.{{schema}}.wb_category c CROSS JOIN t WHERE c.net_rank <= t.chart_categories
),
lines_by_day AS (
  SELECT business_date, count(*) AS n FROM {{catalog}}.{{schema}}.src_sales_line
  WHERE business_date > (SELECT asof FROM {{catalog}}.{{schema}}.v_asof) - 120
  GROUP BY business_date
)
-- A01: the chart needs at least three categories that pass both checks, or it says nothing
SELECT 'A01' AS id, 'block' AS severity, 'Fewer than 3 chart categories pass growth and split checks' AS check_name,
  concat(CAST(x.ok AS STRING), ' of ', CAST(x.n AS STRING), ' pass') AS detail
FROM (SELECT count_if(growth_ok AND split_ok) AS ok, count(*) AS n FROM chart) x WHERE x.ok < 3
UNION ALL
-- A02: growth and share in sane bounds (shown values only)
SELECT 'A02', 'block', 'Growth or share out of bounds', concat(category_name, ': growth ', CAST(round(growth_pct, 1) AS STRING),
  ', share ', CAST(round(our_share_pct, 1) AS STRING), ', ours ', CAST(round(our_growth_pct, 1) AS STRING), ', others ', CAST(round(other_growth_pct, 1) AS STRING))
FROM chart
WHERE (growth_ok AND (growth_pct < -100 OR growth_pct > 1000))
   OR our_share_pct < 0 OR our_share_pct > 100
   OR (split_ok AND (our_growth_pct > 1000 OR other_growth_pct > 1000))
UNION ALL
-- A03: a swap must be other brand against ours, two different products with different names
SELECT 'A03', 'block', 'Swap pair is not other brand vs ours', concat(s.tp_name, ' -> ', s.own_name)
FROM {{catalog}}.{{schema}}.wb_swaps s
JOIN {{catalog}}.{{schema}}.wb_pair p ON p.pair_id = s.pair_id
JOIN {{catalog}}.{{schema}}.wb_product tp ON tp.product_id = p.tp_product_id
JOIN {{catalog}}.{{schema}}.wb_product own ON own.product_id = p.owned_product_id
WHERE tp.is_owned OR NOT own.is_owned OR p.tp_product_id = p.owned_product_id OR lower(s.tp_name) = lower(s.own_name)
UNION ALL
-- A04: Strong (same use and format) needs the same form
SELECT 'A04', 'block', 'Strong verdict with different forms', concat(tp_name, ' (', tp_form, ') -> ', own_name, ' (', own_form_name, ')')
FROM {{catalog}}.{{schema}}.wb_swaps WHERE fit = 'Same use & format' AND NOT same_form
UNION ALL
-- A05: form contradicts the category or the size unit
SELECT 'A05', 'block', 'Form contradicts category or unit', concat(product_name, ': ', category_name, ', ', form, ', ', coalesce(size_unit, 'no unit'))
FROM {{catalog}}.{{schema}}.wb_product
WHERE (lower(category_name) RLIKE '(beverage|\\bbars?\\b|snack)' AND form IN ('Capsule', 'Tablet'))
   OR (form = 'Liquid' AND size_unit IN ('LB', 'OZ', 'GM'))
UNION ALL
-- A06: too many products fall into form Other
SELECT 'A06', 'warn', 'Too many products have form Other', concat(CAST(round(x.pct, 1) AS STRING), '% Other')
FROM (SELECT count_if(form = 'Other') / count(*) * 100 AS pct FROM {{catalog}}.{{schema}}.wb_product) x CROSS JOIN cfg
WHERE x.pct > cfg.form_other_max_pct
UNION ALL
-- A07: size units the form rule does not name
SELECT 'A07', 'warn', 'Size unit not named by the form rule', concat(coalesce(size_unit, 'NULL'), ': ', CAST(count(*) AS STRING), ' products')
FROM {{catalog}}.{{schema}}.wb_product
WHERE coalesce(size_unit, '') NOT IN ('CT', 'CP', 'TB', 'SG', 'BR', 'PK', 'LB', 'OZ', 'GM', 'SV', 'ML', 'FZ', 'EA')
GROUP BY size_unit
UNION ALL
-- A08: each cancel mix key sums to 100
SELECT 'A08', 'block', 'Cancel mix does not sum to 100', concat(subclass_key, ': ', CAST(round(sum(share_pct), 1) AS STRING))
FROM {{catalog}}.{{schema}}.wb_cancel_mix GROUP BY subclass_key HAVING abs(sum(share_pct) - 100) > 0.5
UNION ALL
-- A10: no day count from a missing or zero pace
SELECT 'A10', 'block', 'Day count from zero or missing pace', concat(product_name, ' at ', dc)
FROM {{catalog}}.{{schema}}.wb_lots WHERE (pace IS NULL OR pace = 0) AND here_days IS NOT NULL
UNION ALL
-- A11: Transfer only where the target sells the lot before it expires (5-day margin)
SELECT 'A11', 'block', 'Transfer suggested but target cannot sell before expiry',
  concat(product_name, ' at ', dc, ' -> ', coalesce(transfer_to, '?'), ': ', CAST(round(target_days) AS STRING), ' days needed, ', CAST(days AS STRING), ' left')
FROM {{catalog}}.{{schema}}.wb_lots WHERE suggested_action = 'Transfer' AND (target_days IS NULL OR target_days > days - 5)
UNION ALL
-- A12: Transfer needs a target
SELECT 'A12', 'block', 'Transfer suggested with no target', concat(product_name, ' at ', dc)
FROM {{catalog}}.{{schema}}.wb_lots WHERE suggested_action = 'Transfer' AND transfer_to IS NULL
UNION ALL
-- A13: no margin index over a zero, negative or missing margin
SELECT 'A13', 'block', 'Margin index over a non-positive margin', concat(tp_name, ' -> ', own_name)
FROM {{catalog}}.{{schema}}.wb_swaps
WHERE margin_index IS NOT NULL AND (coalesce(tp_margin_pct, 0) <= 0 OR coalesce(own_margin_pct, 0) <= 0)
UNION ALL
-- A14: unique keys
SELECT 'A14', 'block', 'Duplicate key', concat('wb_product ', CAST(product_id AS STRING))
FROM {{catalog}}.{{schema}}.wb_product GROUP BY product_id HAVING count(*) > 1
UNION ALL
SELECT 'A14', 'block', 'Duplicate key', concat('wb_swaps ', CAST(tp_product_id AS STRING))
FROM {{catalog}}.{{schema}}.wb_swaps GROUP BY tp_product_id HAVING count(*) > 1
UNION ALL
SELECT 'A14', 'block', 'Duplicate key', concat('wb_lots ', lot_id)
FROM {{catalog}}.{{schema}}.wb_lots GROUP BY lot_id HAVING count(*) > 1
UNION ALL
SELECT 'A14', 'block', 'Duplicate key', concat('wb_category ', category_name)
FROM {{catalog}}.{{schema}}.wb_category GROUP BY category_name HAVING count(*) > 1
UNION ALL
-- A15: the as-of date must be a full trading day, not a stray test load
SELECT 'A15', 'block', 'As-of date is a thin day (likely a test load)',
  concat(CAST(d.business_date AS STRING), ': ', CAST(d.n AS STRING), ' lines vs median ', CAST(m.med AS STRING))
FROM lines_by_day d
CROSS JOIN (SELECT percentile_approx(n, 0.5) AS med FROM lines_by_day) m
WHERE d.business_date = (SELECT asof FROM {{catalog}}.{{schema}}.v_asof) AND d.n < m.med * 0.5
UNION ALL
-- A16: an AI reason must match the pair it explains (input hash recomputed in 66; stale rows have no current pair)
SELECT 'A16', 'warn', 'Reason for a pair that no longer exists', r.pair_id
FROM {{catalog}}.{{schema}}.pair_reason r
LEFT ANTI JOIN {{catalog}}.{{schema}}.wb_pair p ON p.pair_id = r.pair_id
UNION ALL
-- A19: every trend has 12 months
SELECT 'A19', 'block', 'Trend is not 12 months', concat(CAST(product_id AS STRING), ': ', CAST(size(trend_units) AS STRING))
FROM {{catalog}}.{{schema}}.wb_product_trend WHERE size(trend_units) <> 12
UNION ALL
-- ===== v2 (70_workbench_price.sql) =====
-- A11b: the v2 lot plan transfers only when the target clears its own stock plus the lot before expiry minus transit
SELECT 'A11b', 'block', 'Lot plan transfers but the target cannot clear in time',
  concat(l.product_name, ' at ', l.dc_name, ' -> ', coalesce(l.target_dc, '?'), ': ', CAST(round(l.target_days_to_clear) AS STRING), ' days, ', CAST(l.days_to_expiry AS STRING), ' left')
FROM {{catalog}}.{{schema}}.wb_lot_plan l
WHERE l.suggested_action = 'Transfer' AND (l.target_dc IS NULL OR l.target_days_to_clear IS NULL OR l.target_days_to_clear > l.days_to_expiry - l.transit_days)
UNION ALL
-- A12b: a markdown never carries a transfer target, and a transfer never carries a markdown
SELECT 'A12b', 'block', 'Lot plan action and target disagree', concat(product_name, ' at ', dc_name)
FROM {{catalog}}.{{schema}}.wb_lot_plan
WHERE (suggested_action = 'Mark down' AND target_dc IS NOT NULL) OR (suggested_action = 'Transfer' AND markdown_pct IS NOT NULL)
UNION ALL
-- A10b: no lot day count from a zero pace, and unsold units never exceed on hand
SELECT 'A10b', 'block', 'Lot plan numbers impossible', concat(product_name, ' at ', dc_name)
FROM {{catalog}}.{{schema}}.wb_lot_plan
WHERE (units_per_wk <= 0 AND days_on_hand_here IS NOT NULL) OR units_unsold_at_expiry > on_hand_units + 0.5 OR units_unsold_at_expiry < 0
UNION ALL
-- A17: a category price is shown only above the coverage and unit minimums, and the index stays in a sane band
SELECT 'A17', 'block', 'Category price shown on a thin base or out of band',
  concat(p.category_name, ': coverage ', CAST(round(p.gnc_basis_coverage_pct) AS STRING), '/', CAST(round(p.other_basis_coverage_pct) AS STRING),
    ', units ', CAST(round(p.gnc_units_on_basis) AS STRING), '/', CAST(round(p.other_units_on_basis) AS STRING), ', index ', CAST(round(p.price_index_gnc_vs_other) AS STRING))
FROM {{catalog}}.{{schema}}.wb_category_price p CROSS JOIN {{catalog}}.{{schema}}.wb_price_cfg c
WHERE p.price_ok AND (p.gnc_basis_coverage_pct < c.min_coverage_pct OR p.other_basis_coverage_pct < c.min_coverage_pct
  OR p.gnc_units_on_basis < c.min_units OR p.other_units_on_basis < c.min_units
  OR p.price_index_gnc_vs_other < 20 OR p.price_index_gnc_vs_other > 500)
UNION ALL
SELECT 'A17', 'block', 'Category price hidden without a reason', p.category_name
FROM {{catalog}}.{{schema}}.wb_category_price p WHERE NOT p.price_ok AND p.reason_if_not_ok IS NULL
UNION ALL
SELECT 'A17', 'block', 'Pair price shown on a thin base', concat(p.pair_id, ': ', CAST(round(p.tp_units) AS STRING), '/', CAST(round(p.own_units) AS STRING))
FROM {{catalog}}.{{schema}}.wb_pair_price p CROSS JOIN {{catalog}}.{{schema}}.wb_price_cfg c
WHERE p.price_ok AND (p.tp_units < c.pair_min_units OR p.own_units < c.pair_min_units OR p.tp_usd_per_basis <= 0 OR p.own_usd_per_basis <= 0)
UNION ALL
-- A18: deals that reach the app have dates in order, exist in the product master, are other-brand, and are not killed or TEST
SELECT 'A18', 'block', 'Bad deal reached the app', concat(CAST(d.event_id AS STRING), ' ', coalesce(d.product_name, d.product_id))
FROM {{catalog}}.{{schema}}.wb_gap_deals d
LEFT JOIN {{catalog}}.{{schema}}.wb_deal_raw r ON r.event_id = d.event_id AND r.product_id = d.product_id
WHERE (d.end_date IS NOT NULL AND d.end_date < d.start_date) OR d.product_name IS NULL OR r.is_owned OR r.dropped_because IS NOT NULL
UNION ALL
-- A20: every brief claim resolves to a known Why? key, and every category a brief names is in the category snapshot
SELECT 'A20', 'block', 'Brief claim does not resolve', concat(b.scope_key, ': ', seg.why)
FROM {{catalog}}.{{schema}}.wb_brief b
LATERAL VIEW explode(from_json(b.segments_json, 'array<struct<t:string,why:string,v:string>>')) e AS seg
WHERE (seg.t = 'claim' AND (seg.v IS NULL OR seg.v = '' OR get(split(seg.why, '@'), 0) NOT IN ('growth', 'share', 'price', 'deals', 'below', 'gain')))
   OR (seg.t = 'go' AND seg.why NOT IN (SELECT category_name FROM {{catalog}}.{{schema}}.wb_category))
   OR (seg.t = 'claim' AND seg.why LIKE '%@%' AND get(split(seg.why, '@'), 1) NOT IN (SELECT category_name FROM {{catalog}}.{{schema}}.wb_category))
UNION ALL
SELECT 'A20', 'block', 'Brief missing for a category', c.category_name
FROM {{catalog}}.{{schema}}.wb_category c LEFT ANTI JOIN {{catalog}}.{{schema}}.wb_brief b ON b.scope_key = c.category_name
UNION ALL
-- A21: no excluded line reaches a price: zero or negative price, excluded store type, non-merchandise SKU
SELECT 'A21', 'block', 'Excluded line in priced lines', concat(product_id, ' ', coalesce(store_type, '?'), ' $', CAST(round(unit_price_usd, 2) AS STRING))
FROM {{catalog}}.{{schema}}.wb_priced_line pl CROSS JOIN {{catalog}}.{{schema}}.wb_price_cfg c
WHERE pl.unit_price_usd <= 0 OR NOT array_contains(split(c.store_types, ','), pl.store_type)
   OR EXISTS (SELECT 1 FROM {{catalog}}.{{schema}}.wb_nonmerch_product n WHERE n.product_id = pl.product_id)
UNION ALL
-- A22: value numbers are non-negative and every waiting card has one
SELECT 'A22', 'block', 'Value missing or negative', item_key
FROM {{catalog}}.{{schema}}.wb_value WHERE value_units IS NULL OR value_units < 0
UNION ALL
-- A24: an item is a swap or a gap, never both (a gap is a top seller with no fair GNC alternative)
SELECT 'A24', 'block', 'Product is both a swap and a gap', v.item_key
FROM {{catalog}}.{{schema}}.wb_value v
WHERE v.item_kind = 'gap' AND EXISTS (SELECT 1 FROM {{catalog}}.{{schema}}.wb_value w WHERE w.item_kind = 'swap' AND substr(w.item_key, 6) = substr(v.item_key, 5))
UNION ALL
-- A23: the home ranking has at least one focus category, or the Start here panel is empty
SELECT 'A23', 'warn', 'No focus category to rank', 'Start here will say there is nothing to rank'
FROM (SELECT count_if(focus) AS n FROM {{catalog}}.{{schema}}.wb_category_rank) x WHERE x.n = 0
UNION ALL
-- A25: the home brief, the chart highlights and the Start here tiles name the same top category (pick_rank 1)
SELECT 'A25', 'block', 'Home brief does not lead with the top pick', concat('brief: ', coalesce(b.go, 'none'), ', top pick: ', coalesce(p.category_name, 'none'))
FROM (SELECT max(CASE WHEN seg.t = 'go' THEN seg.why END) AS go
      FROM {{catalog}}.{{schema}}.wb_brief br
      LATERAL VIEW explode(from_json(br.segments_json, 'array<struct<t:string,why:string,v:string>>')) x AS seg
      WHERE br.scope_key = 'home') b
FULL OUTER JOIN (SELECT category_name FROM {{catalog}}.{{schema}}.wb_category_rank WHERE pick_rank = 1) p ON true
WHERE NOT (b.go <=> p.category_name)
UNION ALL
-- A26: every pick is eligible (passes growth, split and the minimum prior-year base) and is drawn on the chart
SELECT 'A26', 'block', 'Picked category not eligible or not on the chart', category_name
FROM {{catalog}}.{{schema}}.wb_category_rank WHERE focus AND (NOT eligible OR NOT on_chart OR score_usd IS NULL)
UNION ALL
-- A27: the ranking is deterministic: rank and pick numbers are unique, and picks run 1..n without gaps
SELECT 'A27', 'block', 'Ranking has ties or gaps', concat(CAST(x.n AS STRING), ' picks, ', CAST(x.d AS STRING), ' distinct, max ', CAST(x.m AS STRING), '; ranks ', CAST(x.r AS STRING), ' vs ', CAST(x.rd AS STRING))
FROM (SELECT count(pick_rank) AS n, count(DISTINCT pick_rank) AS d, coalesce(max(pick_rank), 0) AS m,
        count(rank_value) AS r, count(DISTINCT rank_value) AS rd FROM {{catalog}}.{{schema}}.wb_category_rank) x
WHERE x.n <> x.d OR x.n <> x.m OR x.r <> x.rd
UNION ALL
-- A28: a category below the minimum prior-year base never gets a rank
SELECT 'A28', 'block', 'Category below base is ranked', category_name
FROM {{catalog}}.{{schema}}.wb_category_rank WHERE rank_value IS NOT NULL AND NOT eligible;

-- Summary the build output and the app read: one row per check with its failure count.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_assertion_summary AS
SELECT id, severity, check_name, count(*) AS failures, slice(collect_list(detail), 1, 5) AS examples
FROM {{catalog}}.{{schema}}.wb_assertions GROUP BY id, severity, check_name;
