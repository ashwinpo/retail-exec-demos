-- Semantics layer for Genie, the AI/BI dashboard and SQL users.
--   1. New Year readiness and owned-brand metric views (YAML 1.1: comments and display names).
--   2. Business glossary table (term, definition, owner, certified, where it lives, example question).
--   3. Table and column comments, UC tags (subject_area, business_owner, certified, refresh).
-- Re-applied on every build, because CREATE OR REPLACE drops comments and tags.
-- Tag key is subject_area, not domain: this workspace has a tag policy on domain with no allowed values.

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.mv_new_year_readiness
WITH METRICS
LANGUAGE YAML
COMMENT 'New Year readiness per store x need state. Readiness: At risk under 3 weeks of cover, Watch 3-5, Ready over 5. Snapshot at the data as-of date.'
AS $$
version: 1.1
comment: New Year readiness per store x need state. Readiness is At risk (under 3 weeks of cover), Watch (3 to 5 weeks) or Ready (over 5 weeks), where cover = units on hand / expected New Year weekly units. Snapshot at the data as-of date, not a forecast. Expected sales are a relative index. Owner Growth.
source: {{catalog}}.{{schema}}.ny_store_readiness
dimensions:
  - name: Need State
    expr: need_state
    comment: Need state the product serves (GLP-1 companion, Protein, Digestive & fibre, and so on).
  - name: Readiness
    expr: readiness
    comment: At risk (under 3 weeks of cover), Watch (3 to 5 weeks), Ready (over 5 weeks).
  - name: Region
    expr: region
    comment: Region code R01 to R12.
  - name: Store Type
    expr: store_type
    comment: Company or Franchise.
  - name: Operator
    expr: operator_name
    comment: Franchise group for franchise stores, company district group for company stores.
  - name: Operator ID
    expr: operator_id
    comment: Operator key, same grouping as Operator.
  - name: District
    expr: district
    comment: District code.
  - name: State
    expr: state
    comment: US state of the store.
  - name: Store
    expr: store_id
    comment: Store (centre) number.
measures:
  - name: Store Need Pairs
    expr: COUNT(1)
    comment: Store x need-state combinations in the filter. A store counts once per need state.
  - name: Stores
    expr: COUNT(DISTINCT store_id)
    comment: Distinct stores in the filter.
  - name: Pairs At Risk
    expr: COUNT(1) FILTER (WHERE readiness = 'At risk')
    comment: Store x need-state pairs rated At risk.
    display_name: Pairs at risk
  - name: Share At Risk
    expr: COUNT(1) FILTER (WHERE readiness = 'At risk') / NULLIF(COUNT(1), 0)
    comment: Share of store x need-state pairs rated At risk (under 3 weeks of cover). Use this as the share of stores at risk for a single need state.
    display_name: Share of stores at risk
  - name: Avg Weeks Of Cover
    expr: AVG(weeks_of_cover)
    comment: Average of store x need-state weeks of cover. Each pair counts equally.
    display_name: Avg weeks of cover
  - name: Weeks Of Cover
    expr: SUM(on_hand_units) / NULLIF(SUM(expected_ny_weekly_units), 0)
    comment: Weighted weeks of cover. Units on hand over expected New Year weekly units, for the filter.
    display_name: Weeks of cover (weighted)
  - name: On Hand Units
    expr: SUM(on_hand_units)
    comment: Units on hand, negatives floored at zero.
  - name: Expected NY Weekly Units
    expr: SUM(expected_ny_weekly_units)
    comment: Expected weekly units in the New Year season.
  - name: Expected NY Weekly Sales
    expr: SUM(expected_ny_weekly_sales)
    comment: Expected weekly net sales in the New Year season. Relative index for ranking stores, regions and need states; not a forecast.
    display_name: Expected New Year weekly sales
$$;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.mv_owned_brand
WITH METRICS
LANGUAGE YAML
COMMENT 'GNC-owned (private label) share, gross margin for owned vs third-party, and margin per 3 points of share moved to owned brands.'
AS $$
version: 1.1
comment: GNC-owned (private label) share and margin. GNC-owned share = owned net sales / net sales. Owned margin gap = owned gross margin % minus third-party gross margin %. Margin per 3 pts = gross margin dollars gained if 3 points of net sales move from third-party to owned at the same margins, within the slice. Directional. Owner Merchandising.
source: {{catalog}}.{{schema}}.fact_sales_daily
dimensions:
  - name: Date
    expr: business_date
    comment: Calendar date of sale.
  - name: Year
    expr: YEAR(business_date)
    comment: Calendar year.
  - name: Month
    expr: DATE_TRUNC('MONTH', business_date)
    comment: Calendar month.
  - name: Division
    expr: division_name
    comment: Merchandise division.
  - name: Category
    expr: category_name
    comment: Merchandise category.
  - name: Need State
    expr: need_state
    comment: Need state the product serves.
  - name: Brand Owner
    expr: brand_owner
    comment: GNC-owned (private label) or Third-party.
  - name: Region
    expr: region
    comment: Region code R01 to R12.
  - name: Store Type
    expr: store_type
    comment: Company or Franchise.
  - name: Weight Loss Product
    expr: is_weight_loss
    comment: True for weight-management products.
