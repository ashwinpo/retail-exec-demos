-- Synthetic GNC-shaped silver for the mirror workspace ONLY. Never run in GNC.
-- Table and column names mirror dev.silver (and the product and store lookups) so the
-- adapter layer is the only thing that differs between environments.
-- Shapes (category mix, owned-brand share, seasonality, weight-loss shift) are calibrated
-- to what we observed; every value is synthetic.

CREATE SCHEMA IF NOT EXISTS {{catalog}}._gen;
CREATE SCHEMA IF NOT EXISTS {{catalog}}.silver;
CREATE SCHEMA IF NOT EXISTS {{catalog}}.bronze;
CREATE SCHEMA IF NOT EXISTS {{catalog}}.lookup;

-- ---------- reference: divisions / categories ----------
CREATE OR REPLACE TABLE {{catalog}}._gen.categories AS
SELECT * FROM VALUES
  ('01','01','Protein','Protein Powder',               13.4, 0.27, 49.99, 0.50, 0.05, 'protein',     0.020),
  ('01','05','Protein','Gainer Powder',                 3.7, 0.66, 54.99, 0.48, 0.00, 'protein',    -0.010),
  ('01','09','Protein','Protein Bars & Shakes',         4.0, 0.30, 29.99, 0.42, 0.10, 'protein',     0.040),
  ('02','07','Performance','Pre Workout / Nitric Oxide',14.3, 0.19, 44.99, 0.52, 0.00, 'performance', 0.000),
  ('02','11','Performance','Creatine',                  6.5, 0.55, 34.99, 0.55, 0.00, 'performance', 0.030),
  ('02','19','Performance','Amino Acids',               3.2, 0.59, 39.99, 0.53, 0.00, 'performance',-0.020),
  ('03','13','Weight Management','Fat / Calorie Burners',3.4, 0.32, 39.99, 0.55, 0.95, 'weight',     -0.050),
  ('03','15','Weight Management','Meal Replacement',    2.0, 0.40, 44.99, 0.47, 0.90, 'weight',      0.050),
  ('03','17','Weight Management','Satiety & GLP-1 Companions',0.8,0.45,34.99,0.56, 1.00, 'glp1',     0.450),
  ('04','14','Vitamins & Minerals','Multivitamins',    10.6, 0.96, 29.99, 0.62, 0.00, 'vitamins',   -0.010),
  ('04','16','Vitamins & Minerals','Single Vitamins & Minerals',4.5,0.85,19.99,0.60,0.00,'vitamins',  0.000),
  ('05','10','Wellness','Specialty Wellness',           4.0, 0.56, 29.99, 0.57, 0.15, 'wellness',    0.020),
  ('05','12','Wellness','Herbs & Botanicals',           2.5, 0.60, 19.99, 0.58, 0.10, 'wellness',   -0.010),
  ('06','31','Food & Drink','Beverages & Electrolytes', 6.4, 0.26, 24.99, 0.45, 0.05, 'hydration',   0.060),
  ('06','33','Food & Drink','Healthy Snacks',           2.0, 0.15, 14.99, 0.40, 0.10, 'snacks',      0.000),
  ('07','23','Health','Men''s Health',                  5.7, 0.20, 34.99, 0.56, 0.00, 'mens',        0.000),
  ('07','25','Health','Women''s Health',                3.5, 0.45, 29.99, 0.57, 0.05, 'womens',      0.010),
  ('08','41','Digestive Health','Fibre & Digestive',    2.2, 0.50, 24.99, 0.55, 0.40, 'fibre',       0.150),
  ('08','43','Digestive Health','Probiotics',           2.8, 0.55, 34.99, 0.58, 0.10, 'digestive',   0.020),
  ('09','51','Non-Merchandise','Gift Cards & Fees',    0.5, 0.00, 15.00, 0.90, 0.00, 'nonmerch',    0.000),
  ('09','53','Non-Merchandise','Bottle Deposits & Inserts',0.4,0.00, 0.50, 0.95, 0.00, 'nonmerch',   0.000),
  ('10','55','Gear & Accessories','Shakers, Straps & Bags',0.5,0.30, 12.99, 0.55, 0.00, 'gear',      0.020)
AS t(div_code, cat_code, div_name, cat_name, weight, pl_share, avg_price, margin, wl_rate, need_state, yearly_trend);

-- product hierarchy lookups (hierarchy_lvl1 / hierarchy_lvl2: code to description)
CREATE OR REPLACE TABLE {{catalog}}.lookup.hierarchy_lvl1 AS
SELECT DISTINCT div_code AS HL1_CODE, concat(' ', div_name, ' ') AS HL1_FULL_DESC FROM {{catalog}}._gen.categories;
CREATE OR REPLACE TABLE {{catalog}}.lookup.hierarchy_lvl2 AS
SELECT div_code AS HL1_CODE, cat_code AS HL2_CODE, concat(' ', cat_name, ' ') AS HL2_FULL_DESC FROM {{catalog}}._gen.categories;

