-- Assortment Workbench app layer: one wb_* view per screen need. Every on-screen number comes from one of these.
-- Reads the pipeline outputs in 60_workbench.sql and writes nothing. Run after 60_workbench.sql.
-- Forms are derived here from product name and size unit, because class_name is wrong in the synthetic data.
-- Same and Close fits are recomputed from the judge score (ai_decide, run once) and the derived form. No AI call here.
-- The cancel mix (wb_cancel_mix) is SYNTHETIC here. In customer dev, sql/dev/67_cancel_mix_dev.sql replaces it with real data.
-- Parameterised with {{catalog}}.{{schema}}.

-- ============ 0. config additions (add-only) and the AI reason table filled by 66_pair_reasons.sql ============
CREATE TABLE IF NOT EXISTS {{catalog}}.{{schema}}.pair_reason (
  pair_id STRING, input_hash STRING, reason STRING, model STRING, run_ts TIMESTAMP
) COMMENT 'AI-written match reason per judged pair (ai_query). Explains the verdict from product attributes; starts with Check: when they disagree.';

INSERT INTO {{catalog}}.{{schema}}.workbench_config (key, value, note)
SELECT s.key, s.value, s.note FROM (SELECT * FROM VALUES
  ('opp_growth_min', '10', 'Category growth (%) at or above which a category is an opportunity when our share is below opp_share_max'),
  ('opp_share_max', '25', 'Our share of category sales (%) below which a fast-growing category is an opportunity'),
  ('chart_categories', '10', 'Categories on the growth vs share chart, by sales'),
  ('split_min_prior', '50000', 'Prior-year net sales each side (ours and other brands) needs before a category shows on the share-shift chart')
) AS s(key, value, note)
LEFT ANTI JOIN {{catalog}}.{{schema}}.workbench_config t ON t.key = s.key;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_threshold AS
SELECT
  max(CASE WHEN key = 'judge_same_threshold' THEN CAST(value AS DOUBLE) END) AS same_min,
  max(CASE WHEN key = 'judge_close_threshold' THEN CAST(value AS DOUBLE) END) AS close_min,
  max(CASE WHEN key = 'opp_growth_min' THEN CAST(value AS DOUBLE) END) AS opp_growth_min,
  max(CASE WHEN key = 'opp_share_max' THEN CAST(value AS DOUBLE) END) AS opp_share_max,
  max(CASE WHEN key = 'chart_categories' THEN CAST(value AS INT) END) AS chart_categories,
  max(CASE WHEN key = 'split_min_prior' THEN CAST(value AS DOUBLE) END) AS split_min_prior
FROM {{catalog}}.{{schema}}.workbench_config;

-- ============ 1. product form, need and price band (derived, not class_name) ============
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_form AS
-- Same rule is repeated in sql/dev/67_cancel_mix_dev.sql for non-active products. Change both together.
-- Size units seen: CT count, CP caplets, TB tablets, SG softgels, BR bars, PK packets, LB OZ GM SV powders, ML FZ liquids, EA each.
SELECT p.product_id,
  CASE
    WHEN lower(p.product_name) RLIKE '\\b(gumm(y|ies)|chews?)\\b' THEN 'Gummy'
    WHEN lower(p.product_name) RLIKE '\\b(tablets?|caplets?)\\b' OR p.size_unit IN ('TB', 'CP') THEN 'Tablet'
    WHEN lower(p.product_name) RLIKE '\\b(softgels?|capsules?|caps|vcaps)\\b' OR p.size_unit = 'SG' THEN 'Capsule'
    WHEN lower(p.product_name) RLIKE '\\b(powder|greens)\\b' THEN 'Powder'
    WHEN lower(p.product_name) RLIKE '\\b(ready to drink|rtd|drink|shot|cans)\\b' OR p.size_unit IN ('ML', 'FZ') THEN 'Liquid'
    WHEN lower(p.product_name) RLIKE '\\b(sticks?|packets?)\\b' OR p.size_unit = 'PK' THEN 'Stick pack'
    -- Category defaults before the size-unit fallbacks: single cans, bars and snacks are sold as 1 CT and must not read as Capsule.
    -- Matched by pattern, not exact name: dev says Beverages, Bars, Snacks; the mirror says Beverages & Electrolytes,
    -- Protein Bars & Shakes, Healthy Snacks. A05 in 69_workbench_assertions.sql fails the build if this drifts.
    WHEN lower(p.category_name) RLIKE '^beverage' THEN CASE WHEN p.size_unit IN ('LB', 'SV', 'GM') OR lower(p.product_name) RLIKE '\\b(mix|powder)\\b' THEN 'Powder' ELSE 'Liquid' END
    WHEN lower(p.category_name) RLIKE '\\bbars?\\b' THEN CASE WHEN lower(p.product_name) RLIKE '\\bbars?\\b' THEN 'Bar'
      WHEN lower(p.product_name) RLIKE '\\b(cookies?|ckie|cke|bites?|cups?|chips?)\\b' THEN 'Snack' ELSE 'Bar' END
    WHEN lower(p.category_name) RLIKE 'snack' THEN 'Snack'
    WHEN lower(p.product_name) RLIKE '\\bbars?\\b' OR p.size_unit = 'BR' THEN 'Bar'
    WHEN lower(p.product_name) RLIKE '\\b(chips?|snacks?)\\b' THEN 'Snack'
    WHEN p.size_unit IN ('LB', 'OZ', 'SV', 'GM') THEN 'Powder'
    WHEN p.size_unit = 'CT' THEN 'Capsule'
    ELSE 'Other' END AS form
