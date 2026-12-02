---
display_name: Comparable Store
business_owner: Finance
description: A store with net sales in both the period and the same period a year earlier. Not yet implemented.
synonyms: comp store | comparable store | comps | same-store sales
related_tables: brief_store_week
related_genie: Stores & Franchise Performance
---
### Definition

Intended meaning: a comparable store is a store with net sales in both the period being measured and the same period a year earlier.

### Status

Not implemented. There is no certified comparable-store measure in this demo. Do not quote a comparable-store number.

### Calculation

None yet. Pace measures currently use all stores.

Interim column: `brief_store_week.sales_vs_ly` is a 7-day net sales comparison per store against last year. It is not a comparable-store definition and must not be presented as one.

### Business owner

Finance.

### Known limitations and assumptions

- A15 (not implemented): comparable-store rules (open in both periods, closures, remodels) are not defined and not applied to pace measures.

### Example questions

- Which stores are down against last year this week? (answerable with the interim column only)