measures:
  - name: Net Sales
    expr: SUM(net_sales)
    comment: Net sales after discounts, returns netted. Excludes tax.
    display_name: Net sales
  - name: Units
    expr: SUM(units)
    comment: Units sold, net of returns.
  - name: GNC Owned Brand Share
    expr: SUM(CASE WHEN brand_owner = 'GNC-owned' THEN net_sales END) / NULLIF(SUM(net_sales), 0)
    comment: GNC-owned net sales divided by total net sales. Same definition as mv_sales.
    display_name: GNC-owned brand share
  - name: Gross Margin Pct
    expr: (SUM(net_sales) - SUM(item_cost)) / NULLIF(SUM(net_sales), 0)
    comment: All products. Net sales less item cost, divided by net sales.
    display_name: Gross margin %
  - name: GNC Owned Gross Margin Pct
    expr: SUM(CASE WHEN brand_owner = 'GNC-owned' THEN net_sales - item_cost END) / NULLIF(SUM(CASE WHEN brand_owner = 'GNC-owned' THEN net_sales END), 0)
    comment: Gross margin % on GNC-owned products.
    display_name: GNC-owned gross margin %
  - name: Third Party Gross Margin Pct
    expr: SUM(CASE WHEN brand_owner <> 'GNC-owned' THEN net_sales - item_cost END) / NULLIF(SUM(CASE WHEN brand_owner <> 'GNC-owned' THEN net_sales END), 0)
    comment: Gross margin % on third-party products.
    display_name: Third-party gross margin %
  - name: Owned Margin Gap Pts
    expr: (SUM(CASE WHEN brand_owner = 'GNC-owned' THEN net_sales - item_cost END) / NULLIF(SUM(CASE WHEN brand_owner = 'GNC-owned' THEN net_sales END), 0) - SUM(CASE WHEN brand_owner <> 'GNC-owned' THEN net_sales - item_cost END) / NULLIF(SUM(CASE WHEN brand_owner <> 'GNC-owned' THEN net_sales END), 0)) * 100
    comment: GNC-owned gross margin % minus third-party gross margin %, in percentage points. Positive means owned products earn more margin per dollar.
    display_name: Owned margin gap (pts)
  - name: Margin Gained Per 3 Pts Owned Share
    expr: SUM(net_sales) * 0.03 * (SUM(CASE WHEN brand_owner = 'GNC-owned' THEN net_sales - item_cost END) / NULLIF(SUM(CASE WHEN brand_owner = 'GNC-owned' THEN net_sales END), 0) - SUM(CASE WHEN brand_owner <> 'GNC-owned' THEN net_sales - item_cost END) / NULLIF(SUM(CASE WHEN brand_owner <> 'GNC-owned' THEN net_sales END), 0))
    comment: Gross margin dollars gained if 3 points of net sales moved from third-party to GNC-owned at the same margins, within the slice. Directional, not a forecast.
    display_name: Margin gained per 3 pts owned share
$$;

-- UC tags on metric views (same keys as tables)
ALTER VIEW {{catalog}}.{{schema}}.mv_sales SET TAGS ('subject_area' = 'sales', 'business_owner' = 'Finance', 'certified' = 'true', 'refresh' = 'daily');
ALTER VIEW {{catalog}}.{{schema}}.mv_store_traffic SET TAGS ('subject_area' = 'traffic', 'business_owner' = 'Store Operations', 'certified' = 'true', 'refresh' = 'daily');
ALTER VIEW {{catalog}}.{{schema}}.mv_new_year_readiness SET TAGS ('subject_area' = 'new_year', 'business_owner' = 'Growth', 'certified' = 'true', 'refresh' = 'daily');
ALTER VIEW {{catalog}}.{{schema}}.mv_owned_brand SET TAGS ('subject_area' = 'merchandise', 'business_owner' = 'Merchandising', 'certified' = 'true', 'refresh' = 'daily');

COMMENT ON VIEW {{catalog}}.{{schema}}.mv_sales IS 'GNC store sales metrics. Net sales = extended selling price after discounts, returns netted. Owner Finance.';
COMMENT ON VIEW {{catalog}}.{{schema}}.mv_store_traffic IS 'GNC store traffic metrics: transactions, average basket and loyalty-identified share. Owner Store Operations.';
COMMENT ON VIEW {{catalog}}.{{schema}}.mv_new_year_readiness IS 'New Year readiness per store x need state. At risk under 3 weeks of cover, Watch 3-5, Ready over 5. Owner Growth.';
COMMENT ON VIEW {{catalog}}.{{schema}}.mv_owned_brand IS 'GNC-owned share and margin vs third-party, and margin per 3 points of share moved. Owner Merchandising.';

