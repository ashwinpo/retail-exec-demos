-- Workbench v2: price, deals, lot plan, value and briefs. Same file for the mirror and customer dev.
-- Reads the src_price_* views (mirror: sql/mirror/70_price_synthetic.sql; dev: written by Genie Code, see
-- docs/V2_CONTRACT.md), src_store, v_asof and the wb_* views from 65_workbench_app.sql.
-- Run after 65 (and 66), before 69_workbench_assertions.sql and 68_workbench_snapshot.sql.
-- Each rule is defined once here: paid lines, price basis, lot plan, value. Writes only {{schema}}.

-- ============ 0. config (add-only) ============
INSERT INTO {{catalog}}.{{schema}}.workbench_config (key, value, note)
SELECT s.key, s.value, s.note FROM (SELECT * FROM VALUES
  ('price_min_coverage_pct', '30', 'Minimum share of units (each side) sold on the category price basis before a category price is shown'),
  ('price_min_units', '1000', 'Minimum units on basis (each side) before a category price is shown'),
  ('price_pair_min_units', '50', 'Minimum paid units (each side) before a pair price is shown'),
  ('price_outlier_x', '3', 'A line is dropped when its unit price is above this multiple of the product median, or below its inverse'),
  ('price_store_types', 'Company,Franchise', 'Store types counted in price figures (comma separated, as in src_store.store_type)'),
  ('value_capture_rate', '0.20', 'Share of other-brand shoppers assumed to switch to the GNC alternative (swap value estimate)'),
  ('lot_transit_days', '5', 'Days a transfer between DCs spends in transit'),
  ('rank_zone_mode', 'relative', 'relative: the shaded zone is growth above and GNC share below the sales-weighted medians. fixed: opp_growth_min and opp_share_max'),
  ('rank_top_n', '3', 'Categories highlighted on the chart and shown as Start here tiles'),
  ('rank_share_gain_pts', '2', 'GNC share rising by more than this many points in a year marks a category as already gaining share'),
  ('rank_share_gain_weight', '0.5', 'Rank weight for a category already gaining share (1 means no down-weight)')
) AS s(key, value, note)
LEFT ANTI JOIN {{catalog}}.{{schema}}.workbench_config t ON t.key = s.key;

CREATE TABLE IF NOT EXISTS {{catalog}}.{{schema}}.wb_nonmerch_product (product_id STRING, reason STRING)
COMMENT 'Products that are not merchandise (rewards membership, opt-in gifts, inserts, donations). Excluded from every price figure.';

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_price_cfg AS
SELECT
  max(CASE WHEN key = 'price_min_coverage_pct' THEN CAST(value AS DOUBLE) END) AS min_coverage_pct,
  max(CASE WHEN key = 'price_min_units' THEN CAST(value AS DOUBLE) END) AS min_units,
  max(CASE WHEN key = 'price_pair_min_units' THEN CAST(value AS DOUBLE) END) AS pair_min_units,
  max(CASE WHEN key = 'price_outlier_x' THEN CAST(value AS DOUBLE) END) AS outlier_x,
  max(CASE WHEN key = 'price_store_types' THEN value END) AS store_types,
  max(CASE WHEN key = 'value_capture_rate' THEN CAST(value AS DOUBLE) END) AS capture_rate,
  max(CASE WHEN key = 'lot_transit_days' THEN CAST(value AS INT) END) AS transit_days
FROM {{catalog}}.{{schema}}.workbench_config;

-- ============ 1. price basis per product (the one rule) ============
-- per_count: counted units (capsules, tablets, softgels, bars, packets, cans in a pack). A single 1 CT item has no basis.
-- per_serving: SV. per_100g: weight units converted to grams. Anything else has no basis and lowers coverage.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_price_basis AS
SELECT p.product_id, p.category_name, coalesce(p.is_owned, false) AS is_owned, p.product_name,
  CASE
    WHEN p.size_unit IN ('CT', 'CP', 'TB', 'SG', 'BR', 'PK', 'EA') AND try_cast(p.size_qty AS DOUBLE) > 1 THEN 'per_count'
    WHEN p.size_unit = 'SV' AND try_cast(p.size_qty AS DOUBLE) > 0 THEN 'per_serving'
    WHEN p.size_unit IN ('LB', 'OZ', 'GM') AND try_cast(p.size_qty AS DOUBLE) > 0 THEN 'per_100g'
  END AS basis,
  CASE
    WHEN p.size_unit IN ('CT', 'CP', 'TB', 'SG', 'BR', 'PK', 'EA') AND try_cast(p.size_qty AS DOUBLE) > 1 THEN try_cast(p.size_qty AS DOUBLE)
    WHEN p.size_unit = 'SV' AND try_cast(p.size_qty AS DOUBLE) > 0 THEN try_cast(p.size_qty AS DOUBLE)
    WHEN p.size_unit = 'LB' THEN try_cast(p.size_qty AS DOUBLE) * 453.592 / 100
    WHEN p.size_unit = 'OZ' THEN try_cast(p.size_qty AS DOUBLE) * 28.3495 / 100
    WHEN p.size_unit = 'GM' THEN try_cast(p.size_qty AS DOUBLE) / 100
  END AS basis_qty
FROM {{catalog}}.{{schema}}.src_price_product p;

-- ============ 2. paid lines (the one rule) ============
-- Sale lines in the 52 weeks to the as-of date, price above $0, quantity above 0, in the configured store types,
-- not a non-merchandise product. Returns, free units, wholesale stores and $0 lines never reach a price figure.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_paid_lines AS
SELECT l.business_date, l.store_id, st.store_type, l.product_id, b.category_name, b.is_owned, b.basis, b.basis_qty,
  CAST(l.quantity AS DOUBLE) AS units, CAST(l.net_sales AS DOUBLE) AS net_sales_usd, CAST(l.item_cost AS DOUBLE) AS item_cost_usd,
  CAST(l.net_sales AS DOUBLE) / CAST(l.quantity AS DOUBLE) AS unit_price_usd
