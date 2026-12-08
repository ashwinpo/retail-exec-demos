-- MIRROR ONLY. Synthetic price, list-price history and deal tables shaped like customer dev, plus the five src_price_*
-- adapter views that sql/core/70_workbench_price.sql reads. Never run in customer dev: there Genie Code writes the
-- src_price_* views over the real tables (docs/V2_CONTRACT.md).
-- Bad rows are deliberate, so the core rules and assertions are exercised the way dev data will exercise them:
--   about 12% zero-price lines (non-merchandise SKUs and buy-one-get-one free units), wholesale-store lines,
--   price outliers at 100x, negative-price sale lines, 1 CT single cans (no per-count basis), products with a $0 list
--   price and mid-year list changes, killed and TEST events, never-ending store events, an event that ends before it
--   starts, deal items missing from the product master, and GNC-brand items on deal.
-- Run after sql/adapters/mirror.sql, 60_workbench.sql and 65_workbench_app.sql (needs v_asof and wb_product).
-- Then run scripts/comment_synthetic.py, which marks every column of every synthetic_* table as SYNTHETIC.
-- Writes only {{schema}}.

-- ============ 1. products that exist only for price tests ============
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.synthetic_product_extra
COMMENT 'SYNTHETIC. Non-merchandise SKUs and 1 CT single cans, used only by the price rules.' AS
SELECT * FROM VALUES
  ('NM-RWD-01', 'myGNC Rewards Membership', 'GNC', 'Non-merchandise', true, NULL, NULL, 'non-merchandise: rewards membership sold at $0'),
  ('NM-EML-01', 'Email Opt-in Gift', 'GNC', 'Non-merchandise', true, NULL, NULL, 'non-merchandise: email opt-in giveaway'),
  ('NM-BOX-01', 'Box Insert Sample', 'GNC', 'Non-merchandise', true, NULL, NULL, 'non-merchandise: box insert'),
  ('CAN-001', 'Vital Peak Energy Drink Blue Razz 16 fl oz Can', 'Vital Peak', 'Beverages & Electrolytes', false, '1', 'CT', '1 CT single can: no per-count basis'),
  ('CAN-002', 'Northfield Sparkling Electrolyte Water 12 fl oz Can', 'Northfield', 'Beverages & Electrolytes', false, '1', 'CT', '1 CT single can: no per-count basis'),
  ('CAN-003', 'GNC Beyond Raw Energy Drink Single Can', 'GNC Beyond Raw', 'Beverages & Electrolytes', true, '1', 'CT', '1 CT single can: no per-count basis')
AS t(product_id, product_name, brand_name, category_name, is_owned, size_qty, size_unit, synthetic_reason);

-- ============ 2. extra sale lines ============
-- Built from the last 52 weeks of sale lines with a stable hash, so a rerun gives the same rows.
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.synthetic_price_line_extra
COMMENT 'SYNTHETIC. Extra sale lines that the paid-lines rule must drop or handle: zero price, wholesale, outliers, negative price, 1 CT cans. Column synthetic_reason says which.' AS
WITH base AS (
  SELECT s.business_date, s.store_id, s.product_id, s.quantity, s.net_sales, s.item_cost, s.transaction_type,
    abs(hash(s.transaction_id, s.line_number)) % 1000 AS h, p.category_name
  FROM {{catalog}}.{{schema}}.src_sales_line s
  JOIN {{catalog}}.{{schema}}.src_product p ON p.product_id = s.product_id
  CROSS JOIN {{catalog}}.{{schema}}.v_asof a
  WHERE s.transaction_type = 'S' AND s.quantity > 0 AND s.business_date > a.asof - 364 AND s.business_date <= a.asof
),
lic AS (SELECT min(store_id) AS store_id FROM {{catalog}}.{{schema}}.src_store WHERE store_type = 'Licensed')
SELECT business_date, store_id,
  CASE WHEN h < 30 THEN 'NM-RWD-01' WHEN h < 42 THEN 'NM-EML-01' ELSE 'NM-BOX-01' END AS product_id,
  CAST(1 AS DECIMAL(18,4)) AS quantity, CAST(0 AS DECIMAL(18,2)) AS net_sales, CAST(0 AS DECIMAL(18,2)) AS item_cost,
  'S' AS transaction_type, 'zero price: non-merchandise SKU' AS synthetic_reason