-- ---------- products ----------
-- size_code is "qty|unit" in item-master units (LB, OZ, GM, CT, SV, BR, EA); sizes are chosen per need state
CREATE OR REPLACE TABLE {{catalog}}._gen.products AS
WITH base AS (
  SELECT c.*, s.n AS sku_rank
  FROM {{catalog}}._gen.categories c
  LATERAL VIEW explode(sequence(1, cast(round(c.weight * 9) + 25 AS INT))) s AS n
), h AS (
  SELECT *,
    pmod(xxhash64(cat_code, sku_rank, 'pl'), 1000000) / 1000000.0 AS u_pl,
    pmod(xxhash64(cat_code, sku_rank, 'pr'), 1000000) / 1000000.0 AS u_pr,
    pmod(xxhash64(cat_code, sku_rank, 'wl'), 1000000) / 1000000.0 AS u_wl,
    pmod(xxhash64(cat_code, sku_rank, 'br'), 1000000) / 1000000.0 AS u_br
  FROM base
)
SELECT
  lpad(cast(1000000 + row_number() OVER (ORDER BY div_code, cat_code, sku_rank) * 37 AS STRING), 7, '0') AS product_id,
  div_code, cat_code, need_state, yearly_trend, div_name, cat_name, sku_rank,
  lpad(cast(1 + pmod(sku_rank, 6) AS STRING), 2, '0') AS class_code,
  u_pl < pl_share AS is_pl,
  u_wl < wl_rate AS is_wl,
  round(avg_price * (0.6 + 0.8 * u_pr), 2) AS list_price,
  margin + CASE WHEN u_pl < pl_share THEN 0.07 ELSE -0.03 END AS margin,
  -- brands follow category, as on a real shelf
  CASE WHEN u_pl < pl_share THEN
    CASE need_state
      WHEN 'protein' THEN element_at(array('GNC Pro Performance','Beyond Raw'), 1 + cast(u_br * 2 AS INT))
      WHEN 'performance' THEN element_at(array('GNC AMP','Beyond Raw','GNC Pro Performance'), 1 + cast(u_br * 3 AS INT))
      WHEN 'vitamins' THEN element_at(array('GNC Mega Men','GNC Women''s Ultra Mega','GNC Preventive Nutrition'), 1 + cast(u_br * 3 AS INT))
      WHEN 'weight' THEN 'GNC Total Lean'
      WHEN 'glp1' THEN element_at(array('GNC Total Lean','GNC Total Lean','GNC Pro Performance'), 1 + cast(u_br * 3 AS INT))
      WHEN 'fibre' THEN 'GNC Preventive Nutrition'
      WHEN 'digestive' THEN 'GNC Preventive Nutrition'
      WHEN 'wellness' THEN element_at(array('GNC Herbal Plus','GNC Preventive Nutrition'), 1 + cast(u_br * 2 AS INT))
      WHEN 'hydration' THEN 'GNC Pro Performance'
      WHEN 'snacks' THEN 'GNC Total Lean'
      WHEN 'mens' THEN 'GNC Mega Men'
      WHEN 'womens' THEN 'GNC Women''s Ultra Mega'
      WHEN 'gear' THEN 'GNC Pro Performance'
      WHEN 'nonmerch' THEN 'GNC Preventive Nutrition'
      ELSE 'GNC Preventive Nutrition' END
  ELSE
    CASE need_state
      WHEN 'protein' THEN element_at(array('Apex Labs','Ironclad Nutrition','Summit Sport'), 1 + cast(u_br * 3 AS INT))
      WHEN 'performance' THEN element_at(array('Kinetic Labs','Ironclad Nutrition','Summit Sport'), 1 + cast(u_br * 3 AS INT))
      WHEN 'hydration' THEN element_at(array('Bolt Hydration','TrueFuel'), 1 + cast(u_br * 2 AS INT))
      WHEN 'vitamins' THEN element_at(array('Northfield','Vital Peak','Evergreen Naturals'), 1 + cast(u_br * 3 AS INT))
      WHEN 'gear' THEN element_at(array('Summit Sport','Ironclad Nutrition'), 1 + cast(u_br * 2 AS INT))
      ELSE element_at(array('Vital Peak','PureForm','Evergreen Naturals','Northfield'), 1 + cast(u_br * 4 AS INT)) END
  END AS brand_name,
  -- item core name (no size, no flavour): the item-master style name is built in silver.product_master
  CASE need_state
      WHEN 'protein' THEN element_at(array('Whey Protein','Plant Protein','Isolate','Protein Blend'), 1 + pmod(sku_rank, 4))
      WHEN 'performance' THEN element_at(array('Pre-Workout','Creatine Monohydrate','BCAA','Pump Formula'), 1 + pmod(sku_rank, 4))
      WHEN 'vitamins' THEN element_at(array('Daily Multi','Vitamin D3','Omega-3','Energy Multi'), 1 + pmod(sku_rank, 4))
      WHEN 'weight' THEN element_at(array('Thermo Burn','Carb Control','Meal Shake'), 1 + pmod(sku_rank, 3))
      WHEN 'glp1' THEN element_at(array('Satiety Shake','Protein + Fiber Support','Muscle Preserve','Lean Hydration Mix'), 1 + pmod(sku_rank, 4))
      WHEN 'fibre' THEN element_at(array('Daily Fiber','Psyllium Husk'), 1 + pmod(sku_rank, 2))
      WHEN 'digestive' THEN element_at(array('Probiotic 50B','Digestive Enzymes'), 1 + pmod(sku_rank, 2))
      WHEN 'hydration' THEN element_at(array('Electrolyte Mix','Hydration Sticks','Sports Drink'), 1 + pmod(sku_rank, 3))
      WHEN 'snacks' THEN element_at(array('Protein Bar','Protein Chips'), 1 + pmod(sku_rank, 2))
      WHEN 'mens' THEN element_at(array('Mens Vitality','Prostate Support','Testosterone Support'), 1 + pmod(sku_rank, 3))
      WHEN 'womens' THEN element_at(array('Womens Multi','Collagen','Prenatal'), 1 + pmod(sku_rank, 3))
      WHEN 'nonmerch' THEN element_at(array('Gift Card','Bottle Deposit','Box Insert','Shipping Fee'), 1 + pmod(sku_rank, 4))
      WHEN 'gear' THEN element_at(array('Shaker Bottle','Wrist Wraps','Gym Bag','Lifting Straps'), 1 + pmod(sku_rank, 4))
      ELSE element_at(array('Ashwagandha','Turmeric','Elderberry','Magnesium'), 1 + pmod(sku_rank, 4)) END AS item_core,
  CASE need_state
      WHEN 'nonmerch' THEN CAST(NULL AS STRING)
      WHEN 'gear' THEN CAST(NULL AS STRING)
      ELSE element_at(array('Chocolate','Vanilla','Unflavoured','Fruit Punch','Lemon Lime','Berry'), 1 + pmod(sku_rank * 7 + cast(u_br * 6 AS INT), 6)) END AS flavour,
  CASE need_state
      WHEN 'protein' THEN element_at(array('5|LB','2|LB','1|LB','12|BR'), 1 + pmod(sku_rank, 4))
      WHEN 'performance' THEN element_at(array('8.8|OZ','300|GM','30|SV','20|SV'), 1 + pmod(sku_rank, 4))
      WHEN 'vitamins' THEN element_at(array('60|CT','90|CT','120|CT'), 1 + pmod(sku_rank, 3))
      WHEN 'weight' THEN element_at(array('60|CT','30|SV','60|CT'), 1 + pmod(sku_rank, 3))
      WHEN 'glp1' THEN element_at(array('14|SV','30|SV','1|LB'), 1 + pmod(sku_rank, 3))
      WHEN 'fibre' THEN element_at(array('12|OZ','30|SV'), 1 + pmod(sku_rank, 2))
      WHEN 'digestive' THEN element_at(array('30|CT','60|CT'), 1 + pmod(sku_rank, 2))
      WHEN 'hydration' THEN element_at(array('30|CT','16|OZ','20|SV'), 1 + pmod(sku_rank, 3))
      WHEN 'snacks' THEN element_at(array('12|BR','12|CT'), 1 + pmod(sku_rank, 2))
      WHEN 'nonmerch' THEN '1|EA'
      WHEN 'gear' THEN '1|EA'
      ELSE element_at(array('90|CT','60|CT','120|CT','4|OZ'), 1 + pmod(sku_rank, 4)) END AS size_code,
  weight / (round(weight * 9) + 25) * power(sku_rank, -0.8) * 3.0 AS sku_weight,
  CASE WHEN pmod(xxhash64(cat_code, sku_rank, 'upc'), 100) < 85
       THEN lpad(cast(pmod(xxhash64(cat_code, sku_rank, 'upc2'), 1000000000000) AS STRING), 12, '0') END AS upc_code