FROM {{catalog}}.{{schema}}.src_price_line l
JOIN {{catalog}}.{{schema}}.src_store st ON st.store_id = l.store_id
JOIN {{catalog}}.{{schema}}.wb_price_basis b ON b.product_id = l.product_id
CROSS JOIN {{catalog}}.{{schema}}.v_asof a
CROSS JOIN {{catalog}}.{{schema}}.wb_price_cfg c
WHERE l.transaction_type = 'S' AND l.quantity > 0 AND l.net_sales > 0
  AND l.business_date > a.asof - 364 AND l.business_date <= a.asof
  AND array_contains(split(c.store_types, ','), st.store_type)
  AND NOT EXISTS (SELECT 1 FROM {{catalog}}.{{schema}}.wb_nonmerch_product n WHERE n.product_id = l.product_id);

-- Line-level table with the outlier rule and the list price on the day. Everything below reads this one table.
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_priced_line AS
WITH med AS (
  SELECT product_id, percentile_approx(unit_price_usd, 0.5) AS med_unit_price_usd
  FROM {{catalog}}.{{schema}}.wb_paid_lines GROUP BY product_id
)
SELECT pl.*, m.med_unit_price_usd,
  pl.unit_price_usd > m.med_unit_price_usd * c.outlier_x OR pl.unit_price_usd < m.med_unit_price_usd / c.outlier_x AS is_outlier,
  lp.list_price_usd AS list_price_usd_on_day,
  CASE WHEN pl.basis IS NOT NULL THEN pl.unit_price_usd / pl.basis_qty END AS price_usd_per_basis
FROM {{catalog}}.{{schema}}.wb_paid_lines pl
JOIN med m ON m.product_id = pl.product_id
CROSS JOIN {{catalog}}.{{schema}}.wb_price_cfg c
LEFT JOIN {{catalog}}.{{schema}}.src_list_price lp
  ON lp.product_id = pl.product_id AND lp.start_date <= pl.business_date AND (lp.end_date IS NULL OR lp.end_date >= pl.business_date);

-- ============ 3. category price ============
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_category_price AS
WITH clean AS (SELECT * FROM {{catalog}}.{{schema}}.wb_priced_line WHERE NOT is_outlier),
-- The basis is the one that covers the most of the thinner side, so the comparison rests on as much of both brands'
-- sales as possible. Picking by total units alone lets the other brands' basis win and hides our side.
tot AS (SELECT category_name, is_owned, sum(units) AS units FROM clean GROUP BY category_name, is_owned),
cov AS (
  SELECT c.category_name, c.basis, c.is_owned, sum(c.units) / max(t.units) AS share
  FROM clean c JOIN tot t ON t.category_name = c.category_name AND t.is_owned = c.is_owned
  WHERE c.basis IS NOT NULL GROUP BY c.category_name, c.basis, c.is_owned
),
basis_pick AS (
  SELECT category_name, basis FROM (
    SELECT category_name, basis, row_number() OVER (PARTITION BY category_name ORDER BY least(coalesce(max(CASE WHEN is_owned THEN share END), 0),
      coalesce(max(CASE WHEN NOT is_owned THEN share END), 0)) DESC, sum(share) DESC, basis) AS rn
    FROM cov GROUP BY category_name, basis
  ) WHERE rn = 1
),
side AS (
  SELECT c.category_name, c.is_owned, bp.basis,
    percentile_approx(CASE WHEN c.basis = bp.basis THEN c.price_usd_per_basis END, 0.5) AS median_usd_per_basis,
    sum(CASE WHEN c.basis = bp.basis THEN c.units ELSE 0 END) AS units_on_basis,
    sum(c.units) AS units_total,
    sum(CASE WHEN c.list_price_usd_on_day > 0 THEN c.units ELSE 0 END) AS list_units,
    sum(CASE WHEN c.list_price_usd_on_day > 0 AND c.unit_price_usd < c.list_price_usd_on_day - 0.005 THEN c.units ELSE 0 END) AS below_list_units
  FROM clean c JOIN basis_pick bp ON bp.category_name = c.category_name
  GROUP BY c.category_name, c.is_owned, bp.basis
),
w AS (
  SELECT o.category_name, o.basis,
    o.median_usd_per_basis AS gnc_median_usd_per_basis, x.median_usd_per_basis AS other_median_usd_per_basis,
    o.units_on_basis AS gnc_units_on_basis, x.units_on_basis AS other_units_on_basis,
    o.units_total AS gnc_units_total, x.units_total AS other_units_total,
    o.units_on_basis / NULLIF(o.units_total, 0) * 100 AS gnc_basis_coverage_pct,
    x.units_on_basis / NULLIF(x.units_total, 0) * 100 AS other_basis_coverage_pct,
    o.below_list_units / NULLIF(o.list_units, 0) * 100 AS gnc_below_list_pct,
    x.below_list_units / NULLIF(x.list_units, 0) * 100 AS other_below_list_pct,
    o.list_units AS gnc_list_units, x.list_units AS other_list_units
  FROM side o JOIN side x ON x.category_name = o.category_name AND o.is_owned AND NOT x.is_owned
)
SELECT w.*,
  CASE w.basis WHEN 'per_count' THEN 'per count' WHEN 'per_serving' THEN 'per serving' ELSE 'per 100 g' END AS basis_label,
  w.gnc_median_usd_per_basis / NULLIF(w.other_median_usd_per_basis, 0) * 100 AS price_index_gnc_vs_other,
  coalesce(w.gnc_basis_coverage_pct >= c.min_coverage_pct AND w.other_basis_coverage_pct >= c.min_coverage_pct
    AND w.gnc_units_on_basis >= c.min_units AND w.other_units_on_basis >= c.min_units, false) AS price_ok,
  CASE
    WHEN coalesce(w.gnc_basis_coverage_pct, 0) < c.min_coverage_pct THEN concat('Only ', CAST(CAST(round(coalesce(w.gnc_basis_coverage_pct, 0)) AS INT) AS STRING), '% of GNC units are sold ', CASE w.basis WHEN 'per_count' THEN 'with a count' WHEN 'per_serving' THEN 'with a serving count' ELSE 'by weight' END, ', under the ', CAST(CAST(round(c.min_coverage_pct) AS INT) AS STRING), '% minimum')
    WHEN coalesce(w.other_basis_coverage_pct, 0) < c.min_coverage_pct THEN concat('Only ', CAST(CAST(round(coalesce(w.other_basis_coverage_pct, 0)) AS INT) AS STRING), '% of other-brand units are sold ', CASE w.basis WHEN 'per_count' THEN 'with a count' WHEN 'per_serving' THEN 'with a serving count' ELSE 'by weight' END, ', under the ', CAST(CAST(round(c.min_coverage_pct) AS INT) AS STRING), '% minimum')
    WHEN coalesce(w.gnc_units_on_basis, 0) < c.min_units OR coalesce(w.other_units_on_basis, 0) < c.min_units THEN concat('Fewer than ', format_number(c.min_units, 0), ' units on one side')
  END AS reason_if_not_ok