FROM base WHERE h < 54
UNION ALL
SELECT business_date, store_id, product_id, quantity, CAST(0 AS DECIMAL(18,2)), item_cost, 'S', 'zero price: buy one get one free unit'
FROM base WHERE h >= 54 AND h < 120
UNION ALL
SELECT b.business_date, lic.store_id, b.product_id, b.quantity, CAST(b.net_sales * 0.55 AS DECIMAL(18,2)), b.item_cost, 'S', 'wholesale or licensed store'
FROM base b CROSS JOIN lic WHERE b.h >= 120 AND b.h < 130
UNION ALL
SELECT business_date, store_id, product_id, quantity, CAST(net_sales * 100 AS DECIMAL(18,2)), item_cost, 'S', 'price outlier at 100x'
FROM base WHERE h = 130
UNION ALL
SELECT business_date, store_id, product_id, quantity, CAST(-net_sales AS DECIMAL(18,2)), item_cost, 'S', 'negative price on a sale line'
FROM base WHERE h IN (131, 132)
UNION ALL
SELECT business_date, store_id,
  CASE WHEN h < 145 THEN 'CAN-001' WHEN h < 155 THEN 'CAN-002' ELSE 'CAN-003' END,
  CAST(1 + h % 2 AS DECIMAL(18,4)),
  CAST((1 + h % 2) * CASE WHEN h < 145 THEN 2.99 WHEN h < 155 THEN 1.99 ELSE 2.79 END AS DECIMAL(18,2)),
  CAST((1 + h % 2) * 1.10 AS DECIMAL(18,2)), 'S', '1 CT single can'
FROM base WHERE category_name = 'Beverages & Electrolytes' AND h >= 133 AND h < 160;

-- ============ 3. list-price history ============
-- One current row per product from the median list price on its sale lines. About 3% of products change list price
-- mid-year (two rows), about 1% have a $0 list price (as some GNC brands do in dev).
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.synthetic_list_price
COMMENT 'SYNTHETIC. List-price history shaped like price_corp: one row per price, end_date NULL on the current row.' AS
WITH med AS (
  SELECT s.product_id, round(percentile_approx(s.list_sales / s.quantity, 0.5), 2) AS lp
  FROM {{catalog}}.{{schema}}.src_sales_line s CROSS JOIN {{catalog}}.{{schema}}.v_asof a
  WHERE s.transaction_type = 'S' AND s.quantity > 0 AND s.list_sales > 0 AND s.business_date > a.asof - 730
  GROUP BY s.product_id
  UNION ALL
  SELECT product_id, CASE product_id WHEN 'CAN-001' THEN 3.29 WHEN 'CAN-002' THEN 2.19 WHEN 'CAN-003' THEN 2.99 ELSE 0 END
  FROM {{catalog}}.{{schema}}.synthetic_product_extra
),
m AS (SELECT med.*, abs(hash(product_id, 'list')) % 100 AS h FROM med),
a AS (SELECT asof FROM {{catalog}}.{{schema}}.v_asof)
SELECT product_id, CAST(CASE WHEN h = 0 THEN 0 ELSE lp END AS DECIMAL(18,2)) AS list_price_usd,
  CASE WHEN h IN (1, 2, 3) THEN a.asof - 179 ELSE DATE'2019-01-01' END AS start_date,
  CAST(NULL AS DATE) AS end_date,
  CASE WHEN h = 0 THEN 'list price $0' WHEN h IN (1, 2, 3) THEN 'list price raised mid-year' ELSE 'current list price' END AS synthetic_reason
FROM m CROSS JOIN a
UNION ALL
SELECT product_id, CAST(round(lp * 0.95, 2) AS DECIMAL(18,2)), DATE'2019-01-01', a.asof - 180, 'list price before the mid-year change'
FROM m CROSS JOIN a WHERE h IN (1, 2, 3);

