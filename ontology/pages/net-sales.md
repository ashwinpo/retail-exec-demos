---
display_name: Net Sales
business_owner: Finance
description: Extended selling price after discounts, with returns netted off. Excludes tax.
synonyms: net revenue | sales | net
related_tables: mv_sales, fact_sales_daily, mv_store_traffic
related_genie: Stores & Franchise Performance
---
### Definition

Net sales is the extended selling price on store sales lines after discounts. Returns are netted off (returned value is negative). Tax is excluded. Source is POS sales lines.

### Calculation

Metric view `{{catalog}}.{{schema}}.mv_sales`, measure **Net Sales** (SUM of net_sales). Also available on `mv_store_traffic` as **Net Sales** for sales per transaction.

### Business owner

Finance.

### Known limitations and assumptions

- A03 (needs decision): the gross-to-net bridge (discounts, coupons, shipping, tax) is not yet confirmed. Line discounts are not fully loaded.
- A05 (needs decision): net sales includes franchise stores (system-wide sales). Company revenue (wholesale and royalty) is a separate measure and is not defined here.
- A02 (assumed): one row per transaction id and line number. Duplicate source loads are removed by keeping one load batch.
- A01 (assumed): the store is the 4-digit store number parsed from the POS transaction id.

### Example questions

- How did net sales in a region this year compare with last year?
- Which categories had the largest net sales change over the last 13 weeks?