FROM w CROSS JOIN {{catalog}}.{{schema}}.wb_price_cfg c;

-- ============ 4. pair price and margin ============
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_pair_price AS
WITH clean AS (SELECT * FROM {{catalog}}.{{schema}}.wb_priced_line WHERE NOT is_outlier),
prod AS (
  SELECT product_id, max(basis) AS basis,
    percentile_approx(price_usd_per_basis, 0.5) AS med_usd_per_basis,
    percentile_approx(unit_price_usd, 0.5) AS med_usd_per_item,
    sum(units) AS units,
    CASE WHEN count_if(item_cost_usd IS NULL OR item_cost_usd <= 0) = 0
      THEN (sum(net_sales_usd) - sum(item_cost_usd)) / NULLIF(sum(net_sales_usd), 0) * 100 END AS margin_pct
  FROM clean GROUP BY product_id
),
pairs AS (SELECT p.pair_id, p.tp_product_id, p.owned_product_id AS own_product_id
          FROM {{catalog}}.{{schema}}.wb_pair p JOIN {{catalog}}.{{schema}}.wb_swaps s ON s.pair_id = p.pair_id)
SELECT pr.pair_id, pr.tp_product_id, pr.own_product_id,
  CASE WHEN t.basis IS NOT NULL AND t.basis = o.basis THEN t.basis ELSE 'per_item' END AS basis,
  CASE WHEN t.basis IS NOT NULL AND t.basis = o.basis THEN CASE t.basis WHEN 'per_count' THEN 'per count' WHEN 'per_serving' THEN 'per serving' ELSE 'per 100 g' END ELSE 'per item' END AS basis_label,
  CASE WHEN t.basis IS NOT NULL AND t.basis = o.basis THEN t.med_usd_per_basis ELSE t.med_usd_per_item END AS tp_usd_per_basis,
  CASE WHEN t.basis IS NOT NULL AND t.basis = o.basis THEN o.med_usd_per_basis ELSE o.med_usd_per_item END AS own_usd_per_basis,
  t.units AS tp_units, o.units AS own_units,
  t.margin_pct AS tp_margin_pct, o.margin_pct AS own_margin_pct,
  CASE WHEN t.margin_pct > 0 AND o.margin_pct > 0 THEN o.margin_pct - t.margin_pct END AS margin_pts,
  coalesce(t.units >= c.pair_min_units AND o.units >= c.pair_min_units, false) AS price_ok
FROM pairs pr
LEFT JOIN prod t ON t.product_id = pr.tp_product_id
LEFT JOIN prod o ON o.product_id = pr.own_product_id
CROSS JOIN {{catalog}}.{{schema}}.wb_price_cfg c;

-- Pair prices with product names, for Genie (the app reads wb_pair_price_snap). One row per swap: names, fit and the
-- price and margin comparison already rounded, so answers can quote them as they are. No ids or judge scores.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_pair_price_named AS
SELECT s.category_name, s.tp_name AS other_brand_product, s.tp_brand AS other_brand, s.own_name AS gnc_product,
  s.fit, pp.basis_label AS price_basis,
  round(pp.tp_usd_per_basis, 2) AS other_brand_usd_per_basis, round(pp.own_usd_per_basis, 2) AS gnc_usd_per_basis,
  round((pp.own_usd_per_basis / NULLIF(pp.tp_usd_per_basis, 0) - 1) * 100) AS gnc_price_vs_other_pct,
  round(pp.tp_margin_pct) AS other_brand_margin_pct, round(pp.own_margin_pct) AS gnc_margin_pct, round(pp.margin_pts) AS gnc_margin_vs_other_pts,
  round(pp.tp_units) AS other_brand_paid_units_52wk, round(pp.own_units) AS gnc_paid_units_52wk,
  pp.price_ok AS enough_units_for_price
FROM {{catalog}}.{{schema}}.wb_pair_price pp
JOIN {{catalog}}.{{schema}}.wb_swaps s ON s.pair_id = pp.pair_id;

-- ============ 5. deals ============
-- Kept: other-brand products in the product master, events that are not killed or TEST, dates in order.
-- Scope: store-specific when the event has non-deleted store rows, otherwise chain-wide.
-- Deal types are inferred from the deal code until a merchant confirms them.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_deal_raw AS
SELECT e.event_id, e.event_type, e.title, e.start_date, e.end_date, d.deal_id, d.deal_code, d.buy_qty, d.discount, d.sale_price_usd,
  di.product_id, b.category_name, b.is_owned, b.product_name,
  CASE
    WHEN upper(e.title) RLIKE 'KILLED|\\bTEST\\b' THEN 'killed or test'
    WHEN b.product_id IS NULL THEN 'item missing from product master'
    WHEN e.end_date IS NOT NULL AND e.end_date < e.start_date THEN 'ends before it starts'
    WHEN b.is_owned THEN 'GNC brand'
  END AS dropped_because
