---
display_name: Need State
business_owner: Merchandising
description: Grouping of products by the health goal they serve.
synonyms: need states | health goal | shopper need | need category
related_tables: mv_sales, mv_owned_brand, mv_new_year_readiness, dim_product
related_genie: New Year Readiness
---
### Definition

A need state groups products by the health goal they serve. Values: GLP-1 companion, Protein, Performance, Weight management, Vitamins, Digestive & fibre, Hydration, Other wellness.

### Calculation

Dimension **Need State** in `{{catalog}}.{{schema}}.mv_sales`, `mv_owned_brand` and `mv_new_year_readiness`. The value comes from `dim_product`. It is derived from division and category names with simple rules.

### Business owner

Merchandising.

### Known limitations and assumptions

- A07 (needs decision): the need-state taxonomy is derived by rules. It is not yet published on the product master. Merchandising is to publish an owned taxonomy and backfill it.
- A08 (needs decision): see GLP-1 Companion for the product definition.

### Example questions

- Which need states are pacing ahead of last year?
- Which need state has the strongest New Year lift?