FROM h;

-- ---------- product master (item-master shape: hierarchy names, size, flags) ----------
CREATE OR REPLACE TABLE {{catalog}}.silver.product_master AS
WITH p AS (
  SELECT g.*,
    CASE WHEN g.need_state = 'nonmerch' THEN 'GNC' ELSE g.brand_name END AS brand_out,
    split(g.size_code, '[|]')[0] AS size_num,
    split(g.size_code, '[|]')[1] AS size_unit_code
  FROM {{catalog}}._gen.products g
)
SELECT p.product_id,
  p.div_code AS division, p.cat_code AS category, p.class_code, concat(p.class_code, '1') AS subclass,
  p.div_name AS division_name, p.cat_name AS category_name,
  element_at(array('Powder','Capsule','Tablet or gummy','Ready to drink','Bar or snack','Other'), cast(p.class_code AS INT)) AS class_name,
  concat(element_at(array('Powder','Capsule','Tablet or gummy','Ready to drink','Bar or snack','Other'), cast(p.class_code AS INT)), ' · ', p.size_unit_code) AS subclass_name,
  upper(substr(regexp_replace(p.brand_out, '[^A-Za-z]', ''), 1, 6)) AS brand_code, p.brand_out AS brand_name,
  p.size_num AS size_qty, p.size_unit_code AS size_unit,
  concat(p.size_num, ' ', p.size_unit_code) AS size_description,
  -- readable description: brand, item, flavour, size
  concat_ws(' ', p.brand_out, p.item_core, p.flavour, concat(p.size_num, ' ', p.size_unit_code)) AS product_description,
  -- item-master style short name: "GPP Whey Protein Choc 5LB" style abbreviations
  concat_ws(' ',
    concat_ws('', transform(split(p.brand_out, ' '), w -> left(w, 1))),
    left(p.item_core, 14),
    left(p.flavour, 4),
    concat(p.size_num, lower(p.size_unit_code))) AS item_description,
  upc_code,
  CASE WHEN p.is_pl THEN 'GNC' ELSE upper(substr(p.brand_out, 1, 4)) END AS primary_vendor,
  -- 2% of GNC-branded items have no private-label flag (a known data-quality gap). The flag is TRUE or NULL, never FALSE.
  CASE WHEN (p.is_pl OR p.need_state = 'nonmerch') AND pmod(xxhash64(p.product_id, 'pf'), 100) >= 2 THEN true END AS is_gnc_private_label,
  p.is_wl AS is_weight_loss_product,
  p.need_state AS need_state_seed