FROM {{catalog}}.{{schema}}.src_price_event e
JOIN {{catalog}}.{{schema}}.src_price_deal d ON d.event_id = e.event_id
JOIN {{catalog}}.{{schema}}.src_price_deal_item di ON di.deal_id = d.deal_id
LEFT JOIN {{catalog}}.{{schema}}.wb_price_basis b ON b.product_id = di.product_id;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_gap_deals AS
WITH ctr AS (SELECT event_id, count(DISTINCT store_id) AS stores_n FROM {{catalog}}.{{schema}}.src_price_event_center WHERE NOT is_deleted GROUP BY event_id)
SELECT r.category_name, r.product_id, r.product_name, r.event_id, r.deal_code,
  CASE
    WHEN r.deal_code = '001' THEN 'Fixed sale price'
    WHEN r.deal_code IN ('251', '253') THEN 'Buy one, get one at a percent off'
    WHEN r.deal_code IN ('521', '522') THEN 'Percent-off coupon'
    WHEN r.deal_code IN ('501', '511', '512', '402') THEN 'Spend threshold or bundle price'
    WHEN r.deal_code = '372' THEN 'Multi-buy'
    WHEN r.deal_code IN ('203', '301') THEN 'Store-specific deal'
    ELSE 'Unknown deal code'
  END AS deal_kind_inferred,
  CASE WHEN ctr.stores_n > 0 THEN 'store' ELSE 'chain' END AS scope,
  coalesce(ctr.stores_n, 0) AS stores_n,
  r.start_date, r.end_date,
  CASE
    WHEN r.deal_code IN ('251', '253') THEN concat('Buy ', CAST(r.buy_qty AS STRING), ', get one ', CAST(CAST(r.discount AS INT) AS STRING), '% off')
    WHEN r.deal_code IN ('521', '522') THEN concat(CAST(CAST(r.discount AS INT) AS STRING), '% off')
    WHEN r.deal_code = '372' THEN concat(CAST(r.buy_qty AS STRING), ' for $', format_number(r.sale_price_usd, 2))
    WHEN r.deal_code = '001' THEN concat('$', format_number(r.sale_price_usd, 2), ' sale price')
    WHEN r.deal_code IN ('203', '301') THEN concat('Buy ', CAST(r.buy_qty AS STRING), ', ', CAST(CAST(r.discount AS INT) AS STRING), '% off')
    ELSE r.title
  END AS depth_text,
  r.start_date <= a.asof AND (r.end_date IS NULL OR r.end_date >= a.asof) AS active_on_asof
FROM {{catalog}}.{{schema}}.wb_deal_raw r
LEFT JOIN ctr ON ctr.event_id = r.event_id
CROSS JOIN {{catalog}}.{{schema}}.v_asof a
WHERE r.dropped_because IS NULL;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_deal_dropped AS
SELECT dropped_because, count(*) AS deal_items FROM {{catalog}}.{{schema}}.wb_deal_raw WHERE dropped_because IS NOT NULL GROUP BY dropped_because;

-- ============ 6. lot plan (the one rule) ============
-- For each High-risk lot: every other DC that sells the product is checked. A DC can take the lot when its days to
-- clear its own stock plus the lot are no more than the days to expiry minus transit days. Transfer to the fastest
-- such DC; otherwise Mark down (deeper when more than half the lot is projected unsold).
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_lot_plan AS
WITH lots AS (
  SELECT la.lot_id AS lot_key, la.lot_number, la.product_id, coalesce(wp.product_name, la.product) AS product_name,
    coalesce(wp.category_name, la.category) AS category_name, la.dc_id, la.dc AS dc_name, la.days AS days_to_expiry,
    CAST(la.on_hand AS DOUBLE) AS on_hand_units, CAST(la.pace AS DOUBLE) AS units_per_wk, CAST(la.remaining AS DOUBLE) AS units_unsold_at_expiry
  FROM {{catalog}}.{{schema}}.v_lot_action la
  JOIN {{catalog}}.{{schema}}.wb_product wp ON wp.product_id = la.product_id
  WHERE la.tier = 'High'
),
dc_stock AS (
  SELECT l.dc_id, l.product_id, sum(l.on_hand_units) AS on_hand_units
  FROM {{catalog}}.{{schema}}.src_inventory_lot l
  WHERE l.snapshot_date = (SELECT max(snapshot_date) FROM {{catalog}}.{{schema}}.src_inventory_lot)
  GROUP BY l.dc_id, l.product_id
),
cand AS (
  SELECT lo.lot_key, d.dc_name AS cand_dc, p.wk_units AS cand_units_per_wk, coalesce(s.on_hand_units, 0) AS cand_on_hand_units,
    (coalesce(s.on_hand_units, 0) + lo.on_hand_units) / (p.wk_units / 7.0) AS cand_days_to_clear,
    (coalesce(s.on_hand_units, 0) + lo.on_hand_units) / (p.wk_units / 7.0) <= lo.days_to_expiry - c.transit_days AS cand_ok
  FROM lots lo
  JOIN {{catalog}}.{{schema}}.dc_pace p ON p.product_id = lo.product_id AND p.dc_id <> lo.dc_id AND p.wk_units > 0
  JOIN {{catalog}}.{{schema}}.v_dc d ON d.dc_id = p.dc_id
  LEFT JOIN dc_stock s ON s.dc_id = p.dc_id AND s.product_id = lo.product_id
  CROSS JOIN {{catalog}}.{{schema}}.wb_price_cfg c
),
best_ok AS (
  SELECT * FROM (SELECT cand.*, row_number() OVER (PARTITION BY lot_key ORDER BY cand_days_to_clear) AS rn FROM cand WHERE cand_ok) WHERE rn = 1
),
best_any AS (
  SELECT * FROM (SELECT cand.*, row_number() OVER (PARTITION BY lot_key ORDER BY cand_days_to_clear) AS rn FROM cand) WHERE rn = 1
),
centres AS (
  SELECT lot_key, to_json(collect_list(named_struct('dc', cand_dc, 'units_per_wk', round(cand_units_per_wk, 1),
    'own_units', round(cand_on_hand_units), 'days_to_clear', round(cand_days_to_clear), 'ok', cand_ok))) AS centres_json
  FROM cand GROUP BY lot_key
)
SELECT lo.lot_key, lo.lot_number, lo.product_id, lo.product_name, lo.category_name, lo.dc_name,
  lo.on_hand_units, round(lo.units_per_wk, 1) AS units_per_wk, lo.days_to_expiry,
  CASE WHEN lo.units_per_wk > 0 THEN lo.on_hand_units / (lo.units_per_wk / 7.0) END AS days_on_hand_here,
  lo.units_unsold_at_expiry,
  CASE WHEN bo.lot_key IS NOT NULL THEN 'Transfer' ELSE 'Mark down' END AS suggested_action,
  CASE WHEN bo.lot_key IS NULL THEN CASE WHEN lo.units_unsold_at_expiry / lo.on_hand_units > 0.5 THEN 30 ELSE 25 END END AS markdown_pct,
  bo.cand_dc AS target_dc, round(bo.cand_units_per_wk, 1) AS target_units_per_wk, bo.cand_on_hand_units AS target_on_hand_units,
  bo.cand_days_to_clear AS target_days_to_clear,
  ba.cand_dc AS best_dc, ba.cand_days_to_clear AS best_days_to_clear,
  c.transit_days, coalesce(ce.centres_json, '[]') AS centres_json,
  CASE WHEN bo.lot_key IS NOT NULL THEN
    concat(bo.cand_dc, ' sells ', format_number(bo.cand_units_per_wk, 1), ' units a week. With its own ', format_number(bo.cand_on_hand_units, 0),
      ' units it clears this lot in about ', format_number(bo.cand_days_to_clear, 0), ' days, inside the ', CAST(lo.days_to_expiry AS STRING),
      ' days left after ', CAST(c.transit_days AS STRING), ' days in transit.')
  WHEN ba.lot_key IS NOT NULL THEN
    concat('No centre clears it in time. The fastest, ', ba.cand_dc, ' at ', format_number(ba.cand_units_per_wk, 1), ' units a week, would need about ',
      format_number(ba.cand_days_to_clear, 0), ' days against ', CAST(lo.days_to_expiry AS STRING), ' left, so a transfer would only move the problem.')
  ELSE 'No other centre sells this product, so a transfer is not an option.'
  END AS reason_text
