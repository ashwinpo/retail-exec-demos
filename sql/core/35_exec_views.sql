-- Executive views: customer growth (new / returning / reactivated by channel) and the gross-to-net bridge.

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.fact_customer_month
COMMENT 'One row per identified customer, month and channel. customer_status is set per customer-month: New (first purchase ever in this month), Returning (bought in the prior 12 months), Reactivated (bought before, but not in the prior 12 months). acquisition_channel = channel of the first purchase.' AS
WITH cm AS (
  SELECT customer_id, date_trunc('MONTH', business_date) AS month, channel,
    sum(net_sales) AS net_sales, count(DISTINCT transaction_id) AS orders
  FROM {{catalog}}.{{schema}}.src_sales_line
  WHERE is_identified
  GROUP BY ALL
), c AS (
  SELECT customer_id, month, sum(net_sales) AS m_sales FROM cm GROUP BY ALL
), seq AS (
  SELECT customer_id, month,
    lag(month) OVER (PARTITION BY customer_id ORDER BY month) AS prev_month,
    min(month) OVER (PARTITION BY customer_id) AS first_month
  FROM c
), acq AS (
  SELECT customer_id, min_by(channel, month) AS acquisition_channel FROM cm GROUP BY customer_id
)
SELECT cm.customer_id, cm.month, cm.channel, cm.net_sales, cm.orders,
  CASE WHEN seq.prev_month IS NULL THEN 'New'
       WHEN months_between(cm.month, seq.prev_month) <= 12 THEN 'Returning'
       ELSE 'Reactivated' END AS customer_status,
  seq.first_month, acq.acquisition_channel,
  year(seq.first_month) AS cohort_year
FROM cm
JOIN seq ON seq.customer_id = cm.customer_id AND seq.month = cm.month
JOIN acq ON acq.customer_id = cm.customer_id;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.mv_customer_growth
WITH METRICS
LANGUAGE YAML
COMMENT 'Customer growth metrics for identified (loyalty-linked) customers: new, returning and reactivated customers and their sales, by channel.'
AS $$
version: 1.1
comment: Identified customers only (anonymous store sales excluded). Status is per customer per month. Owner Growth.
source: {{catalog}}.{{schema}}.fact_customer_month
dimensions:
  - name: Month
    expr: month
    comment: Calendar month.
  - name: Quarter
    expr: CONCAT(YEAR(month), '-Q', QUARTER(month))
    comment: Calendar quarter.
  - name: Year
    expr: YEAR(month)
    comment: Calendar year.
  - name: Channel
    expr: channel
    comment: Store, Web or Marketplace.
  - name: Customer Status
    expr: customer_status
    comment: New, Returning or Reactivated in that month.
  - name: Acquisition Channel
    expr: acquisition_channel
    comment: Channel of the customer's first purchase.
  - name: Cohort Year
    expr: cohort_year
    comment: Year of the customer's first purchase.
measures:
  - name: Customer Sales
    expr: SUM(net_sales)
    comment: Net sales from identified customers.
    display_name: Customer net sales
  - name: Customers
    expr: COUNT(DISTINCT customer_id)
    comment: Distinct identified customers who bought.
  - name: New Customers
    expr: COUNT(DISTINCT CASE WHEN customer_status = 'New' THEN customer_id END)
    comment: Customers whose first purchase ever was in the period.
  - name: Returning Customers
    expr: COUNT(DISTINCT CASE WHEN customer_status = 'Returning' THEN customer_id END)
    comment: Customers who also bought in the prior 12 months.
  - name: Reactivated Customers
    expr: COUNT(DISTINCT CASE WHEN customer_status = 'Reactivated' THEN customer_id END)
    comment: Customers back after 12+ months away.
  - name: New Customer Sales
    expr: SUM(CASE WHEN customer_status = 'New' THEN net_sales END)
    comment: Net sales from new customers.
  - name: Returning Customer Sales
    expr: SUM(CASE WHEN customer_status = 'Returning' THEN net_sales END)
    comment: Net sales from returning customers.
  - name: Reactivated Customer Sales
    expr: SUM(CASE WHEN customer_status = 'Reactivated' THEN net_sales END)
    comment: Net sales from reactivated customers.
  - name: Orders
    expr: SUM(orders)
    comment: Distinct transactions by identified customers.
$$;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.mv_gross_to_net
WITH METRICS
LANGUAGE YAML
COMMENT 'Gross-to-net sales bridge: gross sales at list price, less discounts, less returns, equals net sales.'
AS $$
version: 1.1
comment: Gross sales (list price on sale lines) - Discounts - Returns = Net sales, exactly. Excludes tax and shipping. Owner Finance.
source: {{catalog}}.{{schema}}.fact_sales_daily
dimensions:
  - name: Date
    expr: business_date
    comment: Calendar date.
  - name: Month
    expr: DATE_TRUNC('MONTH', business_date)
    comment: Calendar month.
  - name: Quarter
    expr: CONCAT(YEAR(business_date), '-Q', QUARTER(business_date))
    comment: Calendar quarter.
  - name: Year
    expr: YEAR(business_date)
    comment: Calendar year.
  - name: Channel
    expr: channel
    comment: Store, Web or Marketplace.
  - name: Store Type
    expr: store_type
    comment: Company, Franchise or Digital.
  - name: Region
    expr: region
    comment: Sales region name.
  - name: Category
    expr: category_name
    comment: Merchandise category.
  - name: Brand Owner
    expr: brand_owner
    comment: GNC-owned or Third-party.