FROM {{catalog}}.{{schema}}.v_active_product p;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_sales52 AS
SELECT d.product_id,
  sum(CASE WHEN d.business_date > a.asof - 364 THEN d.units END) AS units52,
  sum(CASE WHEN d.business_date > a.asof - 364 THEN d.net_sales END) AS net52,
  sum(CASE WHEN d.business_date > a.asof - 364 THEN d.item_cost END) AS cost52,
  sum(CASE WHEN d.business_date > a.asof - 728 AND d.business_date <= a.asof - 364 THEN d.units END) AS units_prior,
  sum(CASE WHEN d.business_date > a.asof - 728 AND d.business_date <= a.asof - 364 THEN d.net_sales END) AS net_prior
FROM {{catalog}}.{{schema}}.product_day_sales d
CROSS JOIN {{catalog}}.{{schema}}.v_asof a
WHERE d.business_date > a.asof - 728 AND d.business_date <= a.asof
GROUP BY d.product_id;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_product AS
WITH need AS (
  SELECT product_id, label FROM (
    SELECT t.product_id, l.label, row_number() OVER (PARTITION BY t.product_id ORDER BY t.confidence DESC) AS rn
    FROM {{catalog}}.{{schema}}.need_state_tags t
    JOIN {{catalog}}.{{schema}}.need_state_label l ON l.label_id = t.label_id
    WHERE t.band IN ('High', 'Medium')
  ) WHERE rn = 1
),
base AS (
  SELECT p.product_id, p.division_name, p.category_name, p.product_name, p.brand_name, p.is_owned,
    p.size_qty, p.size_unit, p.size_description, f.form, coalesce(n.label, p.category_name) AS need,
    coalesce(s.units52, 0) AS units52, coalesce(s.net52, 0) AS net52, coalesce(s.cost52, 0) AS cost52,
    coalesce(s.units_prior, 0) AS units_prior, coalesce(s.net_prior, 0) AS net_prior,
    s.net52 / NULLIF(s.units52, 0) AS net_per_unit
  FROM {{catalog}}.{{schema}}.v_active_product p
  JOIN {{catalog}}.{{schema}}.wb_form f ON f.product_id = p.product_id
  LEFT JOIN need n ON n.product_id = p.product_id
  LEFT JOIN {{catalog}}.{{schema}}.wb_sales52 s ON s.product_id = p.product_id
),
banded AS (
  SELECT b.*, ntile(3) OVER (PARTITION BY b.form ORDER BY b.net_per_unit) AS band_n FROM base b WHERE b.net_per_unit IS NOT NULL
)
SELECT b.product_id, b.division_name, b.category_name, b.product_name, b.brand_name, b.is_owned,
  b.size_qty, b.size_unit, b.size_description, b.form, b.need,
  CASE b.band_n WHEN 1 THEN 'Value' WHEN 2 THEN 'Mid' ELSE 'Premium' END AS price_band,
  b.units52, b.net52, b.cost52, b.units_prior, b.net_prior, b.net_per_unit,
  (b.units52 / NULLIF(b.units_prior, 0) - 1) * 100 AS growth_pct,
  (b.net52 - b.cost52) / NULLIF(b.net52, 0) * 100 AS margin_pct
