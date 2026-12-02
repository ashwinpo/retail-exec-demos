-- Snapshot the eight app views into tables, so the app reads small precomputed tables instead of recomputing the
-- whole view stack (sales aggregates, pairs, lots, KPIs) on every page load.
-- Run after 65_workbench_app.sql and 66_pair_reasons.sql, and again whenever either is re-run or the source data
-- refreshes. Takes about a minute. The app reads only the *_snap tables (apps/workbench-appkit/config/queries).
-- Parameterised with {{catalog}}.{{schema}}.

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_kpi_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_kpi;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_category_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_category;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_swaps_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_swaps;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_opportunity_products_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_opportunity_products;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_opportunities_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_opportunities;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_opportunity_candidates_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_opportunity_candidates;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_lots_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_lots;
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.wb_cancel_mix_snap AS SELECT * FROM {{catalog}}.{{schema}}.wb_cancel_mix;