-- Business glossary
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.business_glossary
COMMENT 'Business glossary for the New Year demo: term definitions, owner, certification, where each term lives and an example question. Genie and the dashboard use these definitions.'
TBLPROPERTIES (delta.enableChangeDataFeed = true)
AS SELECT * FROM VALUES
  ('Net Sales', 'Extended selling price after discounts, with returns netted off (returns negative). Excludes tax. Source: POS sales lines.', 'Finance', true, 'mv_sales', 'measure: Net Sales', 'How did net sales in region R03 this year compare with last year?'),
  ('Gross Margin %', 'Net sales less item cost, divided by net sales.', 'Finance', true, 'mv_sales', 'measure: Gross Margin Pct', 'What was gross margin % by category last quarter?'),
  ('GNC-Owned Brand Share', 'GNC-owned (private label) net sales divided by total net sales. Same definition in mv_sales and mv_owned_brand.', 'Merchandising', true, 'mv_owned_brand', 'measure: GNC Owned Brand Share', 'What share of protein sales is GNC-owned, and how has it moved over the last 4 weeks?'),
  ('Owned Margin Gap', 'GNC-owned gross margin % minus third-party gross margin %, in percentage points. Positive means owned products earn more margin per dollar.', 'Merchandising', true, 'mv_owned_brand', 'measure: Owned Margin Gap Pts', 'In which categories is the owned-brand margin advantage largest?'),
  ('Margin per 3 Pts Owned Share', 'Gross margin dollars gained if 3 points of net sales moved from third-party to GNC-owned at the same margins, within the slice selected. Directional, not a forecast.', 'Merchandising', true, 'mv_owned_brand', 'measure: Margin Gained Per 3 Pts Owned Share', 'Where would moving 3 points of share to owned brands add the most margin?'),
  ('Need State', 'Grouping of products by the health goal they serve. Values: GLP-1 companion, Protein, Performance, Weight management, Vitamins, Digestive & fibre, Hydration, Other wellness.', 'Merchandising', true, 'mv_sales, mv_new_year_readiness', 'dimension: Need State', 'Which need states pace ahead of last year?'),
  ('GLP-1 Companion', 'Need state for products that support users of GLP-1 medication: satiety and GLP-1 companion products (category Satiety & GLP-1 Companions).', 'Merchandising', true, 'mv_sales', 'dimension: Need State = GLP-1 companion', 'How are GLP-1 companion sales pacing against last year, and in which regions is cover thin?'),
  ('New Year Season', 'Weeks starting 1 January to about 7 March (about 10 weeks). Baseline weeks are October to mid-November before the season. Used for New Year lift.', 'Growth', true, 'ny_need_state_lift', 'table: season definition', 'What is the typical New Year season lift for each need state?'),
  ('New Year Lift', 'Average ratio of weekly units (or sales) in the New Year season to the baseline weeks, across past seasons. 1.78 means 78% above baseline.', 'Growth', true, 'ny_need_state_lift', 'table column: unit_lift, sales_lift', 'Which need state has the strongest New Year lift?'),
  ('Readiness (At risk / Watch / Ready)', 'Per store and need state: At risk = under 3 weeks of cover, Watch = 3 to 5 weeks, Ready = over 5 weeks. Snapshot at the data as-of date.', 'Growth', true, 'mv_new_year_readiness', 'dimension: Readiness; measure: Share At Risk', 'What share of stores are at risk for GLP-1 companions, by region?'),
  ('Weeks of Cover', 'Units on hand divided by expected New Year weekly units. Weighted measure = sum of on-hand over sum of expected units. Average measure = average of store x need-state ratios.', 'Store Operations', true, 'mv_new_year_readiness', 'measure: Weeks Of Cover, Avg Weeks Of Cover', 'Which districts have the least cover for fibre?'),
  ('Expected New Year Weekly Sales', 'Last 8 weeks average weekly net sales x need-state sales lift. Use as a relative index between stores, regions or need states. Not a forecast.', 'Growth', true, 'mv_new_year_readiness', 'measure: Expected NY Weekly Sales', 'Which regions have the largest expected New Year sales base for protein?'),
  ('Identified Share', 'Share of sale transactions linked to a loyalty account.', 'Growth', true, 'mv_store_traffic', 'measure: Identified Share', 'Which store types have the highest loyalty-identified share?'),
  ('Average Basket', 'Net sales divided by sale transactions.', 'Store Operations', true, 'mv_store_traffic', 'measure: Average Basket', 'How does average basket differ between company and franchise stores?'),
  ('Operator', 'Franchise group for a franchise store. For a company store, the company district group. Use for franchise and district views, not for legal entity names.', 'Franchise Operations', true, 'mv_sales, mv_store_traffic, mv_new_year_readiness', 'dimension: Operator', 'Which operators have the most stores at risk for the New Year season?'),
  ('Store Type', 'Company (operated by GNC) or Franchise (operated by a franchisee).', 'Store Operations', true, 'mv_sales, mv_store_traffic, mv_new_year_readiness', 'dimension: Store Type', 'How do company and franchise stores compare on sales pace?'),
  ('Comparable Store', 'A store with net sales in both the period and the same period a year earlier. Not yet a certified measure. brief_store_week has the 7-day version per store (sales_vs_ly). Confirm the definition before quoting a comparable-store number.', 'Finance', false, 'brief_store_week', 'table column: sales_vs_ly (interim)', 'Which stores are down against last year this week?'),
  ('Missed Sales', 'Store x SKU pairs that sold steadily in the prior 90 days, sold nothing in the last 21 days, and show zero on hand. Estimated missed sales = prior daily sales x 21. Estimate, directional.', 'Store Operations', true, 'fact_missed_sales', 'table column: est_missed_sales', 'Which stores have the most estimated missed sales right now?'),
  ('Pace vs Last Year', 'Net sales in the 4 weeks ending in a week vs the same 4 weeks a year earlier. Latest-week alerts use this.', 'Growth', true, 'ny_weekly_signal', 'table column: pace_vs_ly', 'Which need states are pacing ahead of last year over the last 4 weeks?')
