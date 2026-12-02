---
display_name: Gross Margin %
business_owner: Finance
description: Net sales less item cost, divided by net sales.
synonyms: gross margin | GM % | margin % | GM
related_tables: mv_sales, fact_sales_daily
related_genie: Owned Brands & Margin
---
### Definition

Gross margin percentage is net sales less item cost, divided by net sales.

### Calculation

Metric view `{{catalog}}.{{schema}}.mv_sales`, measure **Gross Margin Pct** = (SUM(net_sales) - SUM(item_cost)) / NULLIF(SUM(net_sales), 0). The dollar measure is **Gross Margin** = SUM(net_sales) - SUM(item_cost).

### Business owner

Finance.

### Known limitations and assumptions

- A04 (needs decision): the cost basis (standard cost or buy cost) and the treatment of vendor funding are not yet confirmed.
- A03 (needs decision): net sales in the numerator and denominator follows the Net Sales definition.

### Example questions

- What was gross margin % by category last quarter?
- Which categories have the lowest gross margin % this year?