FROM lots lo
LEFT JOIN best_ok bo ON bo.lot_key = lo.lot_key
LEFT JOIN best_any ba ON ba.lot_key = lo.lot_key
LEFT JOIN centres ce ON ce.lot_key = lo.lot_key
CROSS JOIN {{catalog}}.{{schema}}.wb_price_cfg c
WHERE lo.units_unsold_at_expiry > 0;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_lot_plan AS SELECT * FROM {{catalog}}.{{schema}}.v_lot_plan;

-- ============ 7. value per decision, and the category ranking ============
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_value AS
SELECT concat('swap:', s.tp_product_id) AS item_key, 'swap' AS item_kind, s.category_name,
  CAST(s.tp_units52 AS DOUBLE) / 12 AS units_per_month, c.capture_rate,
  round(CAST(s.tp_units52 AS DOUBLE) / 12 * c.capture_rate / 10) * 10 AS est_units_to_gnc_per_month,
  CAST(NULL AS DOUBLE) AS units_unsold_at_expiry,
  round(CAST(s.tp_units52 AS DOUBLE) / 12 * c.capture_rate / 10) * 10 AS value_units
FROM {{catalog}}.{{schema}}.wb_swaps s CROSS JOIN {{catalog}}.{{schema}}.wb_price_cfg c
UNION ALL
SELECT concat('gap:', g.tp_product_id), 'gap', g.category_name, CAST(g.units52 AS DOUBLE) / 12, c.capture_rate, NULL, NULL, round(CAST(g.units52 AS DOUBLE) / 12)
FROM {{catalog}}.{{schema}}.wb_opportunity_products g CROSS JOIN {{catalog}}.{{schema}}.wb_price_cfg c
WHERE g.gap  -- top sellers with no fair GNC alternative only; the rest are swaps
UNION ALL
SELECT concat('lot:', l.lot_key), 'lot', l.category_name, NULL, NULL, NULL, l.units_unsold_at_expiry, round(l.units_unsold_at_expiry)
FROM {{catalog}}.{{schema}}.wb_lot_plan l;

-- Category ranking: one ranked list drives the brief, the chart highlights, the Start here tiles and Present mode.
-- Score: growth going to other brands in net sales USD (other-brand sales this year minus last year), halved when GNC
-- share is already rising fast. Same sales basis as the chart (wb_category), so the two always agree.
-- Eligible: growth and split checks pass and prior-year sales clear split_min_prior. A category below base never ranks.
-- Zone: growing, growth above and GNC share below the sales-weighted medians of eligible categories (relative), or
-- the fixed opp_growth_min and opp_share_max. The zone is context only: picks are the top rank_top_n by score wherever
-- they sit, and a pick outside the zone is labelled. (Zone-first picking let a small category in the zone outrank a much
-- larger growth opportunity just outside it, and the zone edge moves with the data, so it must not decide the order.)
-- wb_rank_input and wb_rank_cfg are the only inputs of wb_rank_scored (scripts/test_rank.py swaps them).
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_rank_cfg AS
SELECT
  coalesce(max(CASE WHEN key = 'rank_zone_mode' THEN value END), 'relative') AS zone_mode,
  coalesce(max(CASE WHEN key = 'rank_top_n' THEN CAST(value AS INT) END), 3) AS top_n,
  coalesce(max(CASE WHEN key = 'rank_share_gain_pts' THEN CAST(value AS DOUBLE) END), 2) AS share_gain_pts,
  coalesce(max(CASE WHEN key = 'rank_share_gain_weight' THEN CAST(value AS DOUBLE) END), 0.5) AS share_gain_weight,
  coalesce(max(CASE WHEN key = 'split_min_prior' THEN CAST(value AS DOUBLE) END), 0) AS min_prior_usd,
  max(CASE WHEN key = 'opp_growth_min' THEN CAST(value AS DOUBLE) END) AS fixed_growth_min_pct,
  max(CASE WHEN key = 'opp_share_max' THEN CAST(value AS DOUBLE) END) AS fixed_share_max_pct,
  max(CASE WHEN key = 'chart_categories' THEN CAST(value AS INT) END) AS chart_categories