AS t(term, definition, business_owner, certified, metric_view, measure_or_dimension, example_question);


ALTER TABLE {{catalog}}.{{schema}}.business_glossary SET TAGS ('subject_area' = 'governance', 'business_owner' = 'Growth', 'certified' = 'true', 'refresh' = 'daily');

-- Table and column comments, tags
COMMENT ON TABLE {{catalog}}.{{schema}}.dim_store IS 'One row per store. Store type from the store master (Company or Franchise). Operator = franchise group or company district group.';
ALTER TABLE {{catalog}}.{{schema}}.dim_store SET TAGS ('subject_area' = 'stores', 'business_owner' = 'Store Operations', 'certified' = 'true', 'refresh' = 'daily');
ALTER TABLE {{catalog}}.{{schema}}.dim_store ALTER COLUMN `store_id` COMMENT 'Store (centre) number, four digits, zero-padded.';
ALTER TABLE {{catalog}}.{{schema}}.dim_store ALTER COLUMN `store_type` COMMENT 'Company or Franchise, from the store master.';
ALTER TABLE {{catalog}}.{{schema}}.dim_store ALTER COLUMN `region` COMMENT 'Region code R01 to R12.';
ALTER TABLE {{catalog}}.{{schema}}.dim_store ALTER COLUMN `district` COMMENT 'District code, for example D12.';
ALTER TABLE {{catalog}}.{{schema}}.dim_store ALTER COLUMN `state` COMMENT 'US state of the store.';
ALTER TABLE {{catalog}}.{{schema}}.dim_store ALTER COLUMN `is_open` COMMENT 'True when the store is open for trading.';
ALTER TABLE {{catalog}}.{{schema}}.dim_store ALTER COLUMN `operator_id` COMMENT 'Operator key. Franchise stores: franchise group. Company stores: company district group.';
ALTER TABLE {{catalog}}.{{schema}}.dim_store ALTER COLUMN `operator_name` COMMENT 'Operator name for the operator key above.';

COMMENT ON TABLE {{catalog}}.{{schema}}.dim_product IS 'One row per product (SKU) with readable division and category names, brand owner and need state.';
ALTER TABLE {{catalog}}.{{schema}}.dim_product SET TAGS ('subject_area' = 'merchandise', 'business_owner' = 'Merchandising', 'certified' = 'true', 'refresh' = 'daily');
ALTER TABLE {{catalog}}.{{schema}}.dim_product ALTER COLUMN `product_id` COMMENT 'Product (SKU) identifier.';
ALTER TABLE {{catalog}}.{{schema}}.dim_product ALTER COLUMN `division_name` COMMENT 'Merchandise division, top of the product hierarchy.';
ALTER TABLE {{catalog}}.{{schema}}.dim_product ALTER COLUMN `category_name` COMMENT 'Merchandise category, one level below division.';
ALTER TABLE {{catalog}}.{{schema}}.dim_product ALTER COLUMN `brand_name` COMMENT 'Brand printed on the product.';
ALTER TABLE {{catalog}}.{{schema}}.dim_product ALTER COLUMN `brand_owner` COMMENT 'GNC-owned (private label) or Third-party.';
ALTER TABLE {{catalog}}.{{schema}}.dim_product ALTER COLUMN `is_weight_loss` COMMENT 'True for weight-management products.';
ALTER TABLE {{catalog}}.{{schema}}.dim_product ALTER COLUMN `need_state` COMMENT 'Need state: the health goal the product serves, derived from category and division names. Values: GLP-1 companion, Protein, Performance, Weight management, Vitamins, Digestive & fibre, Hydration, Other wellness.';

