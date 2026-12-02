---
display_name: Average Basket
business_owner: Store Operations
description: Net sales divided by sale transactions.
synonyms: basket size | average ticket | avg basket | basket value
related_tables: mv_store_traffic, fact_store_traffic_daily
related_genie: Stores & Franchise Performance
---
### Definition

Average basket is net sales divided by sale transactions.

### Calculation

Metric view `{{catalog}}.{{schema}}.mv_store_traffic`, measure **Average Basket** = SUM(net_sales) / SUM(transactions).

### Business owner

Store Operations.

### Known limitations and assumptions

- A03 (needs decision): net sales follows the Net Sales definition. See Net Sales.
- Transactions are sale transactions only. Returns transactions are not counted.

### Example questions

- How does average basket differ between company and franchise stores?
