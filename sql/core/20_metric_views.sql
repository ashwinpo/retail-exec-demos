-- Governed metric definitions: one definition of net sales, margin, owned-brand share, basket.
-- Used by the AI/BI dashboard, Genie and SQL alike. YAML 1.1 (comments and display names on dimensions and measures).

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.mv_sales
WITH METRICS
LANGUAGE YAML
COMMENT 'GNC store sales metrics. Net sales = extended selling price after discounts, returns netted. Source: POS sales lines.'
AS $$
version: 1.1
comment: GNC store sales metrics. Net sales = extended selling price after discounts, returns netted. Owner Finance (sales) and Merchandising (owned brand).
source: {{catalog}}.{{schema}}.fact_sales_daily
dimensions:
  - name: Channel
    expr: channel
    comment: Store, Web or Marketplace.
  - name: Date
    expr: business_date
    comment: Calendar date of sale.
  - name: Week
    expr: DATE_TRUNC('WEEK', business_date)
    comment: Monday-start week of sale.
    display_name: Week
  - name: Month
    expr: DATE_TRUNC('MONTH', business_date)
    comment: Calendar month of sale.
  - name: Quarter
    expr: CONCAT(YEAR(business_date), '-Q', QUARTER(business_date))
    comment: Calendar quarter, for example 2026-Q4.
  - name: Year
    expr: YEAR(business_date)
    comment: Calendar year of sale.
  - name: Store
    expr: store_id
    comment: Store (centre) number.
  - name: Store Type
    expr: store_type
    comment: Company or Franchise.
  - name: Region
    expr: region
    comment: Sales region name, for example California or Great Lakes.
  - name: District
    expr: district
    comment: District code.
  - name: State
    expr: state
    comment: US state of the store.
  - name: Operator
    expr: operator_name
    comment: Franchise group for franchise stores, company district group for company stores.
  - name: Operator ID
    expr: operator_id
    comment: Operator key, same grouping as Operator.
  - name: Division
    expr: division_name
    comment: Merchandise division, top of the product hierarchy.
  - name: Category
    expr: category_name
    comment: Merchandise category, one level below division.
  - name: Need State
    expr: need_state
    comment: Need state, a grouping of products by the health goal they serve (GLP-1 companion, Protein, Digestive & fibre, and so on).
  - name: Brand Owner
    expr: brand_owner
    comment: GNC-owned (private label) or Third-party.
  - name: Weight Loss Product
    expr: is_weight_loss
    comment: True for weight-management products.
measures:
  - name: Net Sales
    expr: SUM(net_sales)
    comment: Extended selling price after discounts, returns netted (returns negative). Excludes tax.
    display_name: Net sales
  - name: Gross Sales
    expr: SUM(gross_sales)
    comment: Sale lines only, before returns.
  - name: Returns
    expr: SUM(return_sales)
    comment: Value of returns as a positive number.
  - name: Return Rate
    expr: SUM(return_sales) / NULLIF(SUM(gross_sales), 0)
    comment: Returns divided by gross sales.
  - name: Gross Margin
    expr: SUM(net_sales) - SUM(item_cost)
    comment: Net sales less item cost.
  - name: Gross Margin Pct
    expr: (SUM(net_sales) - SUM(item_cost)) / NULLIF(SUM(net_sales), 0)
    comment: Gross margin divided by net sales.
    display_name: Gross margin %
  - name: Units
    expr: SUM(units)
    comment: Units sold, net of returns.
  - name: GNC Owned Brand Share
    expr: SUM(CASE WHEN brand_owner = 'GNC-owned' THEN net_sales END) / NULLIF(SUM(net_sales), 0)
    comment: GNC-owned (private label) net sales divided by total net sales.
    display_name: GNC-owned brand share
  - name: Weight Loss Share
    expr: SUM(CASE WHEN is_weight_loss THEN net_sales END) / NULLIF(SUM(net_sales), 0)
    comment: Weight-management product net sales divided by total net sales.
  - name: Stores Selling
    expr: COUNT(DISTINCT store_id)
    comment: Distinct stores with at least one sale in the filter.
$$;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.mv_store_traffic
WITH METRICS
LANGUAGE YAML
COMMENT 'GNC store traffic metrics: transactions, basket and loyalty-identified share.'
AS $$
version: 1.1
comment: GNC store traffic metrics. Transactions are sale transactions (returns excluded). Average basket = net sales per transaction.
source: {{catalog}}.{{schema}}.fact_store_traffic_daily
dimensions:
  - name: Date
    expr: business_date
    comment: Calendar date.
  - name: Week
    expr: DATE_TRUNC('WEEK', business_date)
    comment: Monday-start week.
  - name: Month
    expr: DATE_TRUNC('MONTH', business_date)
    comment: Calendar month.
  - name: Year
    expr: YEAR(business_date)
    comment: Calendar year.
  - name: Store
    expr: store_id
    comment: Store (centre) number.
  - name: Store Type
    expr: store_type
    comment: Company or Franchise.
  - name: Region
    expr: region
    comment: Sales region name, for example California or Great Lakes.
  - name: District
    expr: district
    comment: District code.
  - name: State
    expr: state
    comment: US state of the store.
  - name: Operator
    expr: operator_name
    comment: Franchise group for franchise stores, company district group for company stores.
  - name: Operator ID
    expr: operator_id
    comment: Operator key, same grouping as Operator.
measures:
  - name: Transactions
    expr: SUM(transactions)
    comment: Sale transactions in the filter.
  - name: Net Sales
    expr: SUM(net_sales)
    comment: Net sales in the store-days in the filter.
    display_name: Net sales
  - name: Average Basket
    expr: SUM(net_sales) / NULLIF(SUM(transactions), 0)
    comment: Net sales per transaction.
  - name: Units Per Transaction
    expr: SUM(units) / NULLIF(SUM(transactions), 0)
    comment: Units per transaction.
  - name: Identified Share
    expr: SUM(identified_transactions) / NULLIF(SUM(transactions), 0)
    comment: Share of transactions linked to a loyalty account.
$$;

SELECT `Year`, MEASURE(`Net Sales`) AS net_sales, MEASURE(`Gross Margin Pct`) AS gm_pct, MEASURE(`GNC Owned Brand Share`) AS owned
FROM {{catalog}}.{{schema}}.mv_sales GROUP BY ALL ORDER BY 1;
SELECT `Store Type`, MEASURE(`Average Basket`) AS basket, MEASURE(`Identified Share`) AS ident
FROM {{catalog}}.{{schema}}.mv_store_traffic WHERE `Year` = 2025 GROUP BY ALL;