FROM p;

-- product draw table: per year, 10,000 buckets allocated by trended weight
CREATE OR REPLACE TABLE {{catalog}}._gen.product_buckets AS
WITH yw AS (
  SELECT y.yr, p.product_id,
    p.sku_weight * power(1 + p.yearly_trend, y.yr - 2022) * CASE WHEN p.is_wl AND p.need_state IN ('protein','fibre','glp1') THEN power(1.12, y.yr - 2022) ELSE 1 END AS w
  FROM {{catalog}}._gen.products p CROSS JOIN (SELECT explode(sequence(2021, 2026)) AS yr) y
), c AS (
  SELECT yr, product_id,
    sum(w) OVER (PARTITION BY yr ORDER BY product_id ROWS UNBOUNDED PRECEDING) / sum(w) OVER (PARTITION BY yr) AS cum_hi,
    (sum(w) OVER (PARTITION BY yr ORDER BY product_id ROWS UNBOUNDED PRECEDING) - w) / sum(w) OVER (PARTITION BY yr) AS cum_lo
  FROM yw
)
SELECT yr, b AS bucket, product_id FROM c
LATERAL VIEW explode(sequence(cast(floor(cum_lo * 10000) AS INT), greatest(cast(floor(cum_lo * 10000) AS INT), cast(floor(cum_hi * 10000) AS INT) - 1))) e AS b
WHERE b < 10000
QUALIFY row_number() OVER (PARTITION BY yr, b ORDER BY cum_lo) = 1;

-- ---------- stores ----------
CREATE OR REPLACE TABLE {{catalog}}._gen.stores AS
WITH s AS (SELECT id FROM range(600) AS t(id)),
h AS (SELECT id,
  pmod(xxhash64(id, 'ty'), 1000000) / 1000000.0 AS u_ty,
  pmod(xxhash64(id, 'st'), 1000000) / 1000000.0 AS u_st,
  pmod(xxhash64(id, 'sz'), 1000000) / 1000000.0 AS u_sz,
  pmod(xxhash64(id, 'cl'), 1000000) / 1000000.0 AS u_cl
  FROM s)
SELECT
  lpad(cast(100 + id * 11 AS STRING), 4, '0') AS center_id,
  CASE WHEN u_ty < 0.57 THEN 'F' WHEN u_ty < 0.97 THEN 'C' ELSE 'K' END AS center_type,
  element_at(array('TX','CA','FL','PA','NY','OH','NC','GA','IL','MI','VA','AZ','TN','NJ','IN','MO','SC','CO','WA','AL'), 1 + cast(power(u_st, 1.6) * 20 AS INT)) AS state,
  lpad(cast(1 + pmod(id, 12) AS STRING), 2, '0') AS region_code,
  lpad(cast(1 + pmod(id, 60) AS STRING), 2, '0') AS district_code,
  0.45 + 1.6 * power(u_sz, 1.5) AS size_factor,
  CASE WHEN u_cl < 0.05 THEN date_add('2024-01-01', cast(u_cl * 20 * 600 AS INT)) END AS closed_date
FROM h;

