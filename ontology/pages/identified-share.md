---
display_name: Identified Share
business_owner: Growth
description: Share of sale transactions linked to a loyalty account.
synonyms: loyalty identified share | identified transactions | loyalty share | identified sales share
related_tables: mv_store_traffic, fact_store_traffic_daily
related_genie: Stores & Franchise Performance
---
### Definition

Identified share is the share of sale transactions linked to a loyalty account.

### Calculation

Metric view `{{catalog}}.{{schema}}.mv_store_traffic`, measure **Identified Share** = identified transactions / transactions.

### Business owner

Growth.

### Known limitations and assumptions

- A12 (assumed): the customer id on a POS sale is the loyalty number. The identity bridge across POS, web, loyalty, subscription and CRM ids is not built.
- A12 status is synthetic in the demo. Loyalty linkage in the demo data is not real customer data.

### Example questions

- Which store types have the highest loyalty-identified share?
- How has identified share moved over the last 8 weeks?