COMMENT ON TABLE {{catalog}}.{{schema}}.fact_sales_daily IS 'Net sales, cost, units and returns by day, store, category, brand owner and weight-loss flag. Net sales = sum of extended selling price, returns negative.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily SET TAGS ('subject_area' = 'sales', 'business_owner' = 'Finance', 'certified' = 'true', 'refresh' = 'daily');
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `business_date` COMMENT 'Calendar date of sale.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `store_id` COMMENT 'Store (centre) number.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `operator_id` COMMENT 'Operator key (see dim_store).';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `operator_name` COMMENT 'Operator name (see dim_store).';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `store_type` COMMENT 'Company or Franchise.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `region` COMMENT 'Region code R01 to R12.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `district` COMMENT 'District code.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `state` COMMENT 'US state of the store.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `division_name` COMMENT 'Merchandise division.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `category_name` COMMENT 'Merchandise category.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `need_state` COMMENT 'Need state (see dim_product).';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `brand_owner` COMMENT 'GNC-owned or Third-party.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `is_weight_loss` COMMENT 'True for weight-management products.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `net_sales` COMMENT 'Extended selling price after discounts, returns netted. Excludes tax.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `item_cost` COMMENT 'Extended item cost for the same lines.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `units` COMMENT 'Units sold, net of returns.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `return_sales` COMMENT 'Value of returns as a positive number.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `gross_sales` COMMENT 'Sale lines only, before returns.';
ALTER TABLE {{catalog}}.{{schema}}.fact_sales_daily ALTER COLUMN `line_count` COMMENT 'Number of POS lines in the group.';

COMMENT ON TABLE {{catalog}}.{{schema}}.fact_store_traffic_daily IS 'Sale transactions, loyalty-identified transactions and net sales per store per day. Returns are excluded from transaction counts.';
ALTER TABLE {{catalog}}.{{schema}}.fact_store_traffic_daily SET TAGS ('subject_area' = 'traffic', 'business_owner' = 'Store Operations', 'certified' = 'true', 'refresh' = 'daily');
ALTER TABLE {{catalog}}.{{schema}}.fact_store_traffic_daily ALTER COLUMN `business_date` COMMENT 'Calendar date.';
ALTER TABLE {{catalog}}.{{schema}}.fact_store_traffic_daily ALTER COLUMN `store_id` COMMENT 'Store (centre) number.';
ALTER TABLE {{catalog}}.{{schema}}.fact_store_traffic_daily ALTER COLUMN `operator_id` COMMENT 'Operator key (see dim_store).';
ALTER TABLE {{catalog}}.{{schema}}.fact_store_traffic_daily ALTER COLUMN `operator_name` COMMENT 'Operator name (see dim_store).';
ALTER TABLE {{catalog}}.{{schema}}.fact_store_traffic_daily ALTER COLUMN `store_type` COMMENT 'Company or Franchise.';
ALTER TABLE {{catalog}}.{{schema}}.fact_store_traffic_daily ALTER COLUMN `region` COMMENT 'Region code R01 to R12.';
ALTER TABLE {{catalog}}.{{schema}}.fact_store_traffic_daily ALTER COLUMN `district` COMMENT 'District code.';
ALTER TABLE {{catalog}}.{{schema}}.fact_store_traffic_daily ALTER COLUMN `state` COMMENT 'US state of the store.';
ALTER TABLE {{catalog}}.{{schema}}.fact_store_traffic_daily ALTER COLUMN `transactions` COMMENT 'Sale transactions in the store-day.';
ALTER TABLE {{catalog}}.{{schema}}.fact_store_traffic_daily ALTER COLUMN `identified_transactions` COMMENT 'Sale transactions linked to a loyalty account.';
ALTER TABLE {{catalog}}.{{schema}}.fact_store_traffic_daily ALTER COLUMN `net_sales` COMMENT 'Net sales in the store-day.';
ALTER TABLE {{catalog}}.{{schema}}.fact_store_traffic_daily ALTER COLUMN `units` COMMENT 'Units on sale transactions.';