FROM banded b
UNION ALL
SELECT b.product_id, b.division_name, b.category_name, b.product_name, b.brand_name, b.is_owned,
  b.size_qty, b.size_unit, b.size_description, b.form, b.need,
  'Unpriced' AS price_band,
  b.units52, b.net52, b.cost52, b.units_prior, b.net_prior, b.net_per_unit,
  (b.units52 / NULLIF(b.units_prior, 0) - 1) * 100 AS growth_pct,
  (b.net52 - b.cost52) / NULLIF(b.net52, 0) * 100 AS margin_pct
FROM base b WHERE b.net_per_unit IS NULL;

-- ============ 2. category growth and our share (bubble and dumbbell) ============
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_category AS
WITH c AS (
  SELECT category_name, min(division_name) AS division_name,
    sum(net52) AS net52, sum(net_prior) AS net_prior,
    sum(CASE WHEN is_owned THEN net52 ELSE 0 END) AS owned_net52,
    sum(CASE WHEN is_owned THEN net_prior ELSE 0 END) AS owned_prior,
    sum(CASE WHEN NOT is_owned THEN net52 ELSE 0 END) AS other_net52,
    sum(CASE WHEN NOT is_owned THEN net_prior ELSE 0 END) AS other_prior,
    sum(CASE WHEN NOT is_owned THEN units52 ELSE 0 END) AS other_units52,
    sum(CASE WHEN NOT is_owned THEN units_prior ELSE 0 END) AS other_units_prior
  FROM {{catalog}}.{{schema}}.wb_product GROUP BY category_name
),
r AS (
  SELECT c.*,
    (net52 / NULLIF(net_prior, 0) - 1) * 100 AS growth_pct,
    owned_net52 / NULLIF(net52, 0) * 100 AS our_share_pct,
    (owned_net52 / NULLIF(owned_prior, 0) - 1) * 100 AS our_growth_pct,
    (other_net52 / NULLIF(other_prior, 0) - 1) * 100 AS other_growth_pct
  FROM c
)
SELECT r.category_name, r.division_name, r.net52, r.net_prior, r.growth_pct, r.our_share_pct,
  r.our_growth_pct, r.other_growth_pct,
  coalesce(r.net_prior > 0, false) AS growth_ok,
  coalesce(r.owned_prior >= greatest(coalesce(t.split_min_prior, 0), 0.01)
    AND r.other_prior >= greatest(coalesce(t.split_min_prior, 0), 0.01), false) AS split_ok,
  coalesce(r.growth_pct >= t.opp_growth_min AND r.our_share_pct < t.opp_share_max, false) AS opportunity,
  row_number() OVER (ORDER BY r.net52 DESC) AS net_rank,
  row_number() OVER (ORDER BY r.growth_pct DESC NULLS LAST) AS growth_rank,
  t.chart_categories,
  -- v2 ranking inputs (70_workbench_price.sql): net sales USD each side, other-brand units, share change in points.
  r.owned_net52 AS owned_net52_usd, r.owned_prior AS owned_prior_usd, r.other_net52 AS other_net52_usd, r.other_prior AS other_prior_usd,
  r.other_units52, r.other_units_prior,
  r.owned_prior / NULLIF(r.net_prior, 0) * 100 AS our_share_prior_pct,
  r.our_share_pct - r.owned_prior / NULLIF(r.net_prior, 0) * 100 AS share_change_pts
FROM r CROSS JOIN {{catalog}}.{{schema}}.wb_threshold t;

-- ============ 3. monthly units (last 12 complete months, plus the same months a year earlier) ============
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_product_month AS
SELECT d.product_id, date_trunc('month', d.business_date) AS month_start, sum(d.units) AS units
FROM {{catalog}}.{{schema}}.product_day_sales d
CROSS JOIN {{catalog}}.{{schema}}.v_asof a
WHERE d.business_date >= add_months(date_trunc('month', a.asof), -24)
  AND d.business_date < date_trunc('month', a.asof)