-- ============ 4. promotions ============
-- Per category, the top six other-brand products by units get one event each, in a fixed pattern. Per category also:
-- one never-ending store event, one GNC-brand deal, one deal on an item missing from the product master, and one event
-- that ends before it starts. Event ids are stable.
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.synthetic_price_event_seed
COMMENT 'SYNTHETIC. Seed for the synthetic promotion tables: one row per event with its product and deal terms.' AS
WITH cat AS (
  SELECT category_name, row_number() OVER (ORDER BY category_name) AS cn FROM (SELECT DISTINCT category_name FROM {{catalog}}.{{schema}}.wb_product)
),
tp AS (
  SELECT p.category_name, p.product_id, row_number() OVER (PARTITION BY p.category_name ORDER BY p.units52 DESC, p.product_id) AS rn
  FROM {{catalog}}.{{schema}}.wb_product p WHERE NOT p.is_owned
),
own AS (
  SELECT p.category_name, p.product_id, row_number() OVER (PARTITION BY p.category_name ORDER BY p.units52 DESC, p.product_id) AS rn
  FROM {{catalog}}.{{schema}}.wb_product p WHERE p.is_owned
),
pat AS (
  SELECT * FROM VALUES
    (1, 'C', '251', 'BOGO50', 1, 50.0, CAST(NULL AS DOUBLE), -20, 27, 'other brand, active chain-wide'),
    (2, 'S', '521', 'CPN 15%', 1, 15.0, NULL, -10, 39, 'other brand, active in 38 stores'),
    (3, 'C', '001', 'Sale Price', 1, 0.0, 0.85, -90, -60, 'other brand, ended'),
    (4, 'C', '372', '2 for', 2, 0.0, 0.80, -5, 35, 'other brand, active multi-buy'),
    (5, 'C', '253', 'KILLED BOGO', 1, 50.0, NULL, -3, 30, 'killed event: must be dropped'),
    (6, 'C', '522', 'TEST coupon', 1, 20.0, NULL, -3, 30, 'TEST event: must be dropped')
  AS t(rn, event_type, deal_code, title_word, buy_qty, discount, sale_factor, start_off, end_off, synthetic_reason)
)
SELECT 100000 + c.cn * 100 + tp.rn AS event_id, c.category_name, tp.product_id, p.event_type, p.deal_code,
  concat(p.title_word, ' ', c.category_name) AS title, p.buy_qty, p.discount, p.sale_factor, p.start_off, p.end_off, p.synthetic_reason
FROM tp JOIN cat c ON c.category_name = tp.category_name JOIN pat p ON p.rn = tp.rn
UNION ALL
SELECT 100000 + c.cn * 100 + 50, c.category_name, tp.product_id, 'S', '203', concat('For Store #', CAST(1000 + c.cn AS STRING)), 2, 50.0, NULL, -200, NULL,
  'store event that never ends'
FROM tp JOIN cat c ON c.category_name = tp.category_name WHERE tp.rn = 1
UNION ALL
SELECT 100000 + c.cn * 100 + 60, c.category_name, own.product_id, 'C', '521', concat('CPN GNC ', c.category_name), 1, 10.0, NULL, -7, 21,
  'GNC-brand deal: not an other-brand deal'
FROM own JOIN cat c ON c.category_name = own.category_name WHERE own.rn = 1
UNION ALL
SELECT 100000 + c.cn * 100 + 70, c.category_name, concat('MISSING-', CAST(c.cn AS STRING)), 'C', '251', concat('BOGO50 ', c.category_name, ' new item'), 1, 50.0, NULL, -10, 20,
  'deal item missing from the product master'
FROM cat c
UNION ALL
SELECT 100000 + c.cn * 100 + 80, c.category_name, tp.product_id, 'C', '521', concat('CPN ', c.category_name, ' bad dates'), 1, 25.0, NULL, 10, -10,
  'event ends before it starts'
FROM tp JOIN cat c ON c.category_name = tp.category_name WHERE tp.rn = 2;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.synthetic_price_event
COMMENT 'SYNTHETIC. Promotion events shaped like price_event. event_type C is chain-wide, S is store-specific.' AS
SELECT s.event_id, s.event_type, s.title,
  a.asof + s.start_off AS start_date,
  CASE WHEN s.end_off IS NULL THEN CAST(NULL AS DATE) ELSE a.asof + s.end_off END AS end_date,
  s.synthetic_reason
FROM {{catalog}}.{{schema}}.synthetic_price_event_seed s CROSS JOIN {{catalog}}.{{schema}}.v_asof a;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.synthetic_price_deal
COMMENT 'SYNTHETIC. One deal rule per event, shaped like price_deal. sale_price_usd is used only by code 001 and 372.' AS
SELECT s.event_id, s.event_id * 10 + 1 AS deal_id, s.deal_code, s.buy_qty, s.discount,
  CAST(CASE WHEN s.sale_factor IS NULL THEN NULL ELSE round(coalesce(l.list_price_usd, 10) * s.sale_factor * s.buy_qty, 2) END AS DECIMAL(18,2)) AS sale_price_usd
FROM {{catalog}}.{{schema}}.synthetic_price_event_seed s
LEFT JOIN (SELECT product_id, max(list_price_usd) AS list_price_usd FROM {{catalog}}.{{schema}}.synthetic_list_price WHERE end_date IS NULL GROUP BY product_id) l
  ON l.product_id = s.product_id;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.synthetic_price_deal_item