COMMENT ON TABLE {{catalog}}.{{schema}}.fact_missed_sales IS 'Store x SKU pairs that sold on 12+ days in the prior 90 days, sold nothing in the last 21 days of data, and show zero on hand. Estimate, directional.';
ALTER TABLE {{catalog}}.{{schema}}.fact_missed_sales SET TAGS ('subject_area' = 'inventory', 'business_owner' = 'Store Operations', 'certified' = 'true', 'refresh' = 'daily');
ALTER TABLE {{catalog}}.{{schema}}.fact_missed_sales ALTER COLUMN `as_of` COMMENT 'Data as-of date.';
ALTER TABLE {{catalog}}.{{schema}}.fact_missed_sales ALTER COLUMN `store_id` COMMENT 'Store (centre) number.';
ALTER TABLE {{catalog}}.{{schema}}.fact_missed_sales ALTER COLUMN `store_type` COMMENT 'Company or Franchise.';
ALTER TABLE {{catalog}}.{{schema}}.fact_missed_sales ALTER COLUMN `region` COMMENT 'Region code.';
ALTER TABLE {{catalog}}.{{schema}}.fact_missed_sales ALTER COLUMN `district` COMMENT 'District code.';
ALTER TABLE {{catalog}}.{{schema}}.fact_missed_sales ALTER COLUMN `state` COMMENT 'US state of the store.';
ALTER TABLE {{catalog}}.{{schema}}.fact_missed_sales ALTER COLUMN `product_id` COMMENT 'Product (SKU) identifier.';
ALTER TABLE {{catalog}}.{{schema}}.fact_missed_sales ALTER COLUMN `category_name` COMMENT 'Merchandise category.';
ALTER TABLE {{catalog}}.{{schema}}.fact_missed_sales ALTER COLUMN `brand_name` COMMENT 'Brand printed on the product.';
ALTER TABLE {{catalog}}.{{schema}}.fact_missed_sales ALTER COLUMN `brand_owner` COMMENT 'GNC-owned or Third-party.';
ALTER TABLE {{catalog}}.{{schema}}.fact_missed_sales ALTER COLUMN `sell_days` COMMENT 'Days with a sale in the 90-day window that ends 22 days before as_of.';
ALTER TABLE {{catalog}}.{{schema}}.fact_missed_sales ALTER COLUMN `prior_daily_sales` COMMENT 'Average daily net sales in that window.';
ALTER TABLE {{catalog}}.{{schema}}.fact_missed_sales ALTER COLUMN `est_missed_sales` COMMENT 'Prior daily sales x 21 days. Estimate, directional, not a forecast.';
ALTER TABLE {{catalog}}.{{schema}}.fact_missed_sales ALTER COLUMN `on_hand_qty` COMMENT 'Units on hand at the inventory snapshot (zero for these rows).';

COMMENT ON TABLE {{catalog}}.{{schema}}.ny_need_state_lift IS 'Average New Year lift per need state. Weekly units and net sales in the New Year season (weeks from 1 Jan to early March) vs the baseline weeks (October to mid-November), averaged across past seasons.';
ALTER TABLE {{catalog}}.{{schema}}.ny_need_state_lift SET TAGS ('subject_area' = 'new_year', 'business_owner' = 'Growth', 'certified' = 'true', 'refresh' = 'daily');
ALTER TABLE {{catalog}}.{{schema}}.ny_need_state_lift ALTER COLUMN `need_state` COMMENT 'Need state.';
ALTER TABLE {{catalog}}.{{schema}}.ny_need_state_lift ALTER COLUMN `unit_lift` COMMENT 'Average ratio of weekly units in the season to the baseline. 1.78 means 78% above baseline.';
ALTER TABLE {{catalog}}.{{schema}}.ny_need_state_lift ALTER COLUMN `sales_lift` COMMENT 'Average ratio of weekly net sales in the season to the baseline.';
ALTER TABLE {{catalog}}.{{schema}}.ny_need_state_lift ALTER COLUMN `seasons_measured` COMMENT 'Number of past seasons in the average.';

COMMENT ON TABLE {{catalog}}.{{schema}}.ny_store_readiness IS 'Per store and need state: expected New Year weekly units and sales (last 8 weeks average x need-state lift), units on hand as of the data date, weeks of cover and readiness status. Snapshot, not a forecast.';
ALTER TABLE {{catalog}}.{{schema}}.ny_store_readiness SET TAGS ('subject_area' = 'new_year', 'business_owner' = 'Growth', 'certified' = 'true', 'refresh' = 'daily');
ALTER TABLE {{catalog}}.{{schema}}.ny_store_readiness ALTER COLUMN `as_of` COMMENT 'Data as-of date for this snapshot.';
ALTER TABLE {{catalog}}.{{schema}}.ny_store_readiness ALTER COLUMN `store_id` COMMENT 'Store (centre) number.';
ALTER TABLE {{catalog}}.{{schema}}.ny_store_readiness ALTER COLUMN `operator_id` COMMENT 'Operator key (see dim_store).';
ALTER TABLE {{catalog}}.{{schema}}.ny_store_readiness ALTER COLUMN `operator_name` COMMENT 'Operator name (see dim_store).';
ALTER TABLE {{catalog}}.{{schema}}.ny_store_readiness ALTER COLUMN `store_type` COMMENT 'Company or Franchise.';
ALTER TABLE {{catalog}}.{{schema}}.ny_store_readiness ALTER COLUMN `region` COMMENT 'Region code R01 to R12.';
ALTER TABLE {{catalog}}.{{schema}}.ny_store_readiness ALTER COLUMN `district` COMMENT 'District code.';
ALTER TABLE {{catalog}}.{{schema}}.ny_store_readiness ALTER COLUMN `state` COMMENT 'US state of the store.';
ALTER TABLE {{catalog}}.{{schema}}.ny_store_readiness ALTER COLUMN `need_state` COMMENT 'Need state.';
ALTER TABLE {{catalog}}.{{schema}}.ny_store_readiness ALTER COLUMN `expected_ny_weekly_units` COMMENT 'Expected weekly units in the New Year season: last 8 weeks average x need-state unit lift.';
ALTER TABLE {{catalog}}.{{schema}}.ny_store_readiness ALTER COLUMN `expected_ny_weekly_sales` COMMENT 'Expected weekly net sales in the New Year season: last 8 weeks average x need-state sales lift. Directional.';
ALTER TABLE {{catalog}}.{{schema}}.ny_store_readiness ALTER COLUMN `on_hand_units` COMMENT 'Units on hand for the store and need state today, negatives floored at zero.';
ALTER TABLE {{catalog}}.{{schema}}.ny_store_readiness ALTER COLUMN `weeks_of_cover` COMMENT 'On-hand units divided by expected New Year weekly units.';
ALTER TABLE {{catalog}}.{{schema}}.ny_store_readiness ALTER COLUMN `readiness` COMMENT 'At risk (under 3 weeks of cover), Watch (3 to 5 weeks), Ready (over 5 weeks).';