GROUP BY d.product_id, date_trunc('month', d.business_date);

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_product_trend AS
-- A fixed 12-month spine, so every product's series has 12 points in the same months (zero where nothing sold),
-- and tp and owned sparklines line up. months_ahead only counts months that had sales a year earlier.
WITH spine AS (
  SELECT explode(sequence(add_months(date_trunc('month', a.asof), -12), add_months(date_trunc('month', a.asof), -1), INTERVAL 1 MONTH)) AS month_start
  FROM {{catalog}}.{{schema}}.v_asof a
),
prods AS (SELECT DISTINCT product_id FROM {{catalog}}.{{schema}}.wb_product_month),
cur AS (
  SELECT p.product_id, s.month_start, coalesce(m.units, 0) AS units, py.units AS prior_units
  FROM prods p CROSS JOIN spine s
  LEFT JOIN {{catalog}}.{{schema}}.wb_product_month m ON m.product_id = p.product_id AND m.month_start = s.month_start
  LEFT JOIN {{catalog}}.{{schema}}.wb_product_month py ON py.product_id = p.product_id AND py.month_start = add_months(s.month_start, -12)
)
SELECT product_id,
  transform(sort_array(collect_list(named_struct('m', month_start, 'u', units))), x -> x.u) AS trend_units,
  sum(CASE WHEN prior_units IS NOT NULL AND units > prior_units THEN 1 ELSE 0 END) AS months_ahead,
  sum(CASE WHEN prior_units IS NOT NULL THEN 1 ELSE 0 END) AS months
FROM cur GROUP BY product_id;

-- ============ 4. judged pairs with the recomputed fit ============
-- fit: Same needs the judge score at or above judge_same_threshold AND the same derived form. Close needs judge_close_threshold.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_pair AS
SELECT e.pair_id, e.tp_product_id, e.owned_product_id, e.judge_score, e.judge_confidence, e.similarity,
  tf.form AS tp_form, ofm.form AS own_form, (tf.form = ofm.form) AS same_form,
  CASE WHEN e.judge_score >= t.same_min AND tf.form = ofm.form THEN 'Same use & format'
       WHEN e.judge_score >= t.close_min THEN 'Close alternative'
       ELSE 'No good match' END AS fit
FROM {{catalog}}.{{schema}}.equivalent_pairs e
CROSS JOIN {{catalog}}.{{schema}}.wb_threshold t
JOIN {{catalog}}.{{schema}}.v_active_product tpa ON tpa.product_id = e.tp_product_id
JOIN {{catalog}}.{{schema}}.wb_form tf ON tf.product_id = e.tp_product_id
JOIN {{catalog}}.{{schema}}.wb_form ofm ON ofm.product_id = e.owned_product_id
WHERE e.owned_product_id IS NOT NULL AND e.judge_score IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM {{catalog}}.{{schema}}.v_active_product ob WHERE ob.is_owned AND ob.brand_name = tpa.brand_name)
  AND tpa.product_name <> (SELECT max(own.product_name) FROM {{catalog}}.{{schema}}.v_active_product own WHERE own.product_id = e.owned_product_id);

-- ============ 5. product swaps: best Same or Close pair per other-brand product ============
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_swaps AS
WITH ranked AS (
  SELECT p.*, row_number() OVER (PARTITION BY p.tp_product_id
    ORDER BY CASE p.fit WHEN 'Same use & format' THEN 2 WHEN 'Close alternative' THEN 1 ELSE 0 END DESC, p.judge_score DESC) AS rn
  FROM {{catalog}}.{{schema}}.wb_pair p
  WHERE p.fit <> 'No good match'
)
SELECT r.pair_id, r.tp_product_id, r.own_form, r.fit, r.judge_score, r.same_form,
  coalesce(pr.reason, concat('Judge score ', CAST(round(r.judge_score, 2) AS STRING), ' of 2. ',
    CASE WHEN r.same_form THEN 'Same form, so this counts as the same job and format.'
         ELSE 'Different form, so this is a close alternative only.' END)) AS reason,
  pr.reason IS NOT NULL AS reason_is_ai,
  tp.product_name AS tp_name, tp.brand_name AS tp_brand, tp.category_name, tp.division_name, tp.need,
  tp.form AS tp_form, concat(tp.size_qty, ' ', tp.size_unit) AS tp_size, tp.price_band AS tp_price_band,
  tp.units52 AS tp_units52, tp.growth_pct AS tp_growth_pct, tp.margin_pct AS tp_margin_pct,
  tp.net52 / NULLIF(cat.net52, 0) * 100 AS tp_share_pct,
  own.product_name AS own_name, own.brand_name AS own_brand, own.form AS own_form_name,
  concat(own.size_qty, ' ', own.size_unit) AS own_size, own.price_band AS own_price_band,
  own.units52 AS own_units52, own.growth_pct AS own_growth_pct, own.margin_pct AS own_margin_pct,
  own.net52 / NULLIF(cat.net52, 0) * 100 AS own_share_pct,
  CASE WHEN own.margin_pct > 0 AND tp.margin_pct > 0 THEN round(own.margin_pct / tp.margin_pct * 100) END AS margin_index,
  ttp.trend_units AS tp_trend, town.trend_units AS own_trend,
  ttp.months_ahead AS tp_months_ahead