COMMENT 'SYNTHETIC. Products in each deal, shaped like price_deal_item (ITEM_NBR is product_id). Includes ids missing from the product master.' AS
SELECT event_id * 10 + 1 AS deal_id, product_id FROM {{catalog}}.{{schema}}.synthetic_price_event_seed;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.synthetic_price_event_center
COMMENT 'SYNTHETIC. Stores for store-specific events, shaped like price_event_center. One deleted row per event.' AS
WITH st AS (SELECT store_id, row_number() OVER (ORDER BY store_id) AS rn FROM {{catalog}}.{{schema}}.src_store WHERE store_type = 'Company')
SELECT e.event_id, st.store_id, false AS is_deleted
FROM {{catalog}}.{{schema}}.synthetic_price_event_seed e JOIN st
  ON st.rn <= CASE WHEN e.deal_code = '521' AND e.event_type = 'S' THEN 38 ELSE 1 END
WHERE e.event_type = 'S'
UNION ALL
SELECT e.event_id, st.store_id, true
FROM {{catalog}}.{{schema}}.synthetic_price_event_seed e JOIN st ON st.rn = 200
WHERE e.event_type = 'S';

-- ============ 5. adapter views read by sql/core/70_workbench_price.sql ============
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.src_price_line AS
SELECT business_date, store_id, product_id, quantity, net_sales, item_cost, transaction_type FROM {{catalog}}.{{schema}}.src_sales_line
UNION ALL
SELECT business_date, store_id, product_id, quantity, net_sales, item_cost, transaction_type FROM {{catalog}}.{{schema}}.synthetic_price_line_extra;

-- SYNTHETIC adjustment: GNC Satiety & GLP-1 Companions powders get a serving count (about 30 g a serving), so the lead
-- demo category has a priced comparison. Beverages & Electrolytes stays thin on purpose (the thin-cell ugly case).
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.src_price_product AS
SELECT product_id, category_name, coalesce(is_gnc_private_label, false) AS is_owned,
  CASE WHEN category_name = 'Satiety & GLP-1 Companions' AND coalesce(is_gnc_private_label, false) AND size_unit = 'LB'
    THEN CAST(greatest(1, round(try_cast(size_qty AS DOUBLE) * 453.592 / 30)) AS STRING) ELSE size_qty END AS size_qty,
  CASE WHEN category_name = 'Satiety & GLP-1 Companions' AND coalesce(is_gnc_private_label, false) AND size_unit = 'LB'
    THEN 'SV' ELSE size_unit END AS size_unit,
  product_name, brand_name
FROM {{catalog}}.{{schema}}.src_product
UNION ALL
SELECT product_id, category_name, is_owned, size_qty, size_unit, product_name, brand_name FROM {{catalog}}.{{schema}}.synthetic_product_extra;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.src_list_price AS
SELECT product_id, list_price_usd, start_date, end_date FROM {{catalog}}.{{schema}}.synthetic_list_price;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.src_price_event AS
SELECT event_id, event_type, title, start_date, end_date FROM {{catalog}}.{{schema}}.synthetic_price_event;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.src_price_deal AS
SELECT event_id, deal_id, deal_code, buy_qty, discount, sale_price_usd FROM {{catalog}}.{{schema}}.synthetic_price_deal;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.src_price_deal_item AS
SELECT deal_id, product_id FROM {{catalog}}.{{schema}}.synthetic_price_deal_item;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.src_price_event_center AS
SELECT event_id, store_id, is_deleted FROM {{catalog}}.{{schema}}.synthetic_price_event_center;

-- Non-merchandise list: the core file creates the table; the mirror fills it with the synthetic ids.
CREATE TABLE IF NOT EXISTS {{catalog}}.{{schema}}.wb_nonmerch_product (product_id STRING, reason STRING)
COMMENT 'Products that are not merchandise (rewards membership, opt-in gifts, inserts, donations). Excluded from every price figure.';
MERGE INTO {{catalog}}.{{schema}}.wb_nonmerch_product t
USING (SELECT product_id, synthetic_reason AS reason FROM {{catalog}}.{{schema}}.synthetic_product_extra WHERE product_id LIKE 'NM-%') s
ON t.product_id = s.product_id
WHEN NOT MATCHED THEN INSERT (product_id, reason) VALUES (s.product_id, s.reason);
