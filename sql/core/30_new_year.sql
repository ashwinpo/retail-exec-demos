-- "Win the New Year": seasonality by need state, store readiness, owned-brand opportunity.
-- as_of = last date in the sales data. Season = the 10 weeks from 1 Jan; baseline = the 8 weeks before Thanksgiving week.

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.ny_need_state_lift
COMMENT 'Average New Year lift per need state: weekly net sales and units in the 10 weeks from 1 Jan vs the prior Oct-Nov baseline weeks, across past seasons.' AS
WITH wk AS (
  SELECT need_state, date_trunc('WEEK', business_date) AS wk, sum(net_sales) AS net_sales, sum(units) AS units
  FROM {{catalog}}.{{schema}}.fact_sales_daily GROUP BY ALL
), tagged AS (
  SELECT *,
    CASE WHEN month(wk) IN (1, 2) OR (month(wk) = 3 AND day(wk) <= 7) THEN year(wk)
         WHEN month(wk) IN (10, 11) AND day(wk) <= 20 OR month(wk) = 10 THEN year(wk) + 1 END AS season,
    CASE WHEN month(wk) IN (1, 2, 3) THEN 'season' ELSE 'baseline' END AS part
  FROM wk
), per AS (
  SELECT need_state, season,
    avg(CASE WHEN part = 'season' THEN units END) AS season_units,
    avg(CASE WHEN part = 'baseline' THEN units END) AS base_units,
    avg(CASE WHEN part = 'season' THEN net_sales END) AS season_sales,
    avg(CASE WHEN part = 'baseline' THEN net_sales END) AS base_sales
  FROM tagged WHERE season IS NOT NULL GROUP BY ALL
)
SELECT need_state,
  round(avg(season_units / base_units), 3) AS unit_lift,
  round(avg(season_sales / base_sales), 3) AS sales_lift,
  count(*) AS seasons_measured
FROM per WHERE base_units > 0 AND season_units > 0 GROUP BY need_state;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.ny_store_readiness
COMMENT 'Per store and need state: expected New Year weekly units (recent baseline x historical lift), units on hand today, weeks of cover, and a readiness status (At risk < 3 weeks, Watch 3-5, Ready > 5).' AS
WITH asof AS (SELECT max(business_date) AS as_of FROM {{catalog}}.{{schema}}.src_sales_line),
base AS (
  SELECT f.store_id, f.need_state, sum(f.units) / 8.0 AS base_weekly_units, sum(f.net_sales) / 8.0 AS base_weekly_sales
  FROM {{catalog}}.{{schema}}.fact_sales_daily f, asof a
  WHERE f.business_date > date_sub(a.as_of, 56) AND f.store_type IN ('Company', 'Franchise')
  GROUP BY ALL
), inv AS (
  SELECT i.store_id, p.need_state, sum(greatest(i.on_hand_qty, 0)) AS on_hand_units
  FROM {{catalog}}.{{schema}}.src_inventory i JOIN {{catalog}}.{{schema}}.dim_product p ON p.product_id = i.product_id
  GROUP BY ALL
)
SELECT a.as_of, b.store_id, s.operator_id, s.operator_name, s.store_type, s.region, s.district, s.state,
  b.need_state,
  round(b.base_weekly_units * coalesce(l.unit_lift, 1), 1) AS expected_ny_weekly_units,
  round(b.base_weekly_sales * coalesce(l.sales_lift, 1), 2) AS expected_ny_weekly_sales,
  coalesce(i.on_hand_units, 0) AS on_hand_units,
  round(coalesce(i.on_hand_units, 0) / nullif(b.base_weekly_units * coalesce(l.unit_lift, 1), 0), 1) AS weeks_of_cover,
  CASE WHEN coalesce(i.on_hand_units, 0) / nullif(b.base_weekly_units * coalesce(l.unit_lift, 1), 0) < 3 THEN 'At risk'
       WHEN coalesce(i.on_hand_units, 0) / nullif(b.base_weekly_units * coalesce(l.unit_lift, 1), 0) < 5 THEN 'Watch'
       ELSE 'Ready' END AS readiness