FROM ranked r
JOIN {{catalog}}.{{schema}}.wb_product tp ON tp.product_id = r.tp_product_id
JOIN {{catalog}}.{{schema}}.wb_product own ON own.product_id = r.owned_product_id
JOIN {{catalog}}.{{schema}}.wb_category cat ON cat.category_name = tp.category_name
LEFT JOIN {{catalog}}.{{schema}}.wb_product_trend ttp ON ttp.product_id = r.tp_product_id
LEFT JOIN {{catalog}}.{{schema}}.wb_product_trend town ON town.product_id = r.owned_product_id
LEFT JOIN {{catalog}}.{{schema}}.pair_reason pr ON pr.pair_id = r.pair_id
WHERE r.rn = 1;

-- ============ 6. development opportunities: other-brand products with no Same or Close owned pair ============
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_opportunity_products AS
WITH best AS (
  SELECT tp_product_id, max(CASE WHEN fit = 'Same use & format' THEN 2 WHEN fit = 'Close alternative' THEN 1 ELSE 0 END) AS best_rank
  FROM {{catalog}}.{{schema}}.wb_pair GROUP BY tp_product_id
)
SELECT t.product_id AS tp_product_id, wp.product_name, wp.brand_name, wp.division_name, wp.category_name,
  wp.form, wp.need, wp.price_band,
  concat(wp.need, ' | ', wp.form) AS opp_key,
  (coalesce(b.best_rank, 0) = 0) AS gap,
  wp.units52, wp.units_prior, wp.growth_pct, wp.margin_pct,
  coalesce(tr.months_ahead, 0) AS months_ahead, coalesce(tr.months, 0) AS months,
  concat(wp.category_name, ' · ', wp.form) AS cancel_key
FROM {{catalog}}.{{schema}}.tp_top t
JOIN {{catalog}}.{{schema}}.wb_product wp ON wp.product_id = t.product_id
LEFT JOIN best b ON b.tp_product_id = t.product_id
LEFT JOIN {{catalog}}.{{schema}}.wb_product_trend tr ON tr.product_id = t.product_id
WHERE NOT EXISTS (SELECT 1 FROM {{catalog}}.{{schema}}.v_active_product ob WHERE ob.is_owned AND ob.brand_name = wp.brand_name);

-- Up to three closest owned candidates per other-brand product, by judge score. Owned products with the same name count once.
-- why says why the candidate is not a swap.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_opportunity_candidates AS
WITH cand AS (
  SELECT p.tp_product_id, p.pair_id, p.owned_product_id, own.product_name AS owned_name, own.brand_name AS owned_brand,
    own.form AS owned_form, concat(own.size_qty, ' ', own.size_unit) AS owned_size, own.price_band AS owned_price_band,
    p.judge_score, p.fit, p.same_form, p.own_form, tp.form AS tp_form, t.close_min,
    row_number() OVER (PARTITION BY p.tp_product_id, own.product_name ORDER BY p.judge_score DESC) AS name_rk
  FROM {{catalog}}.{{schema}}.wb_pair p
  CROSS JOIN {{catalog}}.{{schema}}.wb_threshold t
  JOIN {{catalog}}.{{schema}}.wb_product tp ON tp.product_id = p.tp_product_id
  JOIN {{catalog}}.{{schema}}.wb_product own ON own.product_id = p.owned_product_id
),
ranked AS (
  SELECT c.*, row_number() OVER (PARTITION BY c.tp_product_id ORDER BY c.judge_score DESC) AS rk
  FROM cand c WHERE c.name_rk = 1
)
SELECT r.tp_product_id, r.pair_id, r.owned_product_id, r.owned_name, r.owned_brand, r.owned_form, r.owned_size,
  r.owned_price_band, r.judge_score, r.fit, r.same_form,
  coalesce(pr.reason, concat_ws(' ',
    CASE WHEN r.same_form THEN 'Same format, judged a different use.'
         ELSE concat('Different format: ', r.own_form, ' against ', r.tp_form, '.') END,
    CASE WHEN r.judge_score < r.close_min
         THEN concat('Judge score ', CAST(round(r.judge_score, 2) AS STRING), ' of 2, below the close threshold of ', CAST(r.close_min AS STRING), '.')
         ELSE concat('Judge score ', CAST(round(r.judge_score, 2) AS STRING), ' of 2. Rejected in review.') END)) AS why,
  pr.reason IS NOT NULL AS why_is_ai,
  r.rk
