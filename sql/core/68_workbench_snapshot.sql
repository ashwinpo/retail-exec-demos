-- Snapshot the eight app views into tables, so the app reads small precomputed tables instead of recomputing the
-- whole view stack (sales aggregates, pairs, lots, KPIs) on every page load.
-- Run after 65_workbench_app.sql and 66_pair_reasons.sql, and again whenever either is re-run or the source data
-- refreshes. Takes about a minute. The app reads only the *_snap tables (apps/workbench-appkit/config/queries).
-- Parameterised with {{catalog}}.{{schema}}.
-- Gate: run 69_workbench_assertions.sql first. The first statement fails the build (and nothing below runs) when any
-- block-severity assertion returns rows. SELECT * FROM wb_assertion_summary shows which and why.

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_build_gate AS
SELECT current_timestamp() AS checked_at,
  assert_true((SELECT count(*) FROM {{catalog}}.{{schema}}.wb_assertions WHERE severity = 'block') = 0,
    'Workbench assertions failed: SELECT * FROM wb_assertion_summary') AS ok,
  (SELECT count(*) FROM {{catalog}}.{{schema}}.wb_assertions WHERE severity = 'warn') AS warnings;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_kpi_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_kpi;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_category_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_category;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_swaps_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_swaps;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_opportunity_products_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_opportunity_products;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_opportunities_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_opportunities;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_opportunity_candidates_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_opportunity_candidates;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_lots_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_lots;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_cancel_mix_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_cancel_mix;

-- v2 (option B): price, deals, lot plan, value, ranking and briefs from 70_workbench_price.sql.
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_category_price_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_category_price;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_pair_price_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_pair_price;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_gap_deals_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_gap_deals;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_deal_dropped_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_deal_dropped;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_lot_plan_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_lot_plan;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_value_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_value;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_category_rank_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_category_rank;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_pair_price_named_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_pair_price_named;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_brief_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_brief;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_assertion_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_assertion_summary;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_threshold_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_threshold CROSS JOIN (SELECT capture_rate, transit_days, min_coverage_pct, min_units FROM {{catalog}}.{{schema}}.wb_price_cfg);