FROM {{catalog}}.{{schema}}.workbench_config;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_rank_input AS
WITH v AS (
  SELECT category_name,
    sum(CASE WHEN item_kind IN ('swap', 'gap') THEN units_per_month ELSE 0 END) AS other_units_per_month_at_stake,
    count_if(item_kind = 'swap') AS swaps_n, count_if(item_kind = 'gap') AS gaps_n, count_if(item_kind = 'lot') AS lots_n
  FROM {{catalog}}.{{schema}}.wb_value GROUP BY category_name
)
SELECT c.category_name, c.net52, c.net_prior, c.growth_pct, c.our_share_pct, c.share_change_pts,
  c.other_net52_usd, c.other_prior_usd, c.other_units52, c.other_units_prior, c.growth_ok, c.split_ok, c.net_rank,
  coalesce(v.other_units_per_month_at_stake, 0) AS other_units_per_month_at_stake,
  coalesce(v.swaps_n, 0) AS swaps_n, coalesce(v.gaps_n, 0) AS gaps_n, coalesce(v.lots_n, 0) AS lots_n
FROM {{catalog}}.{{schema}}.wb_category c LEFT JOIN v ON v.category_name = c.category_name;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_rank_scored AS
WITH e AS (
  SELECT i.*, cfg.*,
    coalesce(i.growth_ok AND i.split_ok AND i.net_prior >= cfg.min_prior_usd, false) AS eligible,
    i.other_net52_usd - i.other_prior_usd AS other_gain_usd,
    i.other_units52 - i.other_units_prior AS other_gain_units,
    coalesce(i.share_change_pts > cfg.share_gain_pts, false) AS gaining_share
  FROM {{catalog}}.{{schema}}.wb_rank_input i CROSS JOIN {{catalog}}.{{schema}}.wb_rank_cfg cfg
),
w AS (
  SELECT e.*,
    sum(CASE WHEN eligible THEN net52 ELSE 0 END) OVER (ORDER BY growth_pct, category_name ROWS UNBOUNDED PRECEDING)
      / NULLIF(sum(CASE WHEN eligible THEN net52 ELSE 0 END) OVER (), 0) AS cum_growth_w,
    sum(CASE WHEN eligible THEN net52 ELSE 0 END) OVER (ORDER BY our_share_pct, category_name ROWS UNBOUNDED PRECEDING)
      / NULLIF(sum(CASE WHEN eligible THEN net52 ELSE 0 END) OVER (), 0) AS cum_share_w
  FROM e
),
cut AS (
  SELECT
    min(CASE WHEN eligible AND cum_growth_w >= 0.5 THEN growth_pct END) AS med_growth_pct,
    min(CASE WHEN eligible AND cum_share_w >= 0.5 THEN our_share_pct END) AS med_share_pct,
    count_if(eligible) AS n_eligible, count_if(eligible AND growth_pct > 0) AS n_growing
  FROM w
),
z AS (
  SELECT w.*, cut.n_eligible, cut.n_growing,
    CASE WHEN w.zone_mode = 'fixed' THEN w.fixed_growth_min_pct ELSE cut.med_growth_pct END AS zone_growth_min_pct,
    CASE WHEN w.zone_mode = 'fixed' THEN w.fixed_share_max_pct ELSE cut.med_share_pct END AS zone_share_max_pct
  FROM w CROSS JOIN cut
),
zz AS (
  SELECT z.*,
    coalesce(eligible AND growth_pct > 0 AND our_share_pct < zone_share_max_pct
      AND growth_pct >= zone_growth_min_pct, false) AS in_zone,
    CASE WHEN eligible AND other_gain_usd > 0 THEN other_gain_usd * CASE WHEN gaining_share THEN share_gain_weight ELSE 1 END END AS score_usd
  FROM z
),
r AS (
  SELECT zz.*,
    CASE WHEN score_usd IS NOT NULL THEN row_number() OVER (PARTITION BY score_usd IS NOT NULL ORDER BY score_usd DESC, category_name) END AS rank_value,
    CASE WHEN score_usd IS NOT NULL THEN row_number() OVER (PARTITION BY score_usd IS NOT NULL ORDER BY score_usd DESC, category_name) END AS pick_order,
    count_if(in_zone) OVER () AS n_zone
  FROM zz
)
SELECT category_name, eligible, in_zone, gaining_share, other_gain_usd, other_gain_units, share_change_pts, score_usd, rank_value,
  CASE WHEN pick_order <= top_n THEN pick_order END AS pick_rank,
  coalesce(pick_order <= top_n, false) AS focus,
  coalesce(pick_order <= top_n AND NOT in_zone, false) AS pick_outside_zone,
  coalesce(growth_ok AND split_ok AND (net_rank <= chart_categories OR pick_order <= top_n), false) AS on_chart,
  other_units_per_month_at_stake, swaps_n, gaps_n, lots_n,
  zone_mode, zone_growth_min_pct, zone_share_max_pct, n_eligible, n_growing, n_zone, top_n
FROM r;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_category_rank AS SELECT * FROM {{catalog}}.{{schema}}.wb_rank_scored;