-- synthetic operator groups (no real equivalent found in GNC yet)
CREATE OR REPLACE TABLE {{catalog}}.bronze.store_operator AS
WITH f AS (
  SELECT center_id, district_code, row_number() OVER (ORDER BY pmod(xxhash64(center_id, 'op'), 100000)) AS rn
  FROM {{catalog}}._gen.stores WHERE center_type = 'F'
)
SELECT center_id AS CENTER_ID,
  concat('FR', lpad(cast(cast(rn / 4.3 AS INT) + 1 AS STRING), 3, '0')) AS OPERATOR_ID,
  element_at(array('Summit','Riverbend','Lakeshore','Ironwood','Bluebonnet','Peachtree','Harbor','Granite','Prairie','Coastal','Redwood','Magnolia','Keystone','Canyon','Evergreen','Liberty','Pioneer','Sunbelt','Northstar','Cedar'),
    1 + pmod(cast(rn / 4.3 AS INT), 20)) || ' ' ||
  element_at(array('Health Partners','Wellness Group','Nutrition LLC','Vitality Inc','Fitness Holdings'), cast(1 + pmod(cast(rn / 4.3 AS INT) DIV 20, 5) AS INT)) AS OPERATOR_NAME
FROM f
UNION ALL
SELECT center_id, concat('CO-D', district_code), concat('Company stores, District ', district_code)
FROM {{catalog}}._gen.stores WHERE center_type <> 'F';