FROM base b CROSS JOIN asof a
LEFT JOIN inv i ON i.store_id = b.store_id AND i.need_state = b.need_state
LEFT JOIN {{catalog}}.{{schema}}.ny_need_state_lift l ON l.need_state = b.need_state
LEFT JOIN {{catalog}}.{{schema}}.dim_store s ON s.store_id = b.store_id
WHERE b.base_weekly_units >= 1;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.ny_owned_brand_opportunity
COMMENT 'Per category, trailing 12 months: owned-brand share, gross margin for GNC-owned vs third-party, and the margin gained per 3 points of share moved to owned brands.' AS
WITH asof AS (SELECT max(business_date) AS as_of FROM {{catalog}}.{{schema}}.fact_sales_daily),
c AS (
  SELECT f.division_name, f.category_name, f.need_state,
    sum(f.net_sales) AS net_sales,
    sum(CASE WHEN f.brand_owner = 'GNC-owned' THEN f.net_sales END) AS owned_sales,
    (sum(CASE WHEN f.brand_owner = 'GNC-owned' THEN f.net_sales - f.item_cost END)) / nullif(sum(CASE WHEN f.brand_owner = 'GNC-owned' THEN f.net_sales END), 0) AS gm_owned,
    (sum(CASE WHEN f.brand_owner <> 'GNC-owned' THEN f.net_sales - f.item_cost END)) / nullif(sum(CASE WHEN f.brand_owner <> 'GNC-owned' THEN f.net_sales END), 0) AS gm_third_party
  FROM {{catalog}}.{{schema}}.fact_sales_daily f, asof a
  WHERE f.business_date > date_sub(a.as_of, 365)
  GROUP BY ALL
)
SELECT division_name, category_name, need_state, net_sales,
  round(owned_sales / net_sales, 3) AS owned_share,
  round(gm_owned, 3) AS gm_owned, round(gm_third_party, 3) AS gm_third_party,
  round(net_sales * 0.03 * (gm_owned - gm_third_party), 0) AS margin_per_3pts
FROM c WHERE net_sales > 0;

-- operator morning brief: one row per operator x store, last 7 days vs same 7 days last year
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.brief_store_week
COMMENT 'Morning brief per store: last 7 days net sales vs the same 7 days a year ago, transactions, basket, identified share, New Year readiness counts and missed-sales flags.' AS
WITH asof AS (SELECT max(business_date) AS as_of FROM {{catalog}}.{{schema}}.fact_store_traffic_daily),
t AS (
  SELECT f.store_id,
    sum(CASE WHEN f.business_date > date_sub(a.as_of, 7) THEN f.net_sales END) AS sales_7d,
    sum(CASE WHEN f.business_date > date_sub(a.as_of, 371) AND f.business_date <= date_sub(a.as_of, 364) THEN f.net_sales END) AS sales_7d_ly,
    sum(CASE WHEN f.business_date > date_sub(a.as_of, 7) THEN f.transactions END) AS txns_7d,
    sum(CASE WHEN f.business_date > date_sub(a.as_of, 7) THEN f.identified_transactions END) AS ident_7d
  FROM {{catalog}}.{{schema}}.fact_store_traffic_daily f, asof a GROUP BY ALL
), r AS (
  SELECT store_id, count_if(readiness = 'At risk') AS need_states_at_risk, count_if(readiness = 'Watch') AS need_states_watch
  FROM {{catalog}}.{{schema}}.ny_store_readiness GROUP BY ALL
), m AS (
  SELECT store_id, count(*) AS missed_skus, sum(est_missed_sales) AS est_missed_sales
  FROM {{catalog}}.{{schema}}.fact_missed_sales GROUP BY ALL
)
SELECT a.as_of, s.store_id, s.operator_id, s.operator_name, s.store_type, s.region, s.district, s.state,
  round(t.sales_7d, 2) AS sales_7d, round(t.sales_7d_ly, 2) AS sales_7d_ly,
  round(t.sales_7d / nullif(t.sales_7d_ly, 0) - 1, 3) AS sales_vs_ly,
  t.txns_7d, round(t.sales_7d / nullif(t.txns_7d, 0), 2) AS basket_7d,
  round(t.ident_7d / nullif(t.txns_7d, 0), 3) AS identified_share_7d,
  coalesce(r.need_states_at_risk, 0) AS need_states_at_risk, coalesce(r.need_states_watch, 0) AS need_states_watch,
  coalesce(m.missed_skus, 0) AS missed_skus, round(coalesce(m.est_missed_sales, 0), 2) AS est_missed_sales
FROM {{catalog}}.{{schema}}.dim_store s
CROSS JOIN asof a
JOIN t ON t.store_id = s.store_id
LEFT JOIN r ON r.store_id = s.store_id
LEFT JOIN m ON m.store_id = s.store_id
WHERE s.is_open AND s.store_type IN ('Company', 'Franchise');

SELECT * FROM {{catalog}}.{{schema}}.ny_need_state_lift ORDER BY unit_lift DESC;
SELECT readiness, count(*) n FROM {{catalog}}.{{schema}}.ny_store_readiness GROUP BY 1;
SELECT category_name, owned_share, gm_owned, gm_third_party, margin_per_3pts FROM {{catalog}}.{{schema}}.ny_owned_brand_opportunity ORDER BY net_sales DESC LIMIT 6;
SELECT operator_name, count(*) stores, round(avg(sales_vs_ly),3) vs_ly, sum(need_states_at_risk) at_risk, sum(missed_skus) missed FROM {{catalog}}.{{schema}}.brief_store_week GROUP BY 1 ORDER BY 2 DESC LIMIT 5;