FROM ranked r
LEFT JOIN {{catalog}}.{{schema}}.pair_reason pr ON pr.pair_id = r.pair_id
WHERE r.rk <= 3;

-- Opportunity groups (gap products only). Margin proxy is GNC's own margin in the same category and form.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_opportunities AS
WITH g AS (SELECT * FROM {{catalog}}.{{schema}}.wb_opportunity_products WHERE gap),
g2 AS (
  SELECT g.opp_key, g.need, g.form, max_by(g.price_band, g.units52) AS price_band,
    max_by(g.category_name, g.units52) AS category_name,
    max_by(g.cancel_key, g.units52) AS cancel_key,
    count(*) AS products, sum(g.units52) AS units52,
    sum(CASE WHEN g.growth_pct IS NOT NULL THEN g.units52 * g.growth_pct END)
      / NULLIF(sum(CASE WHEN g.growth_pct IS NOT NULL THEN g.units52 END), 0) AS growth_pct,
    min(g.months_ahead) AS months_ahead_min, max(g.months) AS months
  FROM g GROUP BY g.opp_key, g.need, g.form
),
owned_margin AS (
  SELECT category_name, form, (sum(net52) - sum(cost52)) / NULLIF(sum(net52), 0) * 100 AS own_margin_pct
  FROM {{catalog}}.{{schema}}.wb_product WHERE is_owned GROUP BY category_name, form
)
SELECT g2.*, om.own_margin_pct
FROM g2
LEFT JOIN owned_margin om ON om.category_name = g2.category_name AND om.form = g2.form;

-- ============ 7. expiring lots (High tier, active products) ============
-- pace is units PER WEEK at the DC (v_lot_action.pace = lot_wk_units). pace_day and the day counts convert it to per day.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_dc_pace_day AS
SELECT dc_id, product_id, avg(wk_units) / 7 AS pace_day
FROM {{catalog}}.{{schema}}.dc_pace GROUP BY dc_id, product_id;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_lots AS
-- The suggested action is decided here, once, from the day counts the screen shows (v_lot_action only knows that a
-- target DC has less cover). Transfer only when the target sells the lot at least 5 days before expiry; otherwise
-- Mark down, and the target is dropped so the screen never offers a transfer the numbers contradict.
WITH l AS (
  SELECT la.lot_id, la.lot_number, la.product_id, coalesce(wp.product_name, la.product) AS product_name,
    coalesce(la.category, wp.category_name) AS category_name, la.dc_id, la.dc, la.days, la.on_hand,
    la.pace, la.pace / 7.0 AS pace_day, la.remaining, la.risk, la.tier, la.transfer_to AS candidate_dc,
    tdc.dc_id AS candidate_dc_id, tp.pace_day AS candidate_pace,
    la.on_hand / NULLIF(tp.pace_day, 0) AS candidate_days,
    la.on_hand / NULLIF(la.pace / 7.0, 0) AS here_days
  FROM {{catalog}}.{{schema}}.v_lot_action la
  JOIN {{catalog}}.{{schema}}.wb_product wp ON wp.product_id = la.product_id
  LEFT JOIN {{catalog}}.{{schema}}.v_dc tdc ON tdc.dc_name = la.transfer_to
  LEFT JOIN {{catalog}}.{{schema}}.wb_dc_pace_day tp ON tp.dc_id = tdc.dc_id AND tp.product_id = la.product_id
  WHERE la.tier = 'High'
),
d AS (SELECT l.*, coalesce(l.candidate_days <= l.days - 5, false) AS transfer_ok FROM l)
SELECT lot_id, lot_number, product_id, product_name, category_name, dc_id, dc, days, on_hand, pace, pace_day,
  remaining, risk, tier,
  CASE WHEN transfer_ok THEN candidate_dc END AS transfer_to,
  CASE WHEN transfer_ok THEN 'Transfer' ELSE 'Mark down' END AS suggested_action,
  CASE WHEN transfer_ok THEN candidate_dc_id END AS target_dc_id,
  CASE WHEN transfer_ok THEN candidate_pace END AS target_pace,
  CASE WHEN transfer_ok THEN candidate_days END AS target_days,
  here_days,
  -- Kept so the screen can say why a transfer was not suggested (nearest centre with less cover, and its day count).
  candidate_dc, candidate_days