measures:
  - name: Gross Sales
    expr: SUM(list_sales)
    comment: Sale lines at list price, before discounts and returns.
    display_name: Gross sales
  - name: Discounts
    expr: SUM(discount_amount)
    comment: List price less selling price on sale lines (promotions, coupons, markdowns).
  - name: Returns
    expr: SUM(return_sales)
    comment: Value of returned lines at the price paid, as a positive number.
  - name: Net Sales
    expr: SUM(net_sales)
    comment: Gross sales - discounts - returns. Matches Net Sales in mv_sales.
    display_name: Net sales
  - name: Discount Rate
    expr: SUM(discount_amount) / NULLIF(SUM(list_sales), 0)
    comment: Discounts as a share of gross sales.
  - name: Return Rate
    expr: SUM(return_sales) / NULLIF(SUM(list_sales) - SUM(discount_amount), 0)
    comment: Returns as a share of sales after discounts.
$$;


CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.merch_store_cover
COMMENT 'Per store and product (stores only): average weekly units over the last 8 weeks, units on hand today and weeks of cover. Use to find the stores that need replenishment for a product.' AS
WITH asof AS (SELECT max(business_date) AS as_of FROM {{catalog}}.{{schema}}.src_sales_line),
w AS (
  SELECT l.store_id, l.product_id, sum(l.quantity) / 8.0 AS weekly_units
  FROM {{catalog}}.{{schema}}.src_sales_line l CROSS JOIN asof a
  WHERE l.business_date > date_sub(a.as_of, 56)
  GROUP BY ALL
)
SELECT w.store_id, s.store_type, s.region, s.district, s.state, s.operator_name,
  w.product_id, p.product_name, p.brand_name, p.brand_owner, p.category_name, p.need_state,
  round(w.weekly_units, 2) AS weekly_units, coalesce(i.on_hand_qty, 0) AS on_hand_units,
  round(coalesce(i.on_hand_qty, 0) / nullif(w.weekly_units, 0), 1) AS weeks_of_cover
FROM w
JOIN {{catalog}}.{{schema}}.dim_store s ON s.store_id = w.store_id AND s.store_type IN ('Company', 'Franchise') AND s.is_open
JOIN {{catalog}}.{{schema}}.dim_product p ON p.product_id = w.product_id
LEFT JOIN {{catalog}}.{{schema}}.src_inventory i ON i.store_id = w.store_id AND i.product_id = w.product_id
WHERE w.weekly_units > 0.25;

-- Merchandising: product momentum and the stores that need stock
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.merch_product_momentum
COMMENT 'Per product: net sales in the last 13 weeks vs the same 13 weeks last year (momentum), last 4 weeks vs the prior 4 weeks, and how many stores selling it have under 3 weeks of cover. Stores only (company and franchise).' AS
WITH asof AS (SELECT max(business_date) AS as_of FROM {{catalog}}.{{schema}}.src_sales_line),
s AS (
  SELECT l.product_id,
    sum(CASE WHEN l.business_date > date_sub(a.as_of, 91) THEN l.net_sales END) AS sales_13w,
    sum(CASE WHEN l.business_date > date_sub(a.as_of, 456) AND l.business_date <= date_sub(a.as_of, 365) THEN l.net_sales END) AS sales_13w_ly,
    sum(CASE WHEN l.business_date > date_sub(a.as_of, 28) THEN l.net_sales END) AS sales_4w,
    sum(CASE WHEN l.business_date > date_sub(a.as_of, 56) AND l.business_date <= date_sub(a.as_of, 28) THEN l.net_sales END) AS sales_prior_4w
  FROM {{catalog}}.{{schema}}.src_sales_line l CROSS JOIN asof a
  WHERE l.business_date > date_sub(a.as_of, 456)
  GROUP BY l.product_id
), r AS (
  SELECT product_id, count(*) AS stores_selling, count_if(weeks_of_cover < 3) AS stores_low_cover
  FROM {{catalog}}.{{schema}}.merch_store_cover GROUP BY product_id
)
SELECT p.product_id, p.product_name, p.brand_name, p.brand_owner, p.division_name, p.category_name, p.need_state,
  round(s.sales_13w, 2) AS sales_13w, round(s.sales_13w_ly, 2) AS sales_13w_ly,
  round(s.sales_13w / nullif(s.sales_13w_ly, 0) - 1, 3) AS momentum_vs_ly,
  round(s.sales_4w / nullif(s.sales_prior_4w, 0) - 1, 3) AS momentum_4w,
  coalesce(r.stores_selling, 0) AS stores_selling, coalesce(r.stores_low_cover, 0) AS stores_low_cover,
  round(coalesce(r.stores_low_cover, 0) / nullif(r.stores_selling, 0), 3) AS share_stores_low_cover
FROM s JOIN {{catalog}}.{{schema}}.dim_product p ON p.product_id = s.product_id
LEFT JOIN r ON r.product_id = s.product_id
WHERE s.sales_13w > 0 AND coalesce(r.stores_selling, 0) >= 20;

SELECT channel, round(sum(list_sales) - sum(discount_amount) - sum(return_sales) - sum(net_sales), 2) AS bridge_gap
FROM {{catalog}}.{{schema}}.fact_sales_daily GROUP BY ALL;