COMMENT ON TABLE {{catalog}}.{{schema}}.ny_owned_brand_opportunity IS 'Per category and need state, trailing 12 months: net sales, GNC-owned share, gross margin for GNC-owned vs third-party, and gross margin gained per 3 points of share moved to owned brands.';
ALTER TABLE {{catalog}}.{{schema}}.ny_owned_brand_opportunity SET TAGS ('subject_area' = 'merchandise', 'business_owner' = 'Merchandising', 'certified' = 'true', 'refresh' = 'daily');
ALTER TABLE {{catalog}}.{{schema}}.ny_owned_brand_opportunity ALTER COLUMN `division_name` COMMENT 'Merchandise division.';
ALTER TABLE {{catalog}}.{{schema}}.ny_owned_brand_opportunity ALTER COLUMN `category_name` COMMENT 'Merchandise category.';
ALTER TABLE {{catalog}}.{{schema}}.ny_owned_brand_opportunity ALTER COLUMN `need_state` COMMENT 'Need state.';
ALTER TABLE {{catalog}}.{{schema}}.ny_owned_brand_opportunity ALTER COLUMN `net_sales` COMMENT 'Trailing 12 months net sales.';
ALTER TABLE {{catalog}}.{{schema}}.ny_owned_brand_opportunity ALTER COLUMN `owned_share` COMMENT 'GNC-owned net sales divided by net sales.';
ALTER TABLE {{catalog}}.{{schema}}.ny_owned_brand_opportunity ALTER COLUMN `gm_owned` COMMENT 'Gross margin % on GNC-owned products.';
ALTER TABLE {{catalog}}.{{schema}}.ny_owned_brand_opportunity ALTER COLUMN `gm_third_party` COMMENT 'Gross margin % on third-party products.';
ALTER TABLE {{catalog}}.{{schema}}.ny_owned_brand_opportunity ALTER COLUMN `margin_per_3pts` COMMENT 'Gross margin dollars gained if 3 points of net sales moved from third-party to GNC-owned at the same margins. Directional.';

COMMENT ON TABLE {{catalog}}.{{schema}}.brief_store_week IS 'Morning brief per store: last 7 days net sales vs the same 7 days a year ago, transactions, basket, identified share, New Year readiness counts and missed-sales flags.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week SET TAGS ('subject_area' = 'stores', 'business_owner' = 'Store Operations', 'certified' = 'true', 'refresh' = 'daily');
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `as_of` COMMENT 'Data as-of date.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `store_id` COMMENT 'Store (centre) number.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `operator_id` COMMENT 'Operator key (see dim_store).';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `operator_name` COMMENT 'Operator name (see dim_store).';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `store_type` COMMENT 'Company or Franchise.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `region` COMMENT 'Region code R01 to R12.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `district` COMMENT 'District code.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `state` COMMENT 'US state of the store.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `sales_7d` COMMENT 'Net sales, last 7 days to as_of.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `sales_7d_ly` COMMENT 'Net sales, the same 7 days a year earlier.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `sales_vs_ly` COMMENT 'sales_7d divided by sales_7d_ly, minus one.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `txns_7d` COMMENT 'Sale transactions, last 7 days.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `basket_7d` COMMENT 'Net sales per transaction, last 7 days.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `identified_share_7d` COMMENT 'Share of transactions linked to a loyalty account, last 7 days.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `need_states_at_risk` COMMENT 'Number of need states at this store rated At risk.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `need_states_watch` COMMENT 'Number of need states at this store rated Watch.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `missed_skus` COMMENT 'Number of missed-sales SKUs at this store.';
ALTER TABLE {{catalog}}.{{schema}}.brief_store_week ALTER COLUMN `est_missed_sales` COMMENT 'Estimated missed net sales at this store (see fact_missed_sales).';

