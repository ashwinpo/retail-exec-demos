-- Mirror-only demo adjustments on top of the synthetic silver. Runs after 00_synthetic_silver.sql, before the adapters.
-- Synthetic only. Never run in GNC. Idempotent: re-running changes nothing once applied.
--
-- Why these exist: the generator's raw output does not produce the Win the New Year story on its own.
--   1. GLP-1 companion cover is thin in every region (96% of stores under 3 weeks). The story is
--      "pacing ahead with thin cover in one or two regions", so GLP-1 is restocked in the ten regions
--      that are not R11/R12 and trimmed in R11/R12.
--   2. Fibre is pacing +17% with healthy cover. Trimmed in R05 only, to give one regional fibre signal.
--   3. Protein GNC-owned share is flat (30.0% vs 30.0%). About 5% of GNC-owned protein lines from the
--      last 28 days are re-pointed to a third-party protein SKU in the same category (price kept), which
--      moves owned share down roughly 1.5 pts.
--
-- Guards: stockout pairs (on_hand = 0) are never touched, so the missed-sales story is unchanged.
-- Inventory uses greatest/least against per-SKU targets, so re-runs converge. The swap MERGE only matches
-- GNC-owned protein SKUs, and swapped rows no longer match, so re-runs are no-ops.
-- As-of is fixed at 2026-11-22 to match 00_synthetic_silver.sql.

-- ---------- 3. owned protein -> third-party protein map (same category, deterministic pick) ----------
CREATE OR REPLACE TABLE {{catalog}}._gen.protein_swap_map AS
WITH owned AS (
  SELECT product_id, cat_code FROM {{catalog}}._gen.products WHERE need_state = 'protein' AND is_pl
), tp AS (
  SELECT product_id, cat_code,
    row_number() OVER (PARTITION BY cat_code ORDER BY product_id) - 1 AS rn,
    count(*) OVER (PARTITION BY cat_code) AS n
  FROM {{catalog}}._gen.products WHERE need_state = 'protein' AND NOT is_pl
)
SELECT o.product_id AS owned_product_id, t.product_id AS swap_product_id
FROM owned o JOIN tp t ON t.cat_code = o.cat_code AND t.rn = pmod(xxhash64(o.product_id), t.n);

MERGE INTO {{catalog}}.silver.sales_line t
USING {{catalog}}._gen.protein_swap_map m
ON t.product_id = m.owned_product_id
AND t.business_date > DATE'2026-10-25'
AND pmod(xxhash64(t.transaction_id, t.line_number, 'swap'), 100) < 5
WHEN MATCHED THEN UPDATE SET t.product_id = m.swap_product_id;

-- ---------- 1-2. inventory targets (8-week weekly units per store x SKU, GLP-1 and fibre only) ----------
CREATE OR REPLACE TABLE {{catalog}}._gen.demo_inventory_targets AS
WITH u AS (
  SELECT substr(s.transaction_id, 8, 4) AS centre_id, s.product_id, sum(s.quantity) / 8.0 AS wk_units
  FROM {{catalog}}.silver.sales_line s
  WHERE s.business_date > DATE'2026-09-27'
  GROUP BY 1, 2
)
SELECT u.centre_id, u.product_id, f.region, p.need_state, u.wk_units
FROM u
JOIN {{catalog}}.silver.inventory_fulfillment_center f ON f.center_id = u.centre_id
JOIN {{catalog}}._gen.products p ON p.product_id = u.product_id
WHERE p.need_state IN ('glp1', 'fibre');

MERGE INTO {{catalog}}.silver.inventory_position_store t
USING {{catalog}}._gen.demo_inventory_targets s
ON t.centre_id = s.centre_id AND t.product_id = s.product_id
-- GLP-1 companions: restock to ~10 weeks of 8-week units everywhere except about two thirds of R11/R12 stores (cover ~5.6 weeks at the 1.78x lift)
WHEN MATCHED AND t.on_hand_qty > 0 AND s.need_state = 'glp1' AND (s.region NOT IN ('R11', 'R12') OR pmod(xxhash64(t.centre_id, 'thin'), 100) >= 65)
  THEN UPDATE SET t.on_hand_qty = greatest(t.on_hand_qty, cast(ceil(10 * s.wk_units) AS INT))
-- GLP-1 companions: trim to ~2.5 weeks of 8-week units in about two thirds of R11/R12 stores (thin cover, pacing ahead).
-- Not every store: 100% thin cover reads as fake on screen.
WHEN MATCHED AND t.on_hand_qty > 0 AND s.need_state = 'glp1' AND s.region IN ('R11', 'R12') AND pmod(xxhash64(t.centre_id, 'thin'), 100) < 65
  THEN UPDATE SET t.on_hand_qty = least(t.on_hand_qty, cast(ceil(2.5 * s.wk_units) AS INT))
-- Fibre: trim in R05 only. Low-velocity SKUs (under 0.5 units/week) go to zero, the rest to one unit.
-- A per-SKU multiplier cannot get cover below 3 weeks because each stocked SKU keeps a minimum of one unit.
-- Zero on-hand on SKUs that still sell does not add missed sales (missed sales need no sales in 21 days).
WHEN MATCHED AND t.on_hand_qty > 0 AND s.need_state = 'fibre' AND s.region = 'R05' AND pmod(xxhash64(t.centre_id, 'thin'), 100) < 70 AND s.wk_units < 0.5
  THEN UPDATE SET t.on_hand_qty = 0
WHEN MATCHED AND t.on_hand_qty > 0 AND s.need_state = 'fibre' AND s.region = 'R05' AND pmod(xxhash64(t.centre_id, 'thin'), 100) < 70
  THEN UPDATE SET t.on_hand_qty = least(t.on_hand_qty, 1);
