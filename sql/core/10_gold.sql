-- Gold layer for the exec demo. Identical in every environment; reads only the canonical src_* views
-- in {{catalog}}.{{schema}} and writes only to {{catalog}}.{{schema}}.

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.dim_store
COMMENT 'One row per store/centre. store_type from the store master (C=Company, F=Franchise). operator = franchise group or company district.' AS
SELECT s.*, o.operator_id, o.operator_name
FROM {{catalog}}.{{schema}}.src_store s
LEFT JOIN {{catalog}}.{{schema}}.src_store_operator o ON o.store_id = s.store_id;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.dim_product
COMMENT 'One row per product with readable division/category names, brand owner and need state.' AS
SELECT *,
  CASE
    WHEN category_name ILIKE '%glp%' OR category_name ILIKE '%satiety%' THEN 'GLP-1 companion'
    WHEN category_name ILIKE '%protein%' OR category_name ILIKE '%gainer%' OR division_name ILIKE '%protein%' THEN 'Protein'
    WHEN category_name ILIKE '%electrolyte%' OR category_name ILIKE '%beverage%' THEN 'Hydration'
    WHEN category_name ILIKE '%fib%' OR category_name ILIKE '%digest%' OR category_name ILIKE '%probiotic%' THEN 'Digestive & fibre'
    WHEN division_name ILIKE '%weight%' OR category_name ILIKE '%burner%' THEN 'Weight management'
    WHEN division_name ILIKE '%vitamin%' OR category_name ILIKE '%multi%' THEN 'Vitamins'
    WHEN division_name ILIKE '%perform%' OR category_name ILIKE '%creatine%' OR category_name ILIKE '%pre workout%' OR category_name ILIKE '%amino%' THEN 'Performance'
    ELSE 'Other wellness' END AS need_state
FROM {{catalog}}.{{schema}}.src_product;

-- daily sales at store x category x brand owner grain, store and product attributes denormalised for Genie
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.fact_sales_daily
COMMENT 'Net sales, cost, units, list-price sales, discounts and returns by day, channel, store, category, brand owner and weight-loss flag. Net sales = sum of extended selling price (returns negative). Gross (list) sales - discounts - returns = net sales.' AS
SELECT s.business_date, s.channel, s.store_id,
  st.operator_id, st.operator_name, st.store_type, st.region, st.district, st.state,
  p.division_name, p.category_name, p.need_state, p.brand_owner, p.is_weight_loss,
  sum(s.net_sales) AS net_sales,
  sum(s.item_cost) AS item_cost,
  sum(s.quantity) AS units,
  sum(CASE WHEN s.transaction_type = 'R' THEN -s.net_sales ELSE 0 END) AS return_sales,
  sum(CASE WHEN s.transaction_type = 'S' THEN s.net_sales ELSE 0 END) AS gross_sales,
  sum(CASE WHEN s.transaction_type = 'S' THEN coalesce(s.list_sales, s.net_sales) ELSE 0 END) AS list_sales,
  sum(CASE WHEN s.transaction_type = 'S' THEN coalesce(s.list_sales, s.net_sales) - s.net_sales ELSE 0 END) AS discount_amount,
  count(*) AS line_count
FROM {{catalog}}.{{schema}}.src_sales_line s
LEFT JOIN {{catalog}}.{{schema}}.dim_store st ON st.store_id = s.store_id
LEFT JOIN {{catalog}}.{{schema}}.dim_product p ON p.product_id = s.product_id
GROUP BY ALL;

-- daily transactions per store (basket and identified share need transaction grain)
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.fact_store_traffic_daily
COMMENT 'Transactions, identified (loyalty-linked) transactions and net sales per store per day.' AS
WITH t AS (
  SELECT business_date, store_id, transaction_id, max(is_identified) AS is_identified, sum(net_sales) AS net_sales, sum(quantity) AS units
  FROM {{catalog}}.{{schema}}.src_sales_line
  WHERE transaction_type = 'S'
  GROUP BY ALL
)
SELECT t.business_date, t.store_id, st.operator_id, st.operator_name, st.store_type, st.region, st.district, st.state,
  count(*) AS transactions,
  count_if(t.is_identified) AS identified_transactions,
  sum(t.net_sales) AS net_sales,
  sum(t.units) AS units
FROM t LEFT JOIN {{catalog}}.{{schema}}.dim_store st ON st.store_id = t.store_id
GROUP BY ALL;

-- missed sales: steady sellers that went silent in the last 21 days of data and show zero on hand
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.fact_missed_sales
COMMENT 'Store x product pairs that sold on 12+ days in the prior 90 days, sold nothing in the last 21 days of data, and have zero on hand. est_missed_sales = prior daily sales x 21.' AS
WITH bounds AS (SELECT max(business_date) AS as_of FROM {{catalog}}.{{schema}}.src_sales_line),
prior AS (
  SELECT s.store_id, s.product_id, count(DISTINCT s.business_date) AS sell_days, sum(s.net_sales) / 90.0 AS daily_sales
  FROM {{catalog}}.{{schema}}.src_sales_line s, bounds b
  WHERE s.business_date BETWEEN date_sub(b.as_of, 111) AND date_sub(b.as_of, 22) AND s.transaction_type = 'S'
  GROUP BY ALL
),
recent AS (
  SELECT DISTINCT s.store_id, s.product_id
  FROM {{catalog}}.{{schema}}.src_sales_line s, bounds b
  WHERE s.business_date > date_sub(b.as_of, 21)
)
SELECT b.as_of, p.store_id, st.store_type, st.region, st.district, st.state,
  p.product_id, d.category_name, d.brand_name, d.brand_owner,
  p.sell_days, round(p.daily_sales, 2) AS prior_daily_sales,
  round(p.daily_sales * 21, 2) AS est_missed_sales,
  i.on_hand_qty
FROM prior p
CROSS JOIN bounds b
LEFT ANTI JOIN recent r ON r.store_id = p.store_id AND r.product_id = p.product_id
JOIN {{catalog}}.{{schema}}.src_inventory i ON i.store_id = p.store_id AND i.product_id = p.product_id AND i.on_hand_qty <= 0
LEFT JOIN {{catalog}}.{{schema}}.dim_store st ON st.store_id = p.store_id
LEFT JOIN {{catalog}}.{{schema}}.dim_product d ON d.product_id = p.product_id
WHERE p.sell_days >= 12;

SELECT 'fact_sales_daily' t, count(*) n, round(sum(net_sales)/1e6, 1) net_sales_m FROM {{catalog}}.{{schema}}.fact_sales_daily
UNION ALL SELECT 'fact_store_traffic_daily', count(*), round(sum(net_sales)/1e6, 1) FROM {{catalog}}.{{schema}}.fact_store_traffic_daily
UNION ALL SELECT 'fact_missed_sales', count(*), round(sum(est_missed_sales)/1e3, 1) FROM {{catalog}}.{{schema}}.fact_missed_sales;