COMMENT ON TABLE {{catalog}}.{{schema}}.ny_weekly_signal IS 'Weekly New Year signal per week x need state x region, with need-state and region rollups and an exec rollup. Pace = 4 weeks vs the same 4 weeks last year. Readiness is filled for the latest complete week only. Alert flags fire on the latest week.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal SET TAGS ('subject_area' = 'new_year', 'business_owner' = 'Growth', 'certified' = 'true', 'refresh' = 'daily');
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `week_start` COMMENT 'Monday of the week. Each row''s windows end in this week.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `week_end` COMMENT 'Sunday of the week.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `as_of` COMMENT 'Data as-of date.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `is_latest` COMMENT 'True for the latest complete week.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `scope` COMMENT 'Exec, Region, Need state, or Need state x region.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `need_state` COMMENT 'Need state, or All need states for rollups.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `region` COMMENT 'Region, or All regions for rollups.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `net_sales_4w` COMMENT 'Net sales in the 4 weeks ending this week.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `net_sales_4w_ly` COMMENT 'Net sales in the same 4 weeks a year earlier.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `pace_vs_ly` COMMENT 'net_sales_4w divided by net_sales_4w_ly, minus one.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `owned_share_4w` COMMENT 'GNC-owned share of net sales, 4 weeks ending this week.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `owned_share_prior_4w` COMMENT 'GNC-owned share of net sales, the 4 weeks before that.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `owned_share_change_pts` COMMENT 'Change in GNC-owned share, percentage points.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `top_need_state_rank` COMMENT 'Rank by 4-week net sales among need states, national rows only.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `store_need_pairs` COMMENT 'Store x need-state pairs in scope (latest week only).';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `store_need_pairs_at_risk` COMMENT 'Pairs rated At risk (latest week only).';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `at_risk_share` COMMENT 'Share of pairs rated At risk (latest week only).';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `readiness_share` COMMENT 'Share of pairs not rated At risk (latest week only).';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `alert_pace_thin_cover` COMMENT 'Latest week. Need state x region with pace above +10% vs last year and above 20% of pairs At risk.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `alert_owned_share_slip` COMMENT 'Latest week. National top-3 need state with GNC-owned share down more than 1.0 pt vs the prior 4 weeks.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `alert_region_readiness` COMMENT 'Latest week. Region with readiness share below 80%.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `alert_count` COMMENT 'Alerts fired. On the Exec row, the total for the week.';
ALTER TABLE {{catalog}}.{{schema}}.ny_weekly_signal ALTER COLUMN `alert_reason` COMMENT 'Plain-text reason for the alerts on this row.';

COMMENT ON TABLE {{catalog}}.{{schema}}.act_reorder_recommendations IS 'Proposed reorder units per store x SKU for At risk and Watch need-state pairs, to bring on-hand to 5 weeks of expected New Year cover. Top 3 SKUs per pair by weekly gross margin. Status is Proposed until written back. Rebuilt on each build.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations SET TAGS ('subject_area' = 'activation', 'business_owner' = 'Store Operations', 'certified' = 'false', 'refresh' = 'daily');
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `recommendation_id` COMMENT 'Key: store | product | need state.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `as_of` COMMENT 'Data as-of date.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `store_id` COMMENT 'Store (centre) number.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `operator_id` COMMENT 'Operator key (see dim_store).';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `operator_name` COMMENT 'Operator name (see dim_store).';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `region` COMMENT 'Region code.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `store_type` COMMENT 'Company or Franchise.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `need_state` COMMENT 'Need state.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `readiness` COMMENT 'Readiness of the store and need state: At risk or Watch.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `weeks_of_cover` COMMENT 'Store and need-state weeks of cover.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `sku_rank` COMMENT 'Rank of the SKU within the store and need state, by weekly gross margin.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `product_id` COMMENT 'Product (SKU) identifier.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `brand_name` COMMENT 'Brand printed on the product.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `brand_owner` COMMENT 'GNC-owned or Third-party.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `category_name` COMMENT 'Merchandise category.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `weekly_units` COMMENT 'Average weekly units, last 8 weeks.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `on_hand_units` COMMENT 'Units on hand for this SKU at this store.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `target_weeks_cover` COMMENT 'Target cover in weeks (5).';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `suggested_units` COMMENT 'Units to reach target cover at the expected New Year rate.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `weekly_gross_margin` COMMENT 'Average weekly gross margin dollars, last 8 weeks.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `gross_margin_pct` COMMENT 'Gross margin % for this SKU at this store, last 8 weeks.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `status` COMMENT 'Proposed, until the app writes back. Default Proposed.';
ALTER TABLE {{catalog}}.{{schema}}.act_reorder_recommendations ALTER COLUMN `status_updated_at` COMMENT 'Time of the last status change written back by the app.';

-- Verification: each certified metric view answers a basic question
SELECT `Need State`, MEASURE(`Share At Risk`) AS share_at_risk, MEASURE(`Weeks Of Cover`) AS weeks_cover, MEASURE(`Expected NY Weekly Sales`) AS expected_sales_index
FROM {{catalog}}.{{schema}}.mv_new_year_readiness GROUP BY ALL ORDER BY 2 DESC;
SELECT `Category`, MEASURE(`GNC Owned Brand Share`) AS owned_share, MEASURE(`Owned Margin Gap Pts`) AS margin_gap_pts, MEASURE(`Margin Gained Per 3 Pts Owned Share`) AS margin_per_3pts
FROM {{catalog}}.{{schema}}.mv_owned_brand WHERE `Year` = 2026 GROUP BY ALL ORDER BY 1;