-- ============ 8. briefs (precomputed text, every figure from a column above) ============
-- segments_json is an array of {t:'text', v} and {t:'claim', why, v}. The app renders claims as Why? links.
-- No figure is typed here: each comes from wb_category, wb_category_price, wb_category_rank, wb_value or v_lot_plan.
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_brief AS
WITH cat AS (
  SELECT c.category_name, c.growth_pct, c.our_share_pct, c.our_growth_pct, c.other_growth_pct, c.split_ok, c.opportunity,
    r.swaps_n, r.gaps_n, r.lots_n, r.rank_value, r.pick_rank, r.pick_outside_zone, r.in_zone, r.gaining_share, r.other_gain_usd,
    r.share_change_pts, r.other_units_per_month_at_stake, r.zone_mode, r.zone_growth_min_pct, r.zone_share_max_pct, r.n_eligible, r.n_zone,
    p.price_ok, p.price_index_gnc_vs_other, p.basis_label, p.reason_if_not_ok
  FROM {{catalog}}.{{schema}}.wb_category c
  JOIN {{catalog}}.{{schema}}.wb_category_rank r ON r.category_name = c.category_name
  LEFT JOIN {{catalog}}.{{schema}}.wb_category_price p ON p.category_name = c.category_name
),
sw AS (
  SELECT s.category_name, count_if(s.fit = 'Same use & format') AS strong_n,
    sum(CASE WHEN s.fit = 'Same use & format' THEN v.est_units_to_gnc_per_month ELSE 0 END) AS strong_est
  FROM {{catalog}}.{{schema}}.wb_swaps s JOIN {{catalog}}.{{schema}}.wb_value v ON v.item_key = concat('swap:', s.tp_product_id)
  GROUP BY s.category_name
),
lt AS (
  SELECT category_name, count_if(suggested_action = 'Transfer') AS transfer_n, count_if(suggested_action = 'Mark down') AS markdown_n
  FROM {{catalog}}.{{schema}}.wb_lot_plan GROUP BY category_name
),
dl AS (
  SELECT category_name, count(*) AS deals_n FROM {{catalog}}.{{schema}}.wb_gap_deals WHERE active_on_asof GROUP BY category_name
),
x AS (
  SELECT cat.*, coalesce(sw.strong_n, 0) AS strong_n, coalesce(sw.strong_est, 0) AS strong_est,
    coalesce(lt.transfer_n, 0) AS transfer_n, coalesce(lt.markdown_n, 0) AS markdown_n, coalesce(dl.deals_n, 0) AS deals_n,
    CASE WHEN cat.price_ok THEN
      CASE WHEN abs(100 - cat.price_index_gnc_vs_other) < 3 THEN 'about the same'
           WHEN cat.price_index_gnc_vs_other < 100 THEN concat(CAST(CAST(round(100 - cat.price_index_gnc_vs_other) AS INT) AS STRING), '% lower')
           ELSE concat(CAST(CAST(round(cat.price_index_gnc_vs_other - 100) AS INT) AS STRING), '% higher') END END AS price_word
  FROM cat LEFT JOIN sw ON sw.category_name = cat.category_name LEFT JOIN lt ON lt.category_name = cat.category_name
  LEFT JOIN dl ON dl.category_name = cat.category_name
),
pct AS (SELECT x.*, concat(CASE WHEN growth_pct > 0 THEN '+' ELSE '' END, CAST(CAST(round(growth_pct) AS INT) AS STRING), '%') AS g_txt,
  concat(CAST(CAST(round(our_share_pct) AS INT) AS STRING), '%') AS s_txt,
  concat(CASE WHEN other_growth_pct > 0 THEN '+' ELSE '' END, CAST(CAST(round(other_growth_pct) AS INT) AS STRING), '%') AS xg_txt,
  concat(CASE WHEN our_growth_pct > 0 THEN '+' ELSE '' END, CAST(CAST(round(our_growth_pct) AS INT) AS STRING), '%') AS og_txt,
  CASE WHEN abs(other_gain_usd) >= 1e6 THEN concat('$', format_number(other_gain_usd / 1e6, 1), 'M')
       ELSE concat('$', format_number(other_gain_usd / 1e3, 0), 'K') END AS gain_txt,
  CASE WHEN abs(share_change_pts) < 0.5 THEN 'flat'
       ELSE concat(CASE WHEN share_change_pts > 0 THEN 'up ' ELSE 'down ' END, format_number(abs(share_change_pts), 1), ' pts') END AS dshare_txt
  FROM x)
SELECT category_name AS scope_key,
  concat(
    coalesce(CASE WHEN strong_n > 0 THEN concat('Do first: approve the ', CASE WHEN strong_n = 1 THEN 'strong swap' ELSE concat(CAST(strong_n AS STRING), ' strong swaps') END,
      ' (est. +', format_number(strong_est, 0), ' units a month)')
      WHEN swaps_n > 0 THEN concat('Do first: review the ', CAST(swaps_n AS STRING), ' close ', CASE WHEN swaps_n = 1 THEN 'swap' ELSE 'swaps' END) END, ''),
    CASE WHEN gaps_n > 0 THEN CASE WHEN swaps_n > 0 THEN CASE WHEN transfer_n + markdown_n > 0 THEN ', shortlist the top gap' ELSE ' and shortlist the top gap' END ELSE 'Do first: shortlist the top gap' END ELSE '' END,
    CASE WHEN transfer_n + markdown_n > 0 THEN CASE WHEN swaps_n + gaps_n > 0 THEN ', and send the lot decisions' ELSE 'Do first: send the lot decisions' END ELSE '' END,
    CASE WHEN swaps_n + gaps_n + transfer_n + markdown_n > 0 THEN '.' ELSE 'Nothing is waiting in this category.' END) AS do_first_text,
  to_json(filter(array(
    named_struct('t', 'text', 'why', '', 'v', 'Other brands grew '),
    named_struct('t', 'claim', 'why', 'growth', 'v', xg_txt),
    named_struct('t', 'text', 'why', '', 'v', concat(' here against our ', og_txt, '. ')),
    CASE WHEN deals_n > 0 THEN named_struct('t', 'claim', 'why', 'deals', 'v', concat(CAST(deals_n AS STRING), ' other-brand ', CASE WHEN deals_n = 1 THEN 'deal' ELSE 'deals' END)) END,
    CASE WHEN deals_n > 0 THEN named_struct('t', 'text', 'why', '', 'v', ' running on the as-of date. ') END,
    CASE WHEN price_ok THEN named_struct('t', 'text', 'why', '', 'v', 'Our price is ') END,
    CASE WHEN price_ok THEN named_struct('t', 'claim', 'why', 'price', 'v', concat(price_word, ' ', basis_label)) END,
    CASE WHEN price_ok AND price_index_gnc_vs_other < 97 THEN named_struct('t', 'text', 'why', '', 'v', ', so price is not why our share is small. ')
         WHEN price_ok THEN named_struct('t', 'text', 'why', '', 'v', '. ') END,
    CASE WHEN NOT coalesce(price_ok, false) THEN named_struct('t', 'text', 'why', '', 'v', 'The category price is left out: ') END,
    CASE WHEN NOT coalesce(price_ok, false) THEN named_struct('t', 'claim', 'why', 'price', 'v', concat(lower(substr(coalesce(reason_if_not_ok, 'No price basis'), 1, 1)), substr(coalesce(reason_if_not_ok, 'No price basis'), 2))) END,
    CASE WHEN NOT coalesce(price_ok, false) THEN named_struct('t', 'text', 'why', '', 'v', '. Pair prices on each swap are fine to use. ') END,
    named_struct('t', 'text', 'why', '', 'v', concat(
      CASE WHEN swaps_n = 0 THEN 'No swaps' WHEN swaps_n = 1 THEN '1 swap' ELSE concat(CAST(swaps_n AS STRING), ' swaps') END, ', ',
      CASE WHEN gaps_n = 0 THEN 'no gaps' WHEN gaps_n = 1 THEN '1 gap' ELSE concat(CAST(gaps_n AS STRING), ' gaps') END, ' and ',
      CASE WHEN transfer_n + markdown_n = 0 THEN 'no expiring lots' WHEN transfer_n + markdown_n = 1 THEN '1 expiring lot' ELSE concat(CAST(transfer_n + markdown_n AS STRING), ' expiring lots') END,
      ' are waiting', CASE WHEN transfer_n + markdown_n > 0 THEN concat(': ', CAST(transfer_n AS STRING), ' can move to another centre, ', CAST(markdown_n AS STRING), ' need a markdown') ELSE '' END, '.'))
  ), s -> s IS NOT NULL)) AS segments_json,
  to_json(array(
    concat('Which other-brand products in ', category_name, ' grew fastest in the last 12 weeks?'),
    concat('How has our share of ', category_name, ' moved by month this year?'),
    concat('Which stores sell the most ', category_name, ' from other brands?')
  )) AS suggested_json,
  current_timestamp() AS built_at, (SELECT asof FROM {{catalog}}.{{schema}}.v_asof) AS asof_date