CREATE OR REPLACE TABLE {{catalog}}.silver.inventory_fulfillment_center AS
SELECT center_id,
  -- region follows geography so drill-downs stay consistent (codes in silver, names come from the adapter's lookup)
  CASE WHEN state IN ('NY','NJ') THEN 'R01' WHEN state IN ('PA','VA') THEN 'R02' WHEN state IN ('NC','SC','GA') THEN 'R03'
       WHEN state = 'FL' THEN 'R04' WHEN state IN ('OH','MI','IN','IL') THEN 'R05' WHEN state = 'MO' THEN 'R06'
       WHEN state = 'TX' THEN 'R07' WHEN state IN ('TN','AL') THEN 'R08' WHEN state = 'CO' THEN 'R09'
       WHEN state = 'WA' THEN 'R10' WHEN state = 'CA' THEN 'R11' WHEN state = 'AZ' THEN 'R12' ELSE 'R03' END AS region,
  CASE WHEN closed_date IS NULL THEN 'OPEN' ELSE 'CLOSED' END AS operating_status, state
FROM {{catalog}}._gen.stores
UNION ALL SELECT '0901', 'R00', 'OPEN', NULL
UNION ALL SELECT '0902', 'R00', 'OPEN', NULL;

CREATE OR REPLACE TABLE {{catalog}}.bronze.store_master_raw AS
SELECT center_id AS CENTER_ID, center_type AS CENTER_TYPE, district_code AS DISTRICT,
  'S' AS LOC_TYPE, CASE WHEN closed_date IS NULL THEN 'O' ELSE 'C' END AS OPEN_CLOSED, state AS STATE
FROM {{catalog}}._gen.stores
-- web and marketplace order centres (digital channels; no shelf inventory)
UNION ALL SELECT '0901', 'W', NULL, 'D', 'O', NULL
UNION ALL SELECT '0902', 'W', NULL, 'D', 'O', NULL;

-- ---------- customers ----------
CREATE OR REPLACE TABLE {{catalog}}._gen.customers AS
WITH c AS (SELECT id FROM range(490000) AS t(id)),
h AS (SELECT id,
  pmod(xxhash64(id, 'sg'), 1000000) / 1000000.0 AS u_sg,
  pmod(xxhash64(id, 'fd'), 1000000) / 1000000.0 AS u_fd,
  pmod(xxhash64(id, 'lp'), 1000000) / 1000000.0 AS u_lp,
  pmod(xxhash64(id, 'lt'), 1000000) / 1000000.0 AS u_lt,
  pmod(xxhash64(id, 'hs'), 1000000) / 1000000.0 AS u_hs,
  pmod(xxhash64(id, 'wb'), 1000000) / 1000000.0 AS u_wb
  FROM c)
SELECT
  cast(80000000000 + id * 7919 AS STRING) AS loyalty_number,
  CASE WHEN u_sg < 0.12 THEN 'achiever' WHEN u_sg < 0.50 THEN 'regular' ELSE 'occasional' END AS segment,
  CASE WHEN u_sg < 0.12 THEN 13.0 WHEN u_sg < 0.50 THEN 6.5 ELSE 2.2 END AS visits_per_year,
  -- acquisition: spread 2019-01 .. 2026-11 with a January bump
  -- ids >= 450000: customers acquired from New Year 2026 onward, mostly online (January-heavy)
  CASE WHEN id >= 450000 THEN date_add('2026-01-01', cast(power(u_fd, 1.8) * 320 AS INT))
       WHEN u_fd < 0.08 THEN make_date(2019 + cast(u_fd / 0.08 * 8 AS INT), 1, 1 + cast(u_fd * 1000 % 28 AS INT))
       ELSE date_add('2019-01-01', cast((u_fd - 0.08) / 0.92 * 2880 AS INT)) END AS first_date,
  -- share of this customer's visits that happen online
  CASE WHEN id >= 450000 THEN 0.45 + 0.4 * u_wb ELSE 0.6 * power(u_wb, 2.2) END AS web_affinity,
  u_lp < 0.38 AS will_lapse,
  u_lt AS lapse_point,
  cast(u_hs * 600 AS INT) AS home_store_idx
FROM h;

CREATE OR REPLACE TABLE {{catalog}}._gen.customers2 AS
SELECT c.loyalty_number, c.segment, c.visits_per_year, c.first_date, c.web_affinity,
  CASE WHEN c.will_lapse THEN date_add(c.first_date, cast(60 + c.lapse_point * 1500 AS INT)) END AS lapse_date,
  s.center_id AS home_store
FROM {{catalog}}._gen.customers c
JOIN (SELECT center_id, row_number() OVER (ORDER BY center_id) - 1 AS idx FROM {{catalog}}._gen.stores) s ON s.idx = c.home_store_idx;

-- ---------- transactions ----------
-- known-customer visits, seasonality + yearly level applied by acceptance sampling
CREATE OR REPLACE TABLE {{catalog}}._gen.txn AS
WITH win AS (
  SELECT *, greatest(first_date, DATE'2021-04-01') AS s_date,
    least(coalesce(lapse_date, DATE'2026-11-22'), DATE'2026-11-22') AS e_date
  FROM {{catalog}}._gen.customers2
), w2 AS (
  SELECT *, datediff(e_date, s_date) AS days FROM win WHERE e_date > s_date
), cand AS (
  SELECT loyalty_number, segment, home_store, web_affinity, s_date, days, k
  FROM w2 LATERAL VIEW explode(sequence(1, greatest(1, cast(round(visits_per_year * days / 365.0 * 1.35) AS INT)))) e AS k
), d AS (
  SELECT *, date_add(s_date, cast(pmod(xxhash64(loyalty_number, k, 'd'), 1000000) / 1000000.0 * days AS INT)) AS business_date,
    pmod(xxhash64(loyalty_number, k, 'a'), 1000000) / 1000000.0 AS u_acc,
    pmod(xxhash64(loyalty_number, k, 's'), 1000000) / 1000000.0 AS u_store,
    pmod(xxhash64(loyalty_number, k, 'ch'), 1000000) / 1000000.0 AS u_ch
  FROM cand
), ch AS (
  SELECT *,
    -- online share grows each year; marketplace is small and growing
    CASE WHEN u_ch < web_affinity * (0.75 + 0.1 * (year(business_date) - 2021)) THEN 'web'
         WHEN u_ch > 1 - (0.02 + 0.007 * (year(business_date) - 2021)) THEN 'marketplace'
         ELSE 'store' END AS channel
  FROM d
)
SELECT loyalty_number AS customer_id, segment, business_date, channel,
  CASE WHEN channel = 'web' THEN '0901' WHEN channel = 'marketplace' THEN '0902'
       WHEN u_store < 0.82 THEN home_store ELSE lpad(cast(100 + cast(u_store * 1000 % 600 AS INT) * 11 AS STRING), 4, '0') END AS store_id,
  xxhash64(loyalty_number, k) AS txn_key
FROM ch
WHERE u_acc < (element_at(array(1.08,1.11,1.01,0.98,0.97,0.95,0.95,0.97,0.96,0.97,1.00,1.05), month(business_date))
             * element_at(array(1.00,1.04,1.02,0.98,0.96,0.97), year(business_date) - 2020)) / 1.35;

-- anonymous transactions per open store-day
CREATE OR REPLACE TABLE {{catalog}}._gen.txn_anon AS
WITH days AS (SELECT explode(sequence(DATE'2021-04-01', DATE'2026-11-22')) AS business_date),
sd AS (
  SELECT s.center_id, d.business_date, s.size_factor
  FROM {{catalog}}._gen.stores s CROSS JOIN days d
  WHERE s.closed_date IS NULL OR d.business_date < s.closed_date
)
SELECT '0' AS customer_id, 'anonymous' AS segment, business_date, 'store' AS channel, center_id AS store_id, xxhash64(center_id, business_date, k) AS txn_key
FROM sd LATERAL VIEW explode(sequence(1, greatest(1, cast(round(size_factor * 1.6
   * element_at(array(1.08,1.11,1.01,0.98,0.97,0.95,0.95,0.97,0.96,0.97,1.00,1.05), month(business_date))
   * (0.5 + pmod(xxhash64(center_id, business_date), 1000) / 1000.0)) AS INT)))) e AS k;

-- line items
CREATE OR REPLACE TABLE {{catalog}}.silver.sales_line AS
WITH all_txn AS (
  SELECT * FROM {{catalog}}._gen.txn UNION ALL SELECT * FROM {{catalog}}._gen.txn_anon
), lines AS (
  SELECT t.*, ln,
    pmod(xxhash64(txn_key, ln, 'p'), 10000) AS bucket,
    pmod(xxhash64(txn_key, ln, 'q'), 1000) / 1000.0 AS u_q,
    pmod(xxhash64(txn_key, ln, 'r'), 10000) / 10000.0 AS u_r,
    pmod(xxhash64(txn_key, ln, 'x'), 1000) / 1000.0 AS u_x
  FROM all_txn t
  LATERAL VIEW explode(sequence(1, CASE
      WHEN pmod(txn_key, 100) < 52 THEN 1 WHEN pmod(txn_key, 100) < 80 THEN 2
      WHEN pmod(txn_key, 100) < 94 THEN 3 ELSE 4 END + CASE WHEN segment = 'achiever' THEN 1 ELSE 0 END)) e AS ln
), priced AS (
  SELECT l.*, p.product_id, p.list_price, p.margin,
    CASE WHEN u_q < 0.88 THEN 1 WHEN u_q < 0.98 THEN 2 ELSE 3 END AS qty,
    CASE WHEN channel = 'web' AND business_date BETWEEN DATE'2026-10-01' AND DATE'2026-10-31'
           THEN CASE WHEN u_x < 0.40 THEN 0.0 WHEN u_x < 0.75 THEN 0.20 ELSE 0.40 END
         WHEN channel = 'web' THEN CASE WHEN u_x < 0.62 THEN 0.0 WHEN u_x < 0.88 THEN 0.20 ELSE 0.40 END
         ELSE CASE WHEN u_x < 0.68 THEN 0.0 WHEN u_x < 0.90 THEN 0.20 ELSE 0.40 END END AS disc,
    u_r < CASE WHEN channel = 'marketplace' AND business_date >= DATE'2026-10-01' THEN 0.065
               WHEN channel = 'marketplace' THEN 0.04 WHEN channel = 'web' THEN 0.025 ELSE 0.015 END AS is_return
  FROM lines l
  JOIN {{catalog}}._gen.product_buckets b ON b.yr = year(l.business_date) AND b.bucket = l.bucket
  JOIN {{catalog}}._gen.products p ON p.product_id = b.product_id
)
SELECT
  concat('1', lpad(cast(pmod(txn_key, 97) AS STRING), 2, '0'), lpad(cast(pmod(abs(txn_key) DIV 97, 10000) AS STRING), 4, '0'),
         store_id, lpad(cast(pmod(abs(txn_key) DIV 970000, 1000) AS STRING), 3, '0'), date_format(business_date, 'MMddyyyy')) AS transaction_id,
  ln AS line_number,
  product_id,
  cast(CASE WHEN is_return THEN -qty ELSE qty END AS DECIMAL(18,4)) AS quantity,
  cast(round(list_price * qty * (1 - disc), 2) * CASE WHEN is_return THEN -1 ELSE 1 END AS DECIMAL(18,2)) AS extended_selling_price,
  cast(round(list_price * qty * (1 - margin) * (1 + 0.012 * (year(business_date) - 2022)), 2) * CASE WHEN is_return THEN -1 ELSE 1 END AS DECIMAL(18,2)) AS extended_item_cost,
  cast(round(list_price * qty, 2) * CASE WHEN is_return THEN -1 ELSE 1 END AS DECIMAL(18,2)) AS extended_list_price,
  CASE WHEN is_return THEN 'R' ELSE 'S' END AS transaction_type,
  CASE channel WHEN 'web' THEN 'website' WHEN 'marketplace' THEN 'marketplace' ELSE 'pos' END AS source_channel,
  customer_id,
  pmod(txn_key, 50) = 0 AS is_subscription,
  business_date,
  'mirror-batch-1' AS _batch_id
FROM priced p;

-- stockout pairs for the "missed sales" story: steady sellers that go silent for the last 21 days
CREATE OR REPLACE TABLE {{catalog}}._gen.stockout_pairs AS
WITH steady AS (
  SELECT substr(transaction_id, 8, 4) AS store_id, product_id, count(DISTINCT business_date) AS sell_days
  FROM {{catalog}}.silver.sales_line
  WHERE business_date BETWEEN DATE'2026-08-01' AND DATE'2026-10-31' AND transaction_type = 'S'
  GROUP BY 1, 2
)
SELECT store_id, product_id, sell_days FROM steady
WHERE sell_days >= 12 AND store_id NOT IN ('0901', '0902') AND pmod(xxhash64(store_id, product_id, 'so'), 100) < 6;

MERGE INTO {{catalog}}.silver.sales_line t
USING {{catalog}}._gen.stockout_pairs so
ON substr(t.transaction_id, 8, 4) = so.store_id AND t.product_id = so.product_id AND t.business_date > DATE'2026-11-01'
WHEN MATCHED THEN DELETE;

-- ---------- inventory snapshot ----------
CREATE OR REPLACE TABLE {{catalog}}.silver.inventory_position_store AS
WITH v AS (
  SELECT substr(transaction_id, 8, 4) AS centre_id, product_id, sum(quantity) / 13.0 AS weekly_units
  FROM {{catalog}}.silver.sales_line
  WHERE business_date >= DATE'2026-08-24' AND substr(transaction_id, 8, 4) NOT IN ('0901', '0902')
  GROUP BY 1, 2
)
SELECT v.product_id, v.centre_id,
  CASE WHEN so.store_id IS NOT NULL THEN 0
       ELSE cast(round(greatest(weekly_units, 0.4) * (4.5 + 6 * pmod(xxhash64(v.centre_id, v.product_id), 1000) / 1000.0)) AS INT) END AS on_hand_qty,
  CAST(NULL AS TIMESTAMP) AS as_of_timestamp
FROM v LEFT JOIN {{catalog}}._gen.stockout_pairs so ON so.store_id = v.centre_id AND so.product_id = v.product_id;

-- ---------- DC inventory lots: DC level only, no store-level expiry ----------
-- Lots come from the trailing 8 weeks of selling. On hand is weeks of cover (skewed short) at each DC.
-- Expiry dates fall 3 to 340 days after the snapshot. Lot numbers are 60% filled, expiry 80% filled.
CREATE OR REPLACE TABLE {{catalog}}.silver.inventory_lot AS
WITH pace AS (
  SELECT product_id, sum(quantity) / 8.0 AS wk_units
  FROM {{catalog}}.silver.sales_line
  WHERE transaction_type = 'S' AND business_date > DATE'2026-11-22' - INTERVAL 56 DAYS AND business_date <= DATE'2026-11-22'
  GROUP BY product_id
), dc AS (SELECT * FROM VALUES ('DC01', 0.40), ('DC02', 0.33), ('DC03', 0.27) AS t(dc_id, share)),
g AS (
  SELECT pa.product_id, dc.dc_id, dc.share, pa.wk_units, s.lot_seq,
    pmod(xxhash64(pa.product_id, dc.dc_id, s.lot_seq, 'inc'), 100) AS r_inc,
    pmod(xxhash64(pa.product_id, dc.dc_id, s.lot_seq, 'exp'), 1000000) / 1000000.0 AS u_exp,
    pmod(xxhash64(pa.product_id, dc.dc_id, s.lot_seq, 'oh'), 1000000) / 1000000.0 AS u_oh
  FROM pace pa CROSS JOIN dc CROSS JOIN (SELECT explode(array(1, 2)) AS lot_seq) s
  WHERE pa.wk_units > 0
)
SELECT DATE'2026-11-22' AS snapshot_date,
  dc_id,
  product_id,
  CASE WHEN pmod(xxhash64(product_id, dc_id, lot_seq, 'ln'), 100) < 60
       THEN concat('L', lpad(cast(pmod(xxhash64(product_id, dc_id, lot_seq, 'ln2'), 100000) AS STRING), 5, '0')) END AS lot_number,
  cast(greatest(1, round(wk_units * share * (0.5 + 14 * u_oh * u_oh))) AS INT) AS on_hand_units,
  CASE WHEN pmod(xxhash64(product_id, dc_id, lot_seq, 'ef'), 100) < 80
       THEN date_add(DATE'2026-11-22', 3 + cast(floor(u_exp * 338) AS INT)) END AS expiry_date
FROM g
WHERE (lot_seq = 1 AND r_inc < 60) OR (lot_seq = 2 AND r_inc < 25);

-- ---------- loyalty ----------
CREATE OR REPLACE TABLE {{catalog}}.silver.loyalty_account AS
SELECT c.loyalty_number,
  cast(5000000 + row_number() OVER (ORDER BY c.loyalty_number) AS STRING) AS customer_id,
  CASE WHEN c.segment = 'achiever' THEN '400GNC' WHEN c.segment = 'regular' AND pmod(xxhash64(c.loyalty_number), 2) = 0 THEN '300GNC'
       WHEN c.segment = 'regular' THEN '200GNC' ELSE '100GNC' END AS tier,
  CASE WHEN c.lapse_date IS NULL THEN 'A' ELSE 'I' END AS status,
  c.first_date AS enroll_date
FROM {{catalog}}._gen.customers2 c
WHERE pmod(xxhash64(c.loyalty_number, 'enr'), 100) < 70;

SELECT 'sales_line' t, count(*) n, min(business_date) mn, max(business_date) mx FROM {{catalog}}.silver.sales_line
UNION ALL SELECT 'product_master', count(*), null, null FROM {{catalog}}.silver.product_master
UNION ALL SELECT 'inventory_position_store', count(*), null, null FROM {{catalog}}.silver.inventory_position_store
UNION ALL SELECT 'loyalty_account', count(*), null, null FROM {{catalog}}.silver.loyalty_account
UNION ALL SELECT 'stockout_pairs', count(*), null, null FROM {{catalog}}._gen.stockout_pairs;