FROM d;

-- ============ 8. why subscribers cancel, by category and form. SYNTHETIC. ============
-- Shaped like the GNC dev findings. Base shares are the overall mix. Each key gets a fixed multiplier between
-- 0.75 and 1.25 per theme (hash of key and theme), then is normalised to 100. Other is the remainder of the overall mix.
-- Dev replacement: aggregate subscription_cancel_facts by subclass with the same theme labels.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_cancel_mix_synthetic AS
WITH themes AS (
  SELECT * FROM VALUES
    ('Too much product or cadence', 27.0, 1), ('No reason given', 13.0, 2), ('Did not mean to subscribe', 11.0, 3),
    ('Disengaged or no longer needed', 10.0, 4), ('Price', 8.0, 5), ('Out of stock', 7.0, 6), ('Payment failed', 3.0, 7),
    ('Product discontinued', 2.5, 8), ('Order not received', 2.0, 9), ('Switched', 2.0, 10), ('Product issue', 2.0, 11),
    ('Other', 12.5, 12)
  AS t(theme, base_share, sort_order)
),
keys AS (SELECT DISTINCT category_name, form FROM {{catalog}}.{{schema}}.wb_product),
w AS (
  SELECT k.category_name, k.form, t.theme, t.sort_order,
    t.base_share * (0.75 + pmod(hash(k.category_name, k.form, t.theme), 1000) / 1000.0 * 0.5) AS weight
  FROM keys k CROSS JOIN themes t
)
SELECT category_name, form, concat(category_name, ' · ', form) AS subclass_key, theme, sort_order,
  round(weight / sum(weight) OVER (PARTITION BY category_name, form) * 100, 1) AS share_pct,
  'synthetic' AS source
FROM w;

-- wb_cancel_mix is what the app reads. Created only if missing, so re-running this file never replaces the real
-- mix that sql/dev/67_cancel_mix_dev.sql builds in a customer workspace.
CREATE VIEW IF NOT EXISTS {{catalog}}.{{schema}}.wb_cancel_mix AS
SELECT * FROM {{catalog}}.{{schema}}.wb_cancel_mix_synthetic;

-- ============ 9. the strip numbers ============
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_kpi AS
SELECT
  (SELECT count(*) FROM {{catalog}}.{{schema}}.v_active_product) AS active_products,
  (SELECT count(*) FROM {{catalog}}.{{schema}}.wb_opportunity_products) AS checked_products,
  (SELECT count(*) FROM {{catalog}}.{{schema}}.wb_swaps) AS swap_candidates,
  (SELECT count(*) FROM {{catalog}}.{{schema}}.wb_swaps WHERE fit = 'Same use & format') AS strong_matches,
  (SELECT count(*) FROM {{catalog}}.{{schema}}.wb_opportunity_products WHERE gap) AS gap_products,
  (SELECT count(*) FROM {{catalog}}.{{schema}}.wb_opportunities) AS opportunities,
  (SELECT count(*) FROM {{catalog}}.{{schema}}.wb_lots) AS lots,
  (SELECT coalesce(sum(remaining), 0) FROM {{catalog}}.{{schema}}.wb_lots) AS lot_units_at_risk,
  (SELECT count(*) FROM {{catalog}}.{{schema}}.wb_lots WHERE target_pace IS NOT NULL AND target_days <= days - 5) AS lots_sellable_elsewhere,
  (SELECT count(*) FROM {{catalog}}.{{schema}}.v_active_product WHERE NOT is_owned AND brand_name IN (SELECT brand_name FROM {{catalog}}.{{schema}}.v_active_product WHERE is_owned)) AS unflagged_gnc_products,
  (SELECT count(*) FROM {{catalog}}.{{schema}}.need_state_tags WHERE band IN ('High', 'Medium')) AS tagged_products,
  (SELECT count(*) FROM {{catalog}}.{{schema}}.wb_category WHERE opportunity) AS opportunity_categories,
  (SELECT asof FROM {{catalog}}.{{schema}}.v_asof) AS asof;