FROM pct
UNION ALL
-- Home brief: every figure from the ranked list (wb_category_rank). The top pick is pick_rank 1, the same category the
-- chart highlights first and the first Start here tile shows (assertion A25).
SELECT 'home',
  CASE WHEN top.category_name IS NULL THEN 'Nothing to rank: no category added sales for other brands this year.'
       ELSE concat('Start with ', top.category_name, '.') END,
  to_json(filter(array(
    CASE WHEN cnt.n_zone > 0 THEN named_struct('t', 'text', 'why', '', 'v', concat(CAST(cnt.n_zone AS STRING), ' of ', CAST(cnt.n_eligible AS STRING),
      ' categories are in the shaded zone: ',
      CASE WHEN cnt.zone_mode = 'fixed'
        THEN concat('growing ', CAST(CAST(round(cnt.zone_growth_min_pct) AS INT) AS STRING), '% or more with GNC brands under ', CAST(CAST(round(cnt.zone_share_max_pct) AS INT) AS STRING), '% of sales. ')
        ELSE concat('growing at least as fast as the typical category (', CAST(CAST(round(cnt.zone_growth_min_pct) AS INT) AS STRING), '%) with a GNC share below the typical one (', CAST(CAST(round(cnt.zone_share_max_pct) AS INT) AS STRING), '%). ') END))
      WHEN top.category_name IS NOT NULL THEN named_struct('t', 'text', 'why', '', 'v', 'No category is both growing at least as fast as typical and below the typical GNC share. ') END,
    CASE WHEN top.category_name IS NOT NULL THEN named_struct('t', 'text', 'why', '', 'v', 'The most growth going to other brands is in ') END,
    CASE WHEN top.category_name IS NOT NULL THEN named_struct('t', 'go', 'why', top.category_name, 'v', top.category_name) END,
    CASE WHEN top.category_name IS NOT NULL THEN named_struct('t', 'text', 'why', '', 'v', ': other brands added ') END,
    CASE WHEN top.category_name IS NOT NULL THEN named_struct('t', 'claim', 'why', concat('gain@', top.category_name), 'v', concat(top.gain_txt, ' in sales')) END,
    CASE WHEN top.category_name IS NOT NULL THEN named_struct('t', 'text', 'why', '', 'v', ' on growth of ') END,
    CASE WHEN top.category_name IS NOT NULL THEN named_struct('t', 'claim', 'why', concat('growth@', top.category_name), 'v', top.g_txt) END,
    CASE WHEN top.category_name IS NOT NULL THEN named_struct('t', 'text', 'why', '', 'v', ', and our share is ') END,
    CASE WHEN top.category_name IS NOT NULL THEN named_struct('t', 'claim', 'why', concat('share@', top.category_name), 'v', top.s_txt) END,
    CASE WHEN top.category_name IS NOT NULL THEN named_struct('t', 'text', 'why', '', 'v', concat(' (', top.dshare_txt, ' on last year)',
      CASE WHEN top.gaining_share THEN ', so we are already gaining there' ELSE '' END, '. ')) END,
    CASE WHEN top.category_name IS NOT NULL AND top.price_ok THEN named_struct('t', 'text', 'why', '', 'v', 'Our price is ') END,
    CASE WHEN top.category_name IS NOT NULL AND top.price_ok THEN named_struct('t', 'claim', 'why', concat('price@', top.category_name), 'v', concat(top.price_word, ' ', top.basis_label)) END,
    CASE WHEN top.category_name IS NOT NULL AND top.price_ok AND top.price_index_gnc_vs_other < 97 THEN named_struct('t', 'text', 'why', '', 'v', ', so price is not what holds us back. ')
         WHEN top.category_name IS NOT NULL AND top.price_ok THEN named_struct('t', 'text', 'why', '', 'v', '. ') END,
    CASE WHEN top.category_name IS NULL THEN named_struct('t', 'text', 'why', '', 'v', 'Other-brand sales did not grow in any category with enough history, so there is nothing to rank this week. ') END
  ), s -> s IS NOT NULL)),
  to_json(array('Which categories added the most sales for other brands this year?', 'Where is GNC share falling fastest?')),
  current_timestamp(), a.asof
FROM (SELECT max(n_zone) AS n_zone, max(n_eligible) AS n_eligible, max(zone_mode) AS zone_mode,
        max(zone_growth_min_pct) AS zone_growth_min_pct, max(zone_share_max_pct) AS zone_share_max_pct
      FROM {{catalog}}.{{schema}}.wb_category_rank) cnt
LEFT JOIN (SELECT * FROM pct WHERE pick_rank = 1) top ON true
CROSS JOIN {{catalog}}.{{schema}}.v_asof a;
