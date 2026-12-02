---
display_name: Store Type
business_owner: Store Operations
description: Company (operated by GNC) or Franchise (operated by a franchisee).
synonyms: company or franchise | store ownership | company store | franchise store
related_tables: mv_sales, mv_store_traffic, mv_new_year_readiness, dim_store
related_genie: Stores & Franchise Performance
---
### Definition

Store type is Company (operated by GNC) or Franchise (operated by a franchisee).

### Calculation

Dimension **Store Type** in `{{catalog}}.{{schema}}.mv_sales`, `mv_store_traffic` and `mv_new_year_readiness`, from `dim_store`.

### Business owner

Store Operations.

### Known limitations and assumptions

- A05 (needs decision): store sales include franchise stores (system-wide sales). Company revenue (wholesale and royalty) is not defined in this demo. Confirm which measure each dashboard reports.

### Example questions

- How do company and franchise stores compare on sales pace?
