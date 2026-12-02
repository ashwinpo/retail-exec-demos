-- Activation: reorder recommendations for At risk / Watch store x need-state pairs.
-- Top 3 SKUs per pair, ranked by trailing 8-week gross margin dollars (so GNC-owned SKUs surface where their
-- margin is higher). Suggested units bring on-hand to 5 weeks of expected New Year cover.
-- Rebuilt on every run, so any status written back by the app is reset. A write-back job should merge by recommendation_id.
-- Change data feed is on so the app can read changes.

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.act_reorder_recommendations
COMMENT 'Proposed reorder units per store x SKU for At risk and Watch need-state pairs, to reach 5 weeks of expected New Year cover. Status is Proposed until the app writes back. Rebuilt daily.'
TBLPROPERTIES (delta.enableChangeDataFeed = true)
AS
WITH asof AS (
  SELECT max(business_date) AS as_of FROM {{catalog}}.{{schema}}.src_sales_line
), sku AS (
  SELECT s.store_id, s.product_id,
    sum(s.quantity) / 8.0 AS wk_units,
    sum(s.net_sales) / 8.0 AS wk_sales,
    sum(s.net_sales - s.item_cost) / 8.0 AS wk_gm
  FROM {{catalog}}.{{schema}}.src_sales_line s, asof a
  WHERE s.business_date > date_sub(a.as_of, 56)
  GROUP BY ALL
), pairs AS (
  SELECT r.store_id, r.need_state, r.readiness, r.weeks_of_cover, r.operator_id, r.operator_name, r.region, r.store_type,
    coalesce(l.unit_lift, 1) AS unit_lift
  FROM {{catalog}}.{{schema}}.ny_store_readiness r
  LEFT JOIN {{catalog}}.{{schema}}.ny_need_state_lift l ON l.need_state = r.need_state
  WHERE r.readiness IN ('At risk', 'Watch')
), ranked AS (
  SELECT p.*, d.product_id, d.brand_name, d.brand_owner, d.category_name,
    k.wk_units, k.wk_sales, k.wk_gm,
    row_number() OVER (PARTITION BY p.store_id, p.need_state ORDER BY k.wk_gm DESC) AS sku_rank
  FROM pairs p
  JOIN sku k ON k.store_id = p.store_id
  JOIN {{catalog}}.{{schema}}.dim_product d ON d.product_id = k.product_id AND d.need_state = p.need_state
), top AS (
  SELECT r.*, greatest(coalesce(i.on_hand_qty, 0), 0) AS on_hand_units
  FROM ranked r
  LEFT JOIN {{catalog}}.{{schema}}.src_inventory i ON i.store_id = r.store_id AND i.product_id = r.product_id
  WHERE r.sku_rank <= 3
)
SELECT concat_ws('|', t.store_id, t.product_id, replace(t.need_state, ' ', '_')) AS recommendation_id,
  a.as_of,
  t.store_id, t.operator_id, t.operator_name, t.region, t.store_type,
  t.need_state, t.readiness, t.weeks_of_cover,
  t.sku_rank, t.product_id, t.brand_name, t.brand_owner, t.category_name,
  round(t.wk_units, 2) AS weekly_units,
  t.on_hand_units,
  5 AS target_weeks_cover,
  cast(greatest(ceil(5 * t.wk_units * t.unit_lift - t.on_hand_units), 0) AS INT) AS suggested_units,
  round(t.wk_gm, 2) AS weekly_gross_margin,
  round(t.wk_gm / nullif(t.wk_sales, 0), 3) AS gross_margin_pct,
  'Proposed' AS status,
  cast(NULL AS TIMESTAMP) AS status_updated_at
FROM top t CROSS JOIN asof a
WHERE greatest(ceil(5 * t.wk_units * t.unit_lift - t.on_hand_units), 0) > 0;

-- Default for rows the app inserts later (table feature needed before a column default can be set)
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations SET TBLPROPERTIES ('delta.feature.allowColumnDefaults' = 'supported');
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN status SET DEFAULT 'Proposed';

SELECT readiness, need_state, count(DISTINCT store_id) stores, count(*) skus, sum(suggested_units) suggested_units
FROM {{catalog}}.{{schema}}.act_reorder_recommendations GROUP BY ALL ORDER BY 1, 2;
